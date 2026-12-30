// The files that sound is in: what they say of themselves, read at once and without decoding them, and those of plain samples, which are
// written here and turned into the one kind that every browser plays.
//
//   readSound(bytes) -> { kind, duration, channels, rate, bits, format, playable }     throws where it is no file of sound
//        kind      'wav', 'caf', 'aiff', 'mp4', 'mp3', 'aac', 'flac', 'ogg', 'webm'
//        duration  in seconds; undefined where only decoding tells
//        format    how the samples are coded, by four letters as Apple names them ('lpcm', 'aac ', 'alac', '.mp3', …)
//        playable  { bytes, type } for a browser
//        plain     where few browsers decode it: gives another `playable`, of samples
//   const writer = new SoundWriter({ kind, format, rate, channels, bits, isFloat, isBigEndian }, file)     into one that `create` of page_files.mjs gives. `kind`
//                          is 'wav', 'caf' or 'aiff' for samples (`format` 'lpcm', or none), and 'caf' or 'mp4' for 'alac'
//     writer.add(chunk)    one Float32Array for each channel. Samples are in the file at once, and Apple Lossless with the end
//     writer.end()         makes it whole: before that it does not say how long it is

import { decodeLossless, LosslessEncoder } from './page_lossless_sound.mjs';

const letters = (view, at, count = 4) => String.fromCharCode(...new Uint8Array(view.buffer, view.byteOffset + at, count));
const refuse = (message) => new DOMException(message, 'EncodingError');

export function readSound(bytes) {
  const view = new DataView(bytes.buffer, bytes.byteOffset, bytes.byteLength);
  try {
    if (bytes.length < 12) throw refuse('It is too short to be a file of sound');
    const start = letters(view, 0);
    if (start === 'RIFF' && letters(view, 8) === 'WAVE') return readWave(view, bytes);
    if (start === 'caff') return readCaf(view, bytes);
    if (start === 'FORM' && letters(view, 8).startsWith('AIF')) return readAiff(view, bytes);
    if (letters(view, 4) === 'ftyp') return readMp4(view, bytes);
    if (start === 'fLaC') return readFlac(view, bytes);
    if (start === 'OggS') return readOgg(view, bytes);
    if (view.getUint32(0) === 0x1a45dfa3) return readMatroska(view, bytes);
    return readFrames(view, bytes);
  } catch (error) {
    // Past its end: it says more than it has.
    if (error instanceof RangeError) throw refuse('The file of sound ends too early');
    throw error;
  }
}

/** The parts of a file that has them one after the other, each with a name and a size. */
function* parts(view, at, end, { sizeBytes = 4, little = false, isEven = false, isWhole = false } = {}) {
  while (at + 4 + sizeBytes <= end) {
    const [name, sizeAt] = isWhole ? [letters(view, at + 4), at] : [letters(view, at), at + 4];
    let size = sizeBytes === 8 ? Number(view.getBigInt64(sizeAt, little)) : view.getUint32(sizeAt, little);
    let from = at + 4 + sizeBytes;
    if (isWhole) {
      from = at + 8;
      if (size === 1) {
        size = Number(view.getBigUint64(at + 8));
        from += 8;
      } else if (size === 0) size = end - at;
      if (size < from - at) return;
      size -= from - at;
    }
    // A size of -1 is what is left of the file.
    const to = size < 0 ? end : Math.min(from + size, end);
    yield { name, from, to };
    at = to + (isEven && (to - from) % 2 ? 1 : 0);
  }
}

const FORMATS_OF_WAVE = { 1: 'lpcm', 3: 'lpcm', 6: 'alaw', 7: 'ulaw' };
function readWave(view, bytes) {
  let format;
  for (const { name, from, to } of parts(view, 12, bytes.length, { little: true, isEven: true })) {
    if (name === 'fmt ') {
      let tag = view.getUint16(from, true);
      if (tag === 0xfffe) tag = view.getUint16(from + 24, true);
      format = { tag, channels: view.getUint16(from + 2, true), rate: view.getUint32(from + 4, true), perSecond: view.getUint32(from + 8, true), bits: view.getUint16(from + 14, true) };
    }
    if (name === 'data' && format) {
      const { tag, channels, rate, perSecond, bits } = format;
      if (!channels || !rate || !perSecond) break;
      return { kind: 'wav', duration: (to - from) / perSecond, channels, rate, bits, format: FORMATS_OF_WAVE[tag] ?? '????', playable: { bytes, type: 'audio/wav' } };
    }
  }
  throw refuse('The file of sound says nothing of its samples');
}

/** What a browser plays of Apple Lossless that does not know it. */
function asPlain(config, packets) {
  const { rate, channels, bits, bytes } = decodeLossless(config, packets);
  return { bytes: joined([waveHead({ rate, channels, bits, isFloat: false }, bytes.length), bytes]), type: 'audio/wav' };
}

/** Samples as they lie in a file, as a wave file has them. */
function asWave(bytes, { from, to, channels, rate, bits, isFloat, isBigEndian, isUnsigned = false }) {
  const width = bits / 8;
  const size = Math.floor((to - from) / width) * width;
  const samples = bytes.slice(from, from + size);
  if (isBigEndian && width > 1) for (let at = 0; at < size; at += width) samples.subarray(at, at + width).reverse();
  // Of one byte they are counted from 0 in a wave file.
  if (bits === 8 && !isUnsigned) for (let at = 0; at < size; at += 1) samples[at] ^= 0x80;
  return { bytes: joined([waveHead({ rate, channels, bits, isFloat }, size), samples]), type: 'audio/wav' };
}

/** The bits of a sample of Apple Lossless, which stand before the last 18 bytes. */
const depthOf = (config) => config[config.length - 19];

function readCaf(view, bytes) {
  let format;
  let packets;
  let sizes;
  let config;
  let data;
  for (const { name, from, to } of parts(view, 8, bytes.length, { sizeBytes: 8 })) {
    if (name === 'desc') {
      format = { rate: view.getFloat64(from), format: letters(view, from + 8), flags: view.getUint32(from + 12), perPacket: view.getUint32(from + 16), inPacket: view.getUint32(from + 20), channels: view.getUint32(from + 24), bits: view.getUint32(from + 28) };
    } else if (name === 'pakt') {
      packets = Number(view.getBigInt64(from + 8));
      sizes = bytes.subarray(from + 24, to);
    } else if (name === 'kuki') config = bytes.subarray(from, to);
    // It begins with how often it was edited.
    else if (name === 'data') data = { from: from + 4, to };
  }
  if (!format?.rate || !format.channels || !data) throw refuse('The file of sound says nothing of its samples');
  const { rate, channels, bits, flags, perPacket, inPacket } = format;
  const isPlain = format.format === 'lpcm' && [8, 16, 24, 32, 64].includes(bits) && perPacket === channels * bits / 8;
  const frames = packets ?? (perPacket ? Math.floor((data.to - data.from) / perPacket) * inPacket : undefined);
  if (format.format === 'ima4') return { kind: 'caf', duration: frames / rate, channels, rate, bits, format: 'ima4', playable: fromIma(view, { ...data, channels, rate, frames }) };
  if (format.format === 'alac' && config && sizes) {
    const plain = () => {
      const all = [];
      let at = data.from;
      // Seven bits at a time, as long as the first one is set.
      for (let i = 0, size = 0; i < sizes.length; i += 1) {
        size = size * 128 + (sizes[i] & 127);
        if (sizes[i] & 128) continue;
        all.push(bytes.subarray(at, at + size));
        [at, size] = [at + size, 0];
      }
      return asPlain(config, all);
    };
    return { kind: 'caf', duration: frames / rate, channels, rate, bits: bits || depthOf(config), format: 'alac', playable: { bytes, type: 'audio/x-caf' }, plain };
  }
  return {
    kind: 'caf', duration: frames === undefined ? undefined : frames / rate, channels, rate, bits, format: format.format,
    playable: isPlain ? asWave(bytes, { ...data, channels, rate, bits, isFloat: (flags & 1) !== 0, isBigEndian: (flags & 2) === 0 }) : { bytes, type: 'audio/x-caf' },
  };
}

function readAiff(view, bytes) {
  const isCompressed = letters(view, 8) === 'AIFC';
  let format;
  let data;
  for (const { name, from, to } of parts(view, 12, bytes.length, { isEven: true })) {
    if (name === 'COMM') format = { channels: view.getUint16(from), frames: view.getUint32(from + 2), bits: view.getUint16(from + 6), rate: longFloat(view, from + 8), coding: isCompressed ? letters(view, from + 18) : 'NONE' };
    if (name === 'SSND') data = { from: from + 8 + view.getUint32(from), to };
  }
  if (!format?.rate || !format.channels || !data) throw refuse('The file of sound says nothing of its samples');
  const { channels, frames, bits, rate, coding } = format;
  const plain = { NONE: {}, twos: {}, sowt: { isBigEndian: false }, fl32: { isFloat: true }, FL32: { isFloat: true }, fl64: { isFloat: true }, FL64: { isFloat: true } }[coding];
  if (coding === 'ima4') return { kind: 'aiff', duration: frames * 64 / rate, channels, rate, bits: 4, format: coding, playable: fromIma(view, { ...data, channels, rate, frames: frames * 64 }) };
  // They take whole bytes.
  const size = Math.ceil(bits / 8) * 8;
  return {
    kind: 'aiff', duration: frames / rate, channels, rate, bits, format: plain ? 'lpcm' : coding,
    playable: plain ? asWave(bytes, { ...data, channels, rate, bits: size, isFloat: false, isBigEndian: true, ...plain }) : { bytes, type: 'audio/aiff' },
  };
}
// The steps of the coding that short sounds of an app are often in, as the IMA wrote it down: 34 bytes for 64 samples of a channel.
const IMA_STEPS = [7, 8, 9, 10, 11, 12, 13, 14, 16, 17, 19, 21, 23, 25, 28, 31, 34, 37, 41, 45, 50, 55, 60, 66, 73, 80, 88, 97, 107, 118, 130, 143, 157, 173, 190, 209, 230, 253, 279, 307, 337, 371, 408, 449,
  494, 544, 598, 658, 724, 796, 876, 963, 1060, 1166, 1282, 1411, 1552, 1707, 1878, 2066, 2272, 2499, 2749, 3024, 3327, 3660, 4026, 4428, 4871, 5358, 5894, 6484, 7132, 7845, 8630, 9493, 10442, 11487, 12635,
  13899, 15289, 16818, 18500, 20350, 22385, 24623, 27086, 29794, 32767];
const IMA_MOVES = [-1, -1, -1, -1, 2, 4, 6, 8];
function fromIma(view, { from, to, channels, rate, frames }) {
  const packets = Math.min(Math.floor((to - from) / 34 / channels), Math.ceil(frames / 64));
  const samples = new Int16Array(packets * 64 * channels);
  const ends = [];
  for (let packet = 0; packet < packets * channels; packet += 1) {
    const at = from + packet * 34;
    const channel = packet % channels;
    const head = view.getInt16(at);
    let index = Math.min(head & 127, 88);
    // A packet says where it begins, but not exactly: it goes on from the one before if that ended there.
    const before = ends[channel];
    let level = before?.index === index && Math.abs(before.level - (head & ~127)) < 128 ? before.level : head & ~127;
    let place = Math.floor(packet / channels) * 64 * channels + channel;
    for (let i = 0; i < 64; i += 1, place += channels) {
      const code = (view.getUint8(at + 2 + (i >> 1)) >> (i % 2 ? 4 : 0)) & 15;
      const step = IMA_STEPS[index];
      const change = (step >> 3) + (code & 4 ? step : 0) + (code & 2 ? step >> 1 : 0) + (code & 1 ? step >> 2 : 0);
      level = Math.max(-32768, Math.min(32767, code & 8 ? level - change : level + change));
      index = Math.max(0, Math.min(88, index + IMA_MOVES[code & 7]));
      samples[place] = level;
    }
    ends[channel] = { level, index };
  }
  const bytes = new Uint8Array(samples.buffer, 0, Math.min(samples.length, frames * channels) * 2);
  return { bytes: joined([waveHead({ rate, channels, bits: 16, isFloat: false }, bytes.length), bytes]), type: 'audio/wav' };
}

/** A number of ten bytes, as the first file formats of Apple had them. */
function longFloat(view, at) {
  const exponent = view.getUint16(at) & 0x7fff;
  return (view.getUint32(at + 2) * 2 ** 32 + view.getUint32(at + 6)) * 2 ** (exponent - 16383 - 63);
}

const FORMATS_OF_MP4 = { mp4a: 'aac ', alac: 'alac', Opus: 'opus', fLaC: 'flac', 'ac-3': 'ac-3', 'ec-3': 'ec-3', '.mp3': '.mp3', lpcm: 'lpcm', sowt: 'lpcm', twos: 'lpcm' };
function readMp4(view, bytes) {
  const inside = (box, ...names) => {
    for (const name of names) {
      box = box && [...parts(view, box.from, box.to, { isWhole: true })].find((part) => part.name === name);
    }
    return box;
  };
  const movie = inside({ from: 0, to: bytes.length }, 'moov');
  if (!movie) throw refuse('The file says nothing of what is in it');
  const timed = ({ from }) => (view.getUint8(from) === 1
    ? { scale: view.getUint32(from + 20), length: Number(view.getBigUint64(from + 24)) } : { scale: view.getUint32(from + 12), length: view.getUint32(from + 16) });
  for (const track of parts(view, movie.from, movie.to, { isWhole: true })) {
    const media = track.name === 'trak' && inside(track, 'mdia');
    const handler = media && inside(media, 'hdlr');
    if (!handler || letters(view, handler.from + 8) !== 'soun') continue;
    const { scale, length } = timed(inside(media, 'mdhd'));
    const list = inside(media, 'minf', 'stbl', 'stsd');
    const entry = list.from + 8;
    const named = letters(view, entry + 4);
    const whole = timed(inside(movie, 'mvhd'));
    // One that was written as it was recorded has its length in its parts, and what it says before them is not to be trusted.
    const { from } = inside(track, 'tkhd');
    const duration = fragments(view, bytes, view.getUint32(from + (view.getUint8(from) === 1 ? 20 : 12))) / scale || length / scale || whole.length / whole.scale;
    const said = { kind: 'mp4', duration: duration || undefined, channels: view.getUint16(entry + 24), rate: view.getUint32(entry + 32) / 65536 || scale, bits: view.getUint16(entry + 26), format: FORMATS_OF_MP4[named] ?? named, playable: { bytes, type: 'audio/mp4' } };
    if (named !== 'alac') return said;
    const box = inside({ from: entry + 36, to: entry + view.getUint32(entry) }, 'alac');
    if (!box) throw refuse('A file of sound does not say how it is coded');
    const config = bytes.subarray(box.from + 4, box.to);
    // Its rate is there too, and right where the other has no room for it.
    const own = new DataView(config.buffer, config.byteOffset, 24);
    return { ...said, playable: { bytes, type: 'audio/mp4;codecs=alac' }, channels: own.getUint8(9), rate: own.getUint32(20), bits: own.getUint8(5), plain: () => asPlain(config, packetsOf(view, bytes, inside(media, 'minf', 'stbl'))) };
  }
  throw refuse('There is no sound in the file');
}
/** The packets of a track, which lie in groups. */
function packetsOf(view, bytes, tables) {
  const all = Object.fromEntries([...parts(view, tables.from, tables.to, { isWhole: true })].map(({ name, from }) => [name, from]));
  const [groups, places, sizes] = [all.stsc, all.stco ?? all.co64, all.stsz];
  if (!groups || !places || !sizes) throw refuse('The file does not say where its sound is');
  const [size, count] = [view.getUint32(sizes + 4), view.getUint32(sizes + 8)];
  const packets = [];
  const kinds = view.getUint32(groups + 4);
  for (let group = 0, kind = 0; group < view.getUint32(places + 4); group += 1) {
    while (kind + 1 < kinds && view.getUint32(groups + 8 + (kind + 1) * 12) <= group + 1) kind += 1;
    let at = all.stco ? view.getUint32(places + 8 + group * 4) : Number(view.getBigUint64(places + 8 + group * 8));
    for (let i = 0; i < view.getUint32(groups + 12 + kind * 12) && packets.length < count; i += 1) {
      const length = size || view.getUint32(sizes + 12 + packets.length * 4);
      packets.push(bytes.subarray(at, at + length));
      at += length;
    }
  }
  return packets;
}

/** Where the last part of a track ends. A part says where it begins, and there may be gaps. */
function fragments(view, bytes, wanted) {
  let sum = 0;
  for (const part of parts(view, 0, bytes.length, { isWhole: true })) {
    if (part.name !== 'moof') continue;
    for (const track of parts(view, part.from, part.to, { isWhole: true })) {
      if (track.name !== 'traf') continue;
      let usual = 0;
      for (const { name, from } of parts(view, track.from, track.to, { isWhole: true })) {
        const flags = view.getUint32(from) & 0xffffff;
        if (name === 'tfhd') {
          if (view.getUint32(from + 4) !== wanted) break;
          const at = from + 8 + (flags & 1 ? 8 : 0) + (flags & 2 ? 4 : 0);
          if (flags & 8) usual = view.getUint32(at);
        }
        if (name === 'tfdt') sum = view.getUint8(from) === 1 ? Number(view.getBigUint64(from + 4)) : view.getUint32(from + 4);
        if (name === 'trun') {
          const count = view.getUint32(from + 4);
          let at = from + 8 + (flags & 1 ? 4 : 0) + (flags & 4 ? 4 : 0);
          const step = [0x100, 0x200, 0x400, 0x800].reduce((size, flag) => size + (flags & flag ? 4 : 0), 0);
          for (let i = 0; i < count; i += 1, at += step) sum += flags & 0x100 ? view.getUint32(at) : usual;
        }
      }
    }
  }
  return sum;
}

function readFlac(view, bytes) {
  // The first block after the name is what it says of itself, in fields of bits.
  const at = 8 + 10;
  const rate = view.getUint32(at) >>> 12;
  const channels = ((view.getUint8(at + 2) >> 1) & 7) + 1;
  const bits = (((view.getUint8(at + 2) & 1) << 4) | (view.getUint8(at + 3) >> 4)) + 1;
  const frames = (view.getUint8(at + 3) & 15) * 2 ** 32 + view.getUint32(at + 4);
  if (!rate) throw refuse('The file of sound says nothing of its samples');
  return { kind: 'flac', duration: frames ? frames / rate : undefined, channels, rate, bits, format: 'flac', playable: { bytes, type: 'audio/flac' } };
}

function readOgg(view, bytes) {
  const first = 27 + view.getUint8(26);
  const isOpus = letters(view, first, 8) === 'OpusHead';
  const isVorbis = letters(view, first + 1, 6) === 'vorbis';
  if (!isOpus && !isVorbis) throw refuse('There is no sound in the file that is known here');
  const channels = view.getUint8(first + (isOpus ? 9 : 11));
  const rate = isOpus ? 48000 : view.getUint32(first + 12, true);
  const skipped = isOpus ? view.getUint16(first + 10, true) : 0;
  // The last page says how many samples there were until then.
  let last = bytes.length - 27;
  while (last > 0 && letters(view, last) !== 'OggS') last -= 1;
  const frames = Number(view.getBigInt64(last + 6, true)) - skipped;
  return { kind: 'ogg', duration: frames > 0 ? frames / rate : undefined, channels, rate, bits: 0, format: isOpus ? 'opus' : 'vorb', playable: { bytes, type: 'audio/ogg' } };
}

function readMatroska(view, bytes) {
  // Its numbers begin with how long they are; the names keep that sign.
  const number = (at, keeps) => {
    const first = view.getUint8(at);
    const length = Math.clz32(first) - 23;
    if (length > 8) throw refuse('The file cannot be read');
    let value = keeps ? first : first & (0xff >> length);
    let isOpen = !keeps && value === 0xff >> length;
    for (let i = 1; i < length; i += 1) {
      const next = view.getUint8(at + i);
      isOpen &&= next === 0xff;
      value = value * 256 + next;
    }
    return { value: isOpen ? Infinity : value, next: at + length };
  };
  const found = { scale: 1e6 };
  const real = (from, to) => (to - from === 8 ? view.getFloat64(from) : view.getFloat32(from));
  const whole = (from, to) => { let sum = 0; for (let at = from; at < to; at += 1) sum = sum * 256 + view.getUint8(at); return sum; };
  const walk = (at, end) => {
    while (at < end && !found.isDone) {
      const name = number(at, true);
      const size = number(name.next, false);
      const from = size.next;
      const to = Math.min(from + size.value, end);
      switch (name.value) {
        case 0x18538067: case 0x1549a966: case 0x1654ae6b: case 0xae: case 0xe1: walk(from, to); break;
        case 0x2ad7b1: found.scale = whole(from, to); break;
        case 0x4489: found.length = real(from, to); break;
        case 0x86: if (letters(view, from, 2) === 'A_') found.codec = letters(view, from, to - from); break;
        case 0xb5: found.rate = real(from, to); break;
        case 0x9f: found.channels = whole(from, to); break;
        // From here on there are only samples.
        case 0x1f43b675: found.isDone = true; break;
        default:
      }
      at = to;
    }
  };
  walk(0, bytes.length);
  if (!found.codec) throw refuse('There is no sound in the file');
  return { kind: 'webm', duration: found.length ? (found.length * found.scale) / 1e9 : undefined, channels: found.channels ?? 1, rate: found.rate ?? 8000, bits: 0, format: found.codec === 'A_OPUS' ? 'opus' : 'vorb', playable: { bytes, type: 'audio/webm' } };
}

const RATES = [44100, 48000, 32000];
const RATES_OF_AAC = [96000, 88200, 64000, 48000, 44100, 32000, 24000, 22050, 16000, 12000, 11025, 8000, 7350];
const BITRATES = {
  11: [32, 64, 96, 128, 160, 192, 224, 256, 288, 320, 352, 384, 416, 448], 12: [32, 48, 56, 64, 80, 96, 112, 128, 160, 192, 224, 256, 320, 384], 13: [32, 40, 48, 56, 64, 80, 96, 112, 128, 160, 192, 224, 256, 320],
  21: [32, 48, 56, 64, 80, 96, 112, 128, 144, 160, 176, 192, 224, 256], 22: [8, 16, 24, 32, 40, 48, 56, 64, 80, 96, 112, 128, 144, 160], 23: [8, 16, 24, 32, 40, 48, 56, 64, 80, 96, 112, 128, 144, 160],
};
/** One frame of MPEG audio, or nothing. */
function frameAt(view, at) {
  if (at + 4 > view.byteLength || view.getUint8(at) !== 0xff || (view.getUint8(at + 1) & 0xe0) !== 0xe0) return undefined;
  const [version, layer] = [(view.getUint8(at + 1) >> 3) & 3, 4 - ((view.getUint8(at + 1) >> 1) & 3)];
  const [speed, rateIndex] = [view.getUint8(at + 2) >> 4, (view.getUint8(at + 2) >> 2) & 3];
  if (version === 1 || layer === 4 || speed === 0 || speed === 15 || rateIndex === 3) return undefined;
  const isFirst = version === 3;
  const rate = RATES[rateIndex] / (isFirst ? 1 : version === 2 ? 2 : 4);
  const bitrate = BITRATES[(isFirst ? 10 : 20) + layer][speed - 1] * 1000;
  const samples = layer === 1 ? 384 : layer === 3 && !isFirst ? 576 : 1152;
  const padding = ((view.getUint8(at + 2) >> 1) & 1) * (layer === 1 ? 4 : 1);
  return { rate, samples, layer, isFirst, channels: view.getUint8(at + 3) >> 6 === 3 ? 1 : 2, size: (layer === 1 ? Math.floor((samples / 32) * bitrate / rate) * 4 : Math.floor((samples / 8) * bitrate / rate)) + padding };
}
function readFrames(view, bytes) {
  let at = 0;
  // Titles and pictures may come first.
  while (letters(view, at, 3) === 'ID3') at += 10 + ([6, 7, 8, 9].reduce((size, i) => size * 128 + (view.getUint8(at + i) & 127), 0)) + (view.getUint8(at + 5) & 16 ? 10 : 0);
  if (view.getUint8(at) === 0xff && (view.getUint8(at + 1) & 0xf6) === 0xf0) return readAac(view, bytes, at);
  const first = at;
  let frame = frameAt(view, at);
  // Two that follow each other are none by chance.
  const isOne = () => frame && at + frame.size <= bytes.length && (at + frame.size + 4 > bytes.length || frameAt(view, at + frame.size));
  while (at < Math.min(first + 65536, bytes.length - 4) && !isOne()) frame = frameAt(view, ++at);
  if (!isOne()) throw refuse('It is no file of sound that is known here');
  // The first one of a file whose frames differ in size says how many there are.
  const count = at + 4 + (frame.isFirst ? (frame.channels === 1 ? 17 : 32) : (frame.channels === 1 ? 9 : 17));
  let frames = 0;
  if (count + 12 < bytes.length && ['Xing', 'Info'].includes(letters(view, count)) && view.getUint32(count + 4) & 1) frames = view.getUint32(count + 8);
  else if (at + 54 < bytes.length && letters(view, at + 36) === 'VBRI') frames = view.getUint32(at + 50);
  else for (let next = frame; next; next = frameAt(view, at += next.size)) frames += 1;
  return { kind: 'mp3', duration: (frames * frame.samples) / frame.rate, channels: frame.channels, rate: frame.rate, bits: 0, format: `.mp${frame.layer}`, playable: { bytes, type: 'audio/mpeg' } };
}
function readAac(view, bytes, at) {
  const rate = RATES_OF_AAC[(view.getUint8(at + 2) >> 2) & 15];
  const channels = ((view.getUint8(at + 2) & 1) << 2) | (view.getUint8(at + 3) >> 6);
  let frames = 0;
  while (at + 7 <= bytes.length && view.getUint8(at) === 0xff && (view.getUint8(at + 1) & 0xf6) === 0xf0) {
    const size = ((view.getUint8(at + 3) & 3) << 11) | (view.getUint8(at + 4) << 3) | (view.getUint8(at + 5) >> 5);
    if (size < 7) break;
    frames += (view.getUint8(at + 6) & 3) + 1;
    at += size;
  }
  if (!rate || frames < 2) throw refuse('It is no file of sound that is known here');
  return { kind: 'aac', duration: (frames * 1024) / rate, channels: channels || 2, rate, bits: 0, format: 'aac ', playable: { bytes, type: 'audio/aac' } };
}

// --- Writing ---

function joined(pieces) {
  const all = new Uint8Array(pieces.reduce((size, piece) => size + piece.length, 0));
  let at = 0;
  for (const piece of pieces) {
    all.set(piece, at);
    at += piece.length;
  }
  return all;
}
/** Bytes of names and numbers: 'data', [4, 100] for 100 in four bytes, [-4, 100] with the last byte first. */
function fields(...values) {
  return joined(values.map((value) => {
    if (typeof value === 'string') return Uint8Array.from(value, (letter) => letter.charCodeAt(0));
    if (value instanceof Uint8Array) return value;
    const [size, number] = value;
    const bytes = new Uint8Array(Math.abs(size));
    for (let i = 0, rest = number; i < bytes.length; i += 1, rest = Math.floor(rest / 256)) bytes[size < 0 ? i : bytes.length - 1 - i] = rest % 256;
    return bytes;
  }));
}
function waveHead({ rate, channels, bits, isFloat }, size) {
  const perFrame = channels * bits / 8;
  return fields('RIFF', [-4, 36 + size], 'WAVEfmt ', [-4, 16], [-2, isFloat ? 3 : 1], [-2, channels], [-4, rate], [-4, rate * perFrame], [-2, perFrame], [-2, bits], 'data', [-4, size]);
}
function realOf(number) {
  const bytes = new Uint8Array(8);
  new DataView(bytes.buffer).setFloat64(0, number);
  return bytes;
}
function longFloatOf(number) {
  const exponent = Math.floor(Math.log2(number));
  const fraction = number / 2 ** exponent * 2 ** 31;
  return fields([2, exponent + 16383], [4, Math.floor(fraction)], [4, Math.floor((fraction % 1) * 2 ** 32)]);
}

const box = (name, ...values) => {
  const inside = fields(...values);
  return joined([fields([4, inside.length + 8], name), inside]);
};
function losslessFile({ kind, rate, channels, bits }, { config, packets, frames, perPacket }) {
  const data = joined(packets);
  if (kind === 'caf') {
    const sizes = packets.flatMap(({ length }) => (length < 128 ? [length] : length < 16384 ? [length >> 7 | 128, length & 127] : [length >> 14 | 128, length >> 7 & 127 | 128, length & 127]));
    return joined([fields('caff', [2, 1], [2, 0], 'desc', [8, 32], realOf(rate), 'alac', [4, { 16: 1, 20: 2, 24: 3, 32: 4 }[bits]], [4, 0], [4, perPacket], [4, channels], [4, 0], 'kuki', [8, config.length], config,
      'pakt', [8, 24 + sizes.length], [8, packets.length], [8, frames], [4, 0], [4, packets.length * perPacket - frames], Uint8Array.from(sizes), 'data', [8, data.length + 4], [4, 0]), data]);
  }
  const head = box('ftyp', 'M4A ', [4, 0], 'M4A mp42isom');
  const [none, last] = [[4, 0], frames - (packets.length - 1) * perPacket];
  const matrix = fields([4, 65536], [8, 0], [4, 0], [4, 65536], [8, 0], [4, 0], [4, 2 ** 30]);
  const entry = box('alac', [4, 0], [2, 0], [2, 1], [8, 0], [2, channels], [2, bits], [4, 0], [4, (rate < 65536 ? rate : 0) * 65536], box('alac', none, config));
  const tables = box('stbl', box('stsd', none, [4, 1], entry), packets.length < 2 || last === perPacket ? box('stts', none, [4, 1], [4, packets.length], [4, last]) : box('stts', none, [4, 2], [4, packets.length - 1], [4, perPacket], [4, 1], [4, last]),
    box('stsc', none, [4, 1], [4, 1], [4, packets.length], [4, 1]), box('stsz', none, none, [4, packets.length], ...packets.map(({ length }) => [4, length])), box('stco', none, [4, 1], [4, head.length + 8]));
  const track = box('trak', box('tkhd', [4, 7], [8, 0], [4, 1], none, [4, frames], [8, 0], [4, 0], [2, 256], [2, 0], matrix, [8, 0]), box('mdia', box('mdhd', none, [8, 0], [4, rate], [4, frames], [2, 0x55c4], [2, 0]),
    box('hdlr', none, none, 'soun', [8, 0], [4, 0], [1, 0]), box('minf', box('smhd', none, none), box('dinf', box('dref', none, [4, 1], box('url ', [4, 1]))), tables)));
  return joined([head, box('mdat', data), box('moov', box('mvhd', none, [8, 0], [4, rate], [4, frames], [4, 65536], [2, 256], [8, 0], [2, 0], matrix, [8, 0], [8, 0], [8, 0], [4, 2]), track)]);
}

/** What stands before the samples of a file. It is always as long, however many there are. */
function headOf({ kind, rate, channels, bits, isFloat, isLittle }, size) {
  const perFrame = channels * bits / 8;
  if (kind === 'wav') return waveHead({ rate, channels, bits, isFloat }, size);
  if (kind === 'caf') {
    return fields('caff', [2, 1], [2, 0], 'desc', [8, 32], realOf(rate), 'lpcm', [4, (isFloat ? 1 : 0) | (isLittle ? 2 : 0)], [4, perFrame], [4, 1], [4, channels], [4, bits], 'data', [8, size + 4], [4, 0]);
  }
  const common = fields([2, channels], [4, size / perFrame], [2, bits], longFloatOf(rate), ...(isFloat ? [bits === 64 ? 'fl64' : 'fl32', [2, 0]] : []));
  const content = fields(isFloat ? 'AIFC' : 'AIFF', 'COMM', [4, common.length], common, 'SSND', [4, size + 8], [4, 0], [4, 0]);
  return fields('FORM', [4, content.length + size + size % 2], content);
}

function samplesOf(chunk, { kind, channels, bits, isFloat, isLittle }) {
  const width = bits / 8;
  const bytes = new Uint8Array(chunk[0].length * channels * width);
  const view = new DataView(bytes.buffer);
  const most = 2 ** (bits - 1);
  let at = 0;
  for (let i = 0; i < chunk[0].length; i += 1) {
    for (let channel = 0; channel < channels; channel += 1, at += width) {
      const sample = chunk[Math.min(channel, chunk.length - 1)][i];
      if (isFloat) {
        if (bits === 64) view.setFloat64(at, sample, isLittle);
        else view.setFloat32(at, sample, isLittle);
        continue;
      }
      const step = Math.max(-most, Math.min(most - 1, Math.round(sample * most)));
      if (bits === 8) view.setInt8(at, kind === 'wav' ? step ^ 0x80 : step);
      else if (bits === 16) view.setInt16(at, step, isLittle);
      else if (bits === 32) view.setInt32(at, step, isLittle);
      else for (let byte = 0; byte < 3; byte += 1) view.setUint8(at + (isLittle ? byte : 2 - byte), (step >> (byte * 8)) & 255);
    }
  }
  return bytes;
}

export class SoundWriter {
  constructor({ format = 'lpcm', ...values }, file) {
    this._values = { ...values, isLittle: values.kind === 'wav' || (values.kind === 'caf' && !values.isBigEndian) };
    this._file = file;
    if (format === 'alac') this._encoder = new LosslessEncoder(values);
    else {
      const head = headOf(this._values, 0);
      this._head = head.length;
      file.write(head, 0);
    }
  }

  add(chunk) {
    if (this._encoder) this._encoder.add(chunk);
    else this._file.write(samplesOf(chunk, this._values), this._file.size);
  }

  end() {
    if (this._isOver) return;
    this._isOver = true;
    if (this._encoder) {
      this._file.write(losslessFile(this._values, this._encoder.end()), 0);
      return;
    }
    const size = this._file.size - this._head;
    this._file.write(headOf(this._values, size), 0);
    // Parts of a file begin at even places.
    if (size % 2 && this._values.kind !== 'caf') this._file.write(new Uint8Array(1), this._file.size);
  }
}
