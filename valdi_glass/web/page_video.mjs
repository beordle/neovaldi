// Decodes the videos of an app with the browser's decoder: the page's half of valdi_swiftui's `_VideoDecoder`.
//
//   new Videos(show)   `show(decoder, picture, width, height)` is called for each picture, and with
//                      picture 0 when a decoder can decode no more
//     start(decoder, codec, description), decode(decoder, picture, isKey), stop(decoder)
//     picture(number)  a decoded picture, as what a canvas or a texture is made from
//     release(number)  a picture that is no longer needed: a decoder only makes so many before it waits

export class Videos {
  constructor(show) {
    this._show = show;
    this._decoders = new Map();
    this._pictures = new Map();
    this._last = 0;
  }

  picture(number) { return this._pictures.get(number); }

  release(number) {
    this._pictures.get(number)?.close();
    this._pictures.delete(number);
  }

  start(id, codec, description) {
    const fail = (error) => {
      if (this._decoders.get(id) !== running) return;
      this._decoders.delete(id);
      console.warn(`[video] ${codec}: ${error.message}`);
      this._show(id, 0, 0, 0);
    };
    const running = { decoder: null, hasKey: false, time: 0 };
    this._decoders.set(id, running);
    // The app hears of a failure in a turn of its own, not while it is starting the decoder.
    if (!globalThis.VideoDecoder) {
      setTimeout(fail, 0, new Error('This browser decodes no videos for a page'));
      return;
    }
    running.decoder = new VideoDecoder({
      error: fail,
      output: (picture) => {
        if (this._decoders.get(id) !== running) return picture.close();
        this._pictures.set(++this._last, picture);
        return this._show(id, this._last, picture.displayWidth, picture.displayHeight);
      },
    });
    try { running.decoder.configure({ codec, description, optimizeForLatency: true }); } catch (error) { setTimeout(fail, 0, error); }
  }

  decode(id, data, isKey) {
    const running = this._decoders.get(id);
    // A decoder starts with a picture that needs none before it.
    if (running?.decoder?.state !== 'configured' || (!isKey && !running.hasKey)) return;
    running.hasKey = true;
    running.time += 1;
    running.decoder.decode(new EncodedVideoChunk({ type: isKey ? 'key' : 'delta', timestamp: running.time, data }));
  }

  stop(id) {
    const decoder = this._decoders.get(id)?.decoder;
    this._decoders.delete(id);
    if (decoder && decoder.state !== 'closed') decoder.close();
  }
}
