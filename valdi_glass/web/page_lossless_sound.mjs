// Apple Lossless, as Apple published the format: few browsers play it, and none of them records it.
//
//   const encoder = new LosslessEncoder({ rate, channels, bits })     one or two channels of 16, 24 or 32 bits
//     encoder.add(chunk)                       one Float32Array for each channel, of any length
//     encoder.end() -> { config, packets, frames, perPacket }      `config` is what a decoder must know, as files have it
//   decodeLossless(config, packets) -> { rate, channels, bits, bytes }        samples as a wave file has them, of 16, 24 or 32 bits

const PER_PACKET = 4096;
const [SINGLE, PAIR, LOW, DATA, FILL, END] = [0, 1, 3, 4, 6, 7];
// How the length of a number follows from those before it.
const [START, FACTOR, LONGEST] = [10, 40, 14];
const MOST_ONES = 9;
/** What a prediction begins with, for eight samples and as many as the shift says. */
const [SHIFT, FIRST] = [9, [1216, -928, -64, 0, 0, 0, 0, 0]];

const lengthOf = (mean, longest) => Math.min(31 - Math.clz32(Math.floor(mean / 512) + 3), longest);
const lengthOfNone = (mean) => Math.clz32(mean) - 24 + ((mean + 16) >> 6);
const following = (mean, factor, number, was) => (number > 0xffff ? 0xffff : factor * (number + was) + mean - Math.floor((factor * mean) / 512));

class Reader {
  constructor(bytes) { Object.assign(this, { bytes, at: 0, end: bytes.length * 8 }); }
  /** Up to 32 bits, never below zero. */
  take(count) {
    if (this.at + count > this.end) throw new RangeError('A packet of sound ends too early');
    let value = 0;
    while (count > 0) {
      const there = 8 - (this.at & 7);
      const taken = Math.min(there, count);
      value = value * 2 ** taken + ((this.bytes[this.at >> 3] >> (there - taken)) & ((1 << taken) - 1));
      this.at += taken;
      count -= taken;
    }
    return value;
  }
  signed(count) {
    const value = this.take(count);
    return value >= 2 ** (count - 1) ? value - 2 ** count : value;
  }
  number(length, whole) {
    let ones = 0;
    while (ones < MOST_ONES && this.take(1)) ones += 1;
    if (ones === MOST_ONES) return this.take(whole);
    if (length === 1) return ones;
    const rest = this.take(length - 1);
    // The last bit is there only when it says something.
    if (rest === 0) return ones * (2 ** length - 1);
    return ones * (2 ** length - 1) + rest * 2 + this.take(1) - 1;
  }
  align() { this.at = (this.at + 7) & ~7; }
}

class Writer {
  constructor(size) { Object.assign(this, { bytes: new Uint8Array(size), at: 0 }); }
  put(value, count) {
    let left = count;
    while (left > 0) {
      const there = 8 - (this.at & 7);
      const given = Math.min(there, left);
      this.bytes[this.at >> 3] |= (Math.floor(value / 2 ** (left - given)) % 2 ** given) << (there - given);
      this.at += given;
      left -= given;
    }
  }
  signed(value, count) { this.put(value < 0 ? value + 2 ** count : value, count); }
  number(value, length, whole) {
    const most = 2 ** length - 1;
    const ones = Math.floor(value / most);
    if (ones >= MOST_ONES) {
      this.put(2 ** MOST_ONES - 1, MOST_ONES);
      this.put(value, whole);
      return;
    }
    const rest = value % most;
    this.put(2 ** (ones + 1) - 2, ones + 1);
    if (rest === 0) this.put(0, length - 1);
    else this.put(rest + 1, length);
  }
}

function readNumbers(reader, count, { start, factor, longest }, bits) {
  const numbers = new Int32Array(count);
  let mean = start;
  let was = 0;
  for (let i = 0; i < count;) {
    const number = reader.number(lengthOf(mean, longest), bits);
    const twice = number + was;
    numbers[i++] = twice % 2 ? -(twice + 1) / 2 : twice / 2;
    mean = following(mean, factor, number, was);
    was = 0;
    if (mean < 128 && i < count) {
      const none = reader.number(lengthOfNone(mean), 16);
      i += none;
      if (i > count) throw new RangeError('A packet of sound holds more than it says');
      was = none >= 65535 ? 0 : 1;
      mean = 0;
    }
  }
  return numbers;
}
function writeNumbers(writer, numbers, { start, factor, longest }, bits) {
  let mean = start;
  let was = 0;
  for (let i = 0; i < numbers.length;) {
    const value = numbers[i++];
    const number = (value < 0 ? -2 * value - 1 : 2 * value) - was;
    writer.number(number, lengthOf(mean, longest), bits);
    mean = following(mean, factor, number, was);
    was = 0;
    if (mean < 128 && i < numbers.length) {
      let none = 0;
      while (i < numbers.length && numbers[i] === 0 && none < 65535) {
        none += 1;
        i += 1;
      }
      writer.number(none, lengthOfNone(mean), 16);
      was = none >= 65535 ? 0 : 1;
      mean = 0;
    }
  }
}

/** From what is left of the samples to the samples, or back: both learn from the same numbers. */
function predict(input, factors, shift, bits, isBack) {
  const count = factors.length;
  const unused = 32 - bits;
  const output = new Int32Array(input.length);
  const samples = isBack ? input : output;
  const half = shift > 0 ? 1 << (shift - 1) : 0;
  output[0] = input[0];
  for (let i = 1; i < input.length; i += 1) {
    if (i <= count) {
      output[i] = ((isBack ? input[i] - input[i - 1] : input[i] + output[i - 1]) << unused) >> unused;
      continue;
    }
    const first = samples[i - count - 1];
    let sum = half;
    for (let k = 0; k < count; k += 1) sum = (sum + Math.imul(factors[k], samples[i - 1 - k] - first)) | 0;
    const guess = first + (sum >> shift);
    output[i] = ((isBack ? input[i] - guess : input[i] + guess) << unused) >> unused;
    let left = isBack ? output[i] : input[i];
    const sign = Math.sign(left);
    for (let k = count - 1; k >= 0 && left * sign > 0; k -= 1) {
      const difference = first - samples[i - 1 - k];
      const step = Math.sign(difference) * sign;
      factors[k] -= step;
      left -= (count - k) * ((step * difference) >> shift);
    }
  }
  return output;
}
/** Every number less the one before it, undone. */
function sums(numbers, bits) {
  const unused = 32 - bits;
  for (let i = 1; i < numbers.length; i += 1) numbers[i] = ((numbers[i] + numbers[i - 1]) << unused) >> unused;
  return numbers;
}

/** The channels of an element. */
function readElement(reader, config, isPair) {
  const count = isPair ? 2 : 1;
  reader.take(4 + 12);
  const [isShort, bytesApart, isRaw] = [reader.take(1), reader.take(2), reader.take(1)];
  const frames = isShort ? reader.take(32) : config.perPacket;
  if (frames > config.perPacket) throw new RangeError('A packet of sound holds more than it says');
  const channels = [];
  if (isRaw) {
    for (let i = 0; i < count; i += 1) channels.push(new Int32Array(frames));
    for (let i = 0; i < frames; i += 1) for (const channel of channels) channel[i] = reader.signed(config.bits);
    return channels;
  }
  const bits = config.bits - bytesApart * 8 + (isPair ? 1 : 0);
  const [mixShift, mix] = [reader.take(8), reader.signed(8)];
  const heads = [];
  for (let i = 0; i < count; i += 1) {
    const [mode, shift, factor] = [reader.take(4), reader.take(4), reader.take(3)];
    const factors = Int16Array.from({ length: reader.take(5) }, () => 0);
    for (let k = 0; k < factors.length; k += 1) factors[k] = reader.signed(16);
    heads.push({ mode, shift, factor, factors });
  }
  const apart = [];
  if (bytesApart) for (let i = 0; i < frames * count; i += 1) apart.push(reader.take(bytesApart * 8));
  for (const { mode, shift, factor, factors } of heads) {
    const numbers = readNumbers(reader, frames, { start: config.start, factor: (config.factor * factor) >> 2, longest: config.longest }, bits);
    if (mode) sums(numbers, bits);
    channels.push(factors.length === 31 ? sums(numbers, bits) : predict(numbers, factors, shift, bits, false));
  }
  if (isPair) {
    const [first, second] = channels;
    for (let i = 0; i < frames; i += 1) {
      const left = mix ? first[i] + second[i] - ((mix * second[i]) >> mixShift) : first[i];
      if (mix) second[i] = left - second[i];
      first[i] = left;
    }
  }
  if (bytesApart) channels.forEach((channel, k) => { for (let i = 0; i < frames; i += 1) channel[i] = (channel[i] << (bytesApart * 8)) | apart[i * count + k]; });
  return channels;
}

/** Where each channel of a file goes in one of samples: that begins with the left one, and this with the one in the middle. */
const ORDERS = { 3: [2, 0, 1], 4: [2, 0, 1, 3], 5: [2, 0, 1, 3, 4], 6: [2, 0, 1, 4, 5, 3], 7: [2, 0, 1, 5, 6, 4, 3], 8: [2, 6, 7, 0, 1, 4, 5, 3] };

export function decodeLossless(described, packets) {
  // Files of old have it in boxes.
  let from = 0;
  while (from + 24 < described.length && ['frma', 'alac'].includes(String.fromCharCode(...described.subarray(from + 4, from + 8)))) from += 12;
  const view = new DataView(described.buffer, described.byteOffset + from, 24);
  const config = { perPacket: view.getUint32(0), bits: view.getUint8(5), factor: view.getUint8(6), start: view.getUint8(7), longest: view.getUint8(8), channels: view.getUint8(9), rate: view.getUint32(20) };
  const { channels, rate } = config;
  if (![16, 20, 24, 32].includes(config.bits) || !channels || channels > 8 || !rate || !config.perPacket) throw new RangeError('A file of sound does not say how it is coded');
  const bits = Math.ceil(config.bits / 8) * 8;
  const width = bits / 8;
  const bytes = new Uint8Array(packets.length * config.perPacket * channels * width);
  let length = 0;
  for (const packet of packets) {
    const reader = new Reader(packet);
    const read = [];
    for (let kind = reader.take(3); kind !== END; kind = reader.take(3)) {
      if (kind === SINGLE || kind === PAIR || kind === LOW) read.push(...readElement(reader, config, kind === PAIR));
      else if (kind === FILL) {
        const size = reader.take(4);
        reader.at += (size === 15 ? 14 + reader.take(8) : size) * 8;
      } else if (kind === DATA) {
        reader.take(4);
        const isAligned = reader.take(1);
        let size = reader.take(8);
        if (size === 255) size += reader.take(8);
        if (isAligned) reader.align();
        reader.at += size * 8;
      } else throw new RangeError('A packet of sound is of no known kind');
      if (read.length >= channels) break;
    }
    if (read.length !== channels) throw new RangeError('A packet of sound has other channels than its file');
    const order = ORDERS[channels];
    read.forEach((samples, k) => {
      let at = length + (order ? order[k] : k) * width;
      for (let i = 0; i < samples.length; i += 1, at += channels * width) {
        const sample = samples[i] * 2 ** (bits - config.bits);
        for (let byte = 0; byte < width; byte += 1) bytes[at + byte] = sample >> (byte * 8);
      }
    });
    length += read[0].length * channels * width;
  }
  return { rate, channels, bits, bytes: bytes.subarray(0, length) };
}

function writePacket(channels, bits, factors) {
  const [frames, count] = [channels[0].length, channels.length];
  const raw = Math.ceil((3 + 4 + 12 + 4 + 32 + frames * count * bits + 3) / 8);
  const head = (writer, bytesApart, isRaw) => {
    writer.put(count === 2 ? PAIR : SINGLE, 3);
    writer.put(0, 4 + 12);
    writer.put(frames === PER_PACKET ? 0 : 1, 1);
    writer.put(bytesApart, 2);
    writer.put(isRaw ? 1 : 0, 1);
    if (frames !== PER_PACKET) writer.put(frames, 32);
  };
  const ended = (writer) => {
    writer.put(END, 3);
    return writer.bytes.slice(0, Math.ceil(writer.at / 8));
  };
  // What is lowest in many bits is noise: it stands apart, as it is.
  const apart = bits === 32 ? 2 : bits === 24 ? 1 : 0;
  const kept = bits - apart * 8 + (count === 2 ? 1 : 0);
  // At worst it is a little longer than the samples, and then they are taken.
  const writer = new Writer(raw * 2 + 256);
  head(writer, apart, false);
  writer.put(0, 16);
  for (const known of factors) {
    writer.put(SHIFT, 8);
    writer.put(4, 3);
    writer.put(known.length, 5);
    for (const factor of known) writer.signed(factor, 16);
  }
  if (apart) for (let i = 0; i < frames; i += 1) for (const channel of channels) writer.put(channel[i] & (2 ** (apart * 8) - 1), apart * 8);
  channels.forEach((channel, k) => writeNumbers(writer, predict(channel.map((sample) => sample >> (apart * 8)), factors[k], SHIFT, kept, true), { start: START, factor: FACTOR, longest: LONGEST }, kept));
  if (writer.at + 3 <= raw * 8) return ended(writer);
  const other = new Writer(raw + 1);
  head(other, 0, true);
  for (let i = 0; i < frames; i += 1) for (const channel of channels) other.signed(channel[i], bits);
  return ended(other);
}

export class LosslessEncoder {
  constructor({ rate, channels, bits }) {
    Object.assign(this, { _rate: rate, _bits: bits, _packets: [], _frames: 0, _filled: 0 });
    this._samples = Array.from({ length: channels }, () => new Int32Array(PER_PACKET));
    // What was learned in a packet is known in the next one.
    this._factors = this._samples.map(() => Int16Array.from(FIRST));
  }

  add(chunk) {
    const most = 2 ** (this._bits - 1);
    for (let i = 0; i < chunk[0].length; i += 1) {
      this._samples.forEach((samples, channel) => {
        samples[this._filled] = Math.max(-most, Math.min(most - 1, Math.round(chunk[Math.min(channel, chunk.length - 1)][i] * most)));
      });
      this._filled += 1;
      if (this._filled === PER_PACKET) this._write();
    }
  }
  _write() {
    this._packets.push(writePacket(this._samples.map((samples) => samples.subarray(0, this._filled)), this._bits, this._factors));
    this._frames += this._filled;
    this._filled = 0;
  }

  end() {
    if (this._filled > 0) this._write();
    const { _packets: packets, _frames: frames, _rate: rate } = this;
    const config = new Uint8Array(24);
    const view = new DataView(config.buffer);
    view.setUint32(0, PER_PACKET);
    config.set([0, this._bits, FACTOR, START, LONGEST, this._samples.length, 0, 255], 4);
    view.setUint32(12, packets.reduce((size, packet) => Math.max(size, packet.length), 0));
    view.setUint32(16, frames ? Math.round(packets.reduce((size, packet) => size + packet.length, 0) * 8 * rate / frames) : 0);
    view.setUint32(20, rate);
    return { config, packets, frames, perPacket: PER_PACKET };
  }
}
