// Uses the files of a page (valdi_glass/web/page_files.mjs) as a WASI program does, for the tests of them.
import { Errno, MemoryFiles } from '../web/page_files.mjs';

export { Errno };
const MAY_WRITE = 1n << 6n;

/** The calls as a program makes them: everything through its memory. */
export function program(files = new MemoryFiles(), room = 65536) {
  const memory = { buffer: new ArrayBuffer(room) };
  const wasi = files.wasi(() => memory);
  const view = () => new DataView(memory.buffer);
  const put = (content, at = 1024) => { new Uint8Array(memory.buffer).set(content, at); return [at, content.length]; };
  const text = (value, at) => put(new TextEncoder().encode(value), at);
  const vector = (at, size) => { view().setUint32(0, at, true); view().setUint32(4, size, true); return [0, 1]; };
  return {
    files, wasi,
    open(path, how = 0, flags = 0) {
      const error = wasi.path_open(3, 1, ...text(path), how, MAY_WRITE, 0n, flags, 16);
      return error ? { error } : { descriptor: view().getUint32(16, true) };
    },
    write(descriptor, value) { return wasi.fd_write(descriptor, ...vector(...text(value)), 16); },
    /** Bytes at a place of a file, and back. */
    put(descriptor, content, at) { return wasi.fd_pwrite(descriptor, ...vector(...put(content, 4096)), BigInt(at), 16); },
    get(descriptor, at, size) {
      const error = wasi.fd_pread(descriptor, ...vector(4096, size), BigInt(at), 16);
      return error || new Uint8Array(memory.buffer, 4096, view().getUint32(16, true)).slice();
    },
    read(descriptor, size) {
      const error = wasi.fd_read(descriptor, ...vector(2048, size), 16);
      return error || new TextDecoder().decode(new Uint8Array(memory.buffer, 2048, view().getUint32(16, true)));
    },
    seek(descriptor, offset, from) { return wasi.fd_seek(descriptor, BigInt(offset), from, 16) || Number(view().getBigUint64(16, true)); },
    stat(path) {
      const error = wasi.path_filestat_get(3, 0, ...text(path), 128);
      return error ? { error } : { type: view().getUint8(144), size: Number(view().getBigUint64(160, true)) };
    },
    list(descriptor, room) {
      const names = [];
      for (let cookie = 0n; ;) {
        const error = wasi.fd_readdir(descriptor, 4096, room, cookie, 16);
        if (error) throw new Error(`It is not listed: ${error}`);
        const used = view().getUint32(16, true);
        let at = 0;
        while (at + 24 <= used) {
          const size = view().getUint32(4096 + at + 16, true);
          if (at + 24 + size > used) break;
          names.push(new TextDecoder().decode(new Uint8Array(memory.buffer, 4096 + at + 24, size)));
          cookie = view().getBigUint64(4096 + at, true);
          at += 24 + size;
        }
        if (used < room) return names;
      }
    },
    path: (name, value, ...rest) => wasi[name](3, ...text(value), ...rest),
    setDate: (value, ms) => wasi.path_filestat_set_times(3, 0, ...text(value), 0n, BigInt(ms) * 1000000n, 4),
    rename: (from, to) => wasi.path_rename(3, ...text(from), 3, ...text(to, 1500)),
  };
}
