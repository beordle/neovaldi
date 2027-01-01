// The pictures of a playing video, of a file or a camera, as they come.
//
//   new MediaPictures(video, pictures, call).show()     tells `call` each picture, held by `pictures` (page_pictures.mjs), for as long as it goes on

/** How many of them the app may have before it gives one back. */
const MOST_PICTURES = 2;

export class MediaPictures {
  constructor(video, pictures, call) {
    Object.assign(this, { _video: video, _pictures: pictures, _call: call, _away: 0, _isBehind: false });
  }

  show() {
    const { _video: video, _call: call } = this;
    const next = (work) => (video.requestVideoFrameCallback ? video.requestVideoFrameCallback(work) : requestAnimationFrame(work));
    const show = () => {
      if (call.signal.aborted) return;
      this._give();
      next(show);
    };
    next(show);
    // One that stands still has its picture too, and another when it is sent to another time.
    for (const event of ['loadeddata', 'seeked']) video.addEventListener(event, () => this._give(), { signal: call.signal });
    this._give();
  }

  _give() {
    const { _video: video, _call: call } = this;
    if (call.signal.aborted || video.readyState < 2 || !video.videoWidth) return;
    // One that comes while the app has enough is left out, but not the last.
    this._isBehind = this._away >= MOST_PICTURES;
    if (this._isBehind) return;
    this._away += 1;
    // The element itself is shown where there is no such thing; it is not to be closed.
    const picture = globalThis.VideoFrame ? new VideoFrame(video, { timestamp: Math.round(performance.now() * 1000) }) : video;
    call.tell(null, { picture: this._pictures.hold(picture, () => {
      this._away -= 1;
      // Later: the app is in the middle of giving one back.
      if (this._isBehind) queueMicrotask(() => this._give());
    }) });
  }
}
