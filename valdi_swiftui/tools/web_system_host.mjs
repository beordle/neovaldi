// Stands in for a page: turns the event loop for `WebSystemCheck`, and is the server that it talks to.
import { createHash } from 'node:crypto';
import { mkdtemp, readFile, writeFile } from 'node:fs/promises';
import { createServer } from 'node:http';
import { tmpdir } from 'node:os';
import { WASI } from 'node:wasi';
import { gunzipSync } from 'node:zlib';
import { addLanguagePacks, packNames } from '../../valdi_glass/web/page_languages.mjs';
import { transfers } from '../../valdi_glass/web/page_native_app.mjs';

const server = createServer(async (request, response) => {
  let body = '';
  for await (const chunk of request) body += chunk;
  const paths = {
    '/echo': () => response.writeHead(request.method === 'POST' ? 201 : 200, { 'X-Kind': 'echo' })
      .end(`${request.method} ${request.headers['x-api-key']} ${body}`),
    '/moved': () => response.writeHead(302, { Location: '/echo' }).end(),
    '/large': () => response.writeHead(200, { 'Content-Length': 300000 }).end(Buffer.alloc(300000, 7)),
    '/slow': () => {},
  };
  (paths[request.url] ?? (() => response.writeHead(404).end()))();
});
// Short text frames, which it sends back. "close" closes.
server.on('upgrade', (request, socket) => {
  const accept = createHash('sha1').update(`${request.headers['sec-websocket-key']}258EAFA5-E914-47DA-95CA-C5AB0DC85B11`).digest('base64');
  socket.write(`HTTP/1.1 101 Switching Protocols\r\nUpgrade: websocket\r\nConnection: Upgrade\r\nSec-WebSocket-Accept: ${accept}\r\n\r\n`);
  socket.on('error', () => {});
  socket.on('data', (frame) => {
    if ((frame[0] & 15) !== 1) return;
    const content = frame.subarray(6, 6 + (frame[1] & 127)).map((byte, i) => byte ^ frame[2 + (i % 4)]);
    if (`${content}` === 'close') socket.end(Buffer.from([0x88, 2, 1001 >> 8, 1001 & 255]));
    else socket.write(Buffer.concat([Buffer.from([0x81, content.length]), content]));
  });
});
await new Promise((listens) => server.listen(0, '127.0.0.1', listens));
server.unref(); // Once nothing else is left to wait for, the check is over.

// Foundation looks for the program where it is told that it is.
const folder = await mkdtemp(`${tmpdir()}/web-system-`);
await writeFile(`${folder}/app`, '');
const wasi = new WASI({ version: 'preview1', args: ['/tmp/app'], preopens: { '/tmp': folder },
  env: { HOME: '/tmp', TMPDIR: '/tmp', SERVER: `http://127.0.0.1:${server.address().port}` }, returnOnExit: false });
let app;
let timer;
const system = {
  ...transfers(() => app),
  wake(milliseconds) { clearTimeout(timer); timer = setTimeout(() => app.web_tasks_run(), milliseconds); },
};
const { instance } = await WebAssembly.instantiate(await readFile(process.argv[2]), { ...wasi.getImportObject(), web_system: system });
app = instance.exports;
wasi.initialize({ exports: { memory: app.memory } });
app._initialize();
// As for a reader of French and Norwegian, in an app that writes Chinese. German is then written in English.
const [, , , languages] = process.argv;
const names = packNames(JSON.parse(await readFile(`${languages}/index.json`)), ['zh', 'encodings', 'transforms'], ['fr-CA', 'nb-NO', 'en']);
if (`${names}` !== 'base,zh,encodings,transforms,fr,no') throw new Error(`Packs: ${names}`);
addLanguagePacks(app, await Promise.all(names.map(async (name) => gunzipSync(await readFile(`${languages}/${name}.pack`)))));
app.web_tasks_install();
app.__main_argc_argv(0, 0);
