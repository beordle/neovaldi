// Decodes the videos of an app with the browser's decoder: the page's half of valdi_swiftui's `_VideoDecoder`, as a service
// (page_services.mjs).
//
//   start({ codec }, call)   `call.content` describes the video. Each picture is an answer; it ends when it is stopped, and fails
//                            when it can decode no more
//   decode({ decoder, isKey }, call)   `decoder` is the number of the call that started it

export class Videos {
  constructor(pictures) {
    this._pictures = pictures;
    this._decoders = new Map();
  }

  start({ codec }, call) {
    return new Promise((stopped, fail) => {
      if (!globalThis.VideoDecoder) throw new DOMException('This browser decodes no videos for a page', 'NotSupportedError');
      const decoder = new VideoDecoder({
        error: fail,
        output: (picture) => {
          // A decoder only makes so many before it waits for one to be given back.
          if (call.signal.aborted) picture.close();
          else call.tell(null, { picture: this._pictures.hold(picture) });
        },
      });
      this._decoders.set(call.number, { decoder, hasKey: false, time: 0 });
      call.signal.addEventListener('abort', stopped);
      decoder.configure({ codec, description: call.content, optimizeForLatency: true });
    }).catch((error) => {
      console.warn(`[video] ${codec}: ${error.message}`);
      throw error;
    }).finally(() => {
      const decoder = this._decoders.get(call.number)?.decoder;
      this._decoders.delete(call.number);
      if (decoder && decoder.state !== 'closed') decoder.close();
    });
  }

  decode({ decoder: number, isKey }, { content }) {
    const running = this._decoders.get(number);
    // A decoder starts with a picture that needs none before it.
    if (running?.decoder.state !== 'configured' || (!isKey && !running.hasKey)) return;
    running.hasKey = true;
    running.time += 1;
    running.decoder.decode(new EncodedVideoChunk({ type: isKey ? 'key' : 'delta', timestamp: running.time, data: content }));
  }
}
