// What a file of sound says of itself, and those that are written here.
//   node --test valdi_glass/tools/page_sound_files_test.mjs

import assert from 'node:assert/strict';
import { test } from 'node:test';
import { MemoryFiles } from '../web/page_files.mjs';
import { readSound, SoundWriter } from '../web/page_sound_files.mjs';

function writeSound(values, chunks) {
  const files = new MemoryFiles();
  const file = files.create('/sound');
  const writer = new SoundWriter(values, file);
  for (const chunk of chunks) writer.add(chunk);
  writer.end();
  return files.read('/sound');
}

/** A second and a half, up and down, another way in each channel. */
const chunks = (rate, channels) => Array.from({ length: 3 }, (_, part) => Array.from({ length: channels }, (__, channel) =>
  Float32Array.from({ length: rate / 2 }, (___, i) => (channel ? -1 : 1) * Math.sin((i + part * rate / 2) / 20) * 0.5)));

/** The samples of a wave file as a browser reads them. */
function samplesOf(bytes, { bits, isFloat }) {
  const view = new DataView(bytes.buffer, bytes.byteOffset, bytes.byteLength);
  const width = bits / 8;
  return Array.from({ length: (bytes.length - 44) / width | 0 }, (_, i) => {
    const at = 44 + i * width;
    if (isFloat) return bits === 64 ? view.getFloat64(at, true) : view.getFloat32(at, true);
    if (bits === 8) return (view.getUint8(at) - 128) / 128;
    if (bits === 16) return view.getInt16(at, true) / 32768;
    if (bits === 32) return view.getInt32(at, true) / 2 ** 31;
    return ((view.getUint8(at) | view.getUint8(at + 1) << 8 | view.getInt8(at + 2) << 16)) / 2 ** 23;
  });
}

for (const kind of ['wav', 'caf', 'aiff']) {
  for (const { bits, isFloat = false } of [{ bits: 8 }, { bits: 16 }, { bits: 24 }, { bits: 32 }, { bits: 32, isFloat: true }, { bits: 64, isFloat: true }]) {
    for (const isBigEndian of kind === 'caf' ? [false, true] : [false]) {
      test(`${kind} of ${bits} bits${isFloat ? ', real numbers' : ''}${isBigEndian ? ', the other way round' : ''} is read as it was written`, () => {
        for (const [rate, channels] of [[8000, 1], [44100, 2]]) {
          const wanted = chunks(rate, channels);
          const said = readSound(writeSound({ kind, rate, channels, bits, isFloat, isBigEndian }, wanted));
          assert.deepEqual([said.kind, said.duration, said.channels, said.rate, said.bits, said.format, said.playable.type], [kind, 1.5, channels, rate, bits, 'lpcm', 'audio/wav']);
          const samples = samplesOf(said.playable.bytes, { bits, isFloat });
          assert.equal(samples.length, rate * 1.5 * channels);
          for (let i = 0; i < samples.length; i += 97) {
            const at = Math.floor(i / channels);
            assert.ok(Math.abs(samples[i] - wanted[Math.floor(at / (rate / 2))][i % channels][at % (rate / 2)]) <= 1 / 2 ** (Math.min(bits, 24) - 1), `sample ${i}`);
          }
        }
      });
    }
  }
}

test('loud samples stay within what there is', () => {
  const { playable } = readSound(writeSound({ kind: 'wav', rate: 8000, channels: 1, bits: 16 }, [[Float32Array.of(2, -2, 1, -1)]]));
  assert.deepEqual(samplesOf(playable.bytes, { bits: 16 }), [32767 / 32768, -1, 32767 / 32768, -1]);
});

test('samples are in the file as they come, and an end is one', () => {
  const file = new MemoryFiles().create('/a.aif');
  const writer = new SoundWriter({ kind: 'aiff', rate: 8000, channels: 1, bits: 8 }, file);
  const head = file.size;
  writer.add([new Float32Array(3)]);
  assert.equal(file.size, head + 3);
  writer.end();
  writer.end();
  assert.deepEqual([file.size, readSound(file.content).duration], [head + 4, 3 / 8000]);
});

test('frames of MPEG are counted, with titles before them', () => {
  // Of 128 kbit and 44.1 kHz: 417 bytes each.
  const frame = new Uint8Array(417);
  frame.set([0xff, 0xfb, 0x90, 0x00]);
  const title = Uint8Array.of(0x49, 0x44, 0x33, 4, 0, 0, 0, 0, 0, 5, 1, 2, 3, 4, 5);
  const said = readSound(Uint8Array.from([...title, ...Array(100).fill([...frame]).flat()]));
  assert.deepEqual([said.kind, said.channels, said.rate, said.format], ['mp3', 2, 44100, '.mp3']);
  assert.ok(Math.abs(said.duration - 100 * 1152 / 44100) < 1e-9);
});

test('short sounds of an app in fewer bits become samples', () => {
  // One packet: it stands at 256, and goes up by a step each time, then down.
  const packet = [1, 0, ...Array(16).fill(0x77), ...Array(16).fill(0xff)];
  const head = [...new TextEncoder().encode('caff'), 0, 1, 0, 0, ...new TextEncoder().encode('desc'), 0, 0, 0, 0, 0, 0, 0, 32, 0x40, 0xbf, 0x40, 0, 0, 0, 0, 0, ...new TextEncoder().encode('ima4'),
    0, 0, 0, 0, 0, 0, 0, 34, 0, 0, 0, 64, 0, 0, 0, 1, 0, 0, 0, 0, ...new TextEncoder().encode('data'), 0, 0, 0, 0, 0, 0, 0, 38, 0, 0, 0, 0];
  const said = readSound(Uint8Array.from([...head, ...packet]));
  assert.deepEqual([said.kind, said.format, said.rate, said.duration], ['caf', 'ima4', 8000, 64 / 8000]);
  const samples = samplesOf(said.playable.bytes, { bits: 16 }).map((sample) => sample * 32768);
  assert.deepEqual(samples.slice(0, 3), [256 + 11, 267 + 30, 297 + 63]);
  assert.equal(Math.max(...samples), 32767);
  assert.ok(samples[63] < samples[31]);
});

test('what is no sound is refused, and so is what is cut off', () => {
  const wave = writeSound({ kind: 'wav', rate: 8000, channels: 1, bits: 16 }, chunks(8000, 1));
  for (const bytes of [new Uint8Array(0), new Uint8Array(5000), new TextEncoder().encode('This is a text, and has nothing to be heard.'), wave.slice(0, 30), Uint8Array.of(0xff, 0xfb, 0x90, 0, ...Array(20).fill(0))]) {
    assert.throws(() => readSound(bytes), { name: 'EncodingError' });
  }
});

test('one that was written as it was recorded ends where its last part ends', () => {
  const number = (value, size = 4) => Array.from({ length: size }, (_, i) => Number((BigInt(value) >> BigInt(8 * (size - 1 - i))) & 255n));
  const box = (name, ...inside) => [...number(8 + inside.flat().length), ...Buffer.from(name), ...inside.flat()];
  const zeros = (count) => Array(count).fill(0);
  const track = (id, handler, rate, name) => box('trak', box('tkhd', zeros(12), number(id), zeros(68)), box('mdia',
    // What it says of its length is wrong, as in the files of a browser.
    box('mdhd', zeros(12), number(rate), number(260), zeros(4)), box('hdlr', zeros(8), [...Buffer.from(handler)], zeros(13)),
    box('minf', box('stbl', box('stsd', zeros(4), number(1), box(name, zeros(16), number(1, 2), number(16, 2), zeros(4), number(rate * 65536)))))));
  const part = (id, from, count, each) => box('moof', box('traf', box('tfhd', number(8), number(id), number(each)), box('tfdt', [1, 0, 0, 0], number(from, 8)), box('trun', number(1), number(count), number(0))));
  const file = Uint8Array.from([...box('ftyp', zeros(8)), ...box('moov', box('mvhd', zeros(100)), track(1, 'vide', 90, 'avc1'), track(2, 'soun', 48000, 'Opus')),
    ...part(2, 0, 4, 960), ...part(1, 0, 1, 900000), ...part(2, 48000, 25, 960), ...part(1, 900000, 1, 900000)]);
  const said = readSound(file);
  assert.deepEqual([said.kind, said.format, said.rate, said.channels, said.duration], ['mp4', 'opus', 48000, 1, 1.5]);
});

test('Apple Lossless is written and read without a difference', () => {
  let seed = 7;
  const noise = () => ((seed = (Math.imul(seed, 1103515245) + 12345) | 0) >>> 8 & 0xffff) / 32768 - 1;
  const kinds = { silence: () => 0, tone: (i, c) => Math.sin(i / (20 + c)) * 0.7, noise, loud: (i) => (i % 3) - 1, parts: (i) => (Math.floor(i / 1500) % 2 ? 0 : Math.sin(i / 9) * 0.3 + noise() * 0.01) };
  for (const [name, make] of Object.entries(kinds)) {
    for (const [bits, channels, kind] of [[16, 1, 'caf'], [16, 2, 'mp4'], [24, 2, 'caf'], [24, 1, 'mp4'], [32, 1, 'mp4'], [32, 2, 'caf']]) {
      const chunk = Array.from({ length: channels }, (_, c) => Float32Array.from({ length: 9001 }, (__, i) => make(i, c)));
      const wave = writeSound({ kind: 'wav', rate: 48000, channels, bits }, [chunk]);
      const bytes = writeSound({ kind, format: 'alac', rate: 48000, channels, bits }, [chunk]);
      const said = readSound(bytes);
      assert.deepEqual([said.kind, said.format, said.duration, said.channels, said.rate, said.bits], [kind, 'alac', 9001 / 48000, channels, 48000, bits]);
      const { bytes: plain, type } = said.plain();
      assert.equal(type, 'audio/wav');
      assert.ok(Buffer.from(plain).equals(Buffer.from(wave.subarray(0, plain.length))), `${name} of ${bits} bits`);
      assert.ok(bytes.length < wave.length * (name === 'noise' ? 1.05 : 0.9), `${name} takes ${bytes.length} of ${wave.length}`);
    }
  }
  // What is cut off, or says nothing of its coding, is refused and not played as noise.
  const whole = writeSound({ kind: 'caf', format: 'alac', rate: 8000, channels: 1, bits: 16 }, chunks(8000, 1));
  assert.throws(() => readSound(whole.subarray(0, whole.length - 200)).plain(), RangeError);
});
