// What an app's modules of the system ask the browser for: its camera, the user's pictures, a decoder. It is the page's
// half of valdi_swiftui's `HostServices`, and knows as little of any one service as that does.
//
//   const services = new Services(answer, pictures, { camera: new Cameras(…), … })
//     answer(call, kind, values, content, picture)   hands an answer to the app; `kind` is one of ANSWER, `values` anything
//                            that JSON has, `content` a Uint8Array or undefined, `picture` a number of `pictures` (page_pictures.mjs) or 0
//     prepare()              waits until each service knows what it is to answer at once
//     call(call, function, values, content), cancel(call)
//
// A service is an object. The app calls its methods by name ("camera.open") with (values, call), where `call` has
//     content                the bytes that came with it
//     number                 by which other calls name this one
//     signal                 an AbortSignal: the call is over. Nobody waits for it any more, or it ended or failed by itself: what it holds is given back then
//     tell(values, { content, picture })   gives one of several answers
// What the method returns is the last answer, or a promise of it: a value for `values`, or a `Reply`. What it throws tells the app
// why not, by the names that browsers have for such things. A method whose name starts with _ is its own.

export const ANSWER = { one: 0, last: 1, failure: 2 };

export class Reply {
  constructor(values, { content, picture = 0 } = {}) { Object.assign(this, { values, content, picture }); }
}

const failure = (error) => ({ name: error?.name ?? 'Error', message: String(error?.message ?? error) });

export class Services {
  constructor(answer, pictures, services) {
    this._answer = answer;
    this._pictures = pictures;
    this._services = services;
    this._open = new Map();
  }

  async prepare() {
    // A browser that says nothing does not keep the app from starting.
    const enough = new Promise((resolve) => { setTimeout(resolve, 2000); });
    await Promise.race([enough, Promise.all(Object.entries(this._services).map(async ([name, service]) => {
      try { await service.prepare?.(); } catch (error) { console.warn(`[${name}] ${failure(error).message}`); }
    }))]);
  }

  call(number, name, values, content) {
    const stop = new AbortController();
    // A call that wants no answer has no number to be answered or stopped by.
    if (number !== 0) this._open.set(number, stop);
    const isOpen = () => number !== 0 && this._open.get(number) === stop;
    const tell = (kind, reply) => {
      const isLast = kind !== ANSWER.one;
      const isHeard = isOpen();
      if (isHeard && isLast) this._open.delete(number);
      try {
        if (isHeard) this._answer(number, kind, reply.values, reply.content, reply.picture);
        else if (reply.picture) this._pictures.drop(reply.picture);
      } finally { if (isLast) stop.abort(); }
    };
    const end = (result) => tell(ANSWER.last, result instanceof Reply ? result : new Reply(result));
    const fail = (error) => {
      if (number === 0) console.warn(`[${name}] ${failure(error).message}`);
      tell(ANSWER.failure, new Reply(failure(error)));
    };
    try {
      const [service, method] = name.split('.');
      const run = method.startsWith('_') ? undefined : this._services[service]?.[method];
      if (typeof run !== 'function') throw new DOMException(`The page has no ${name}`, 'NotSupportedError');
      const call = { number, content, signal: stop.signal, tell: (more, rest) => tell(ANSWER.one, new Reply(more, rest)) };
      const result = run.call(this._services[service], values, call);
      if (typeof result?.then === 'function') result.then(end, fail);
      else end(result);
    } catch (error) { fail(error); }
  }

  cancel(number) {
    const stop = this._open.get(number);
    this._open.delete(number);
    stop?.abort();
  }
}
