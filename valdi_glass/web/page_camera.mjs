// The cameras of the device, as a service of the page (page_services.mjs). Nothing is seen or heard of the user before they allowed it to
// the browser, and only while a call of `open` goes on; what is seen stays in the page.
//
//   known() -> { camera, microphone, cameras, microphones, codes, angle }      at once, as far as the browser says it
//        camera, microphone   whether the page may use them, as page_capture_access.mjs has it
//        cameras              [{ id, name, facing: 'user' | 'environment', isBuiltIn, abilities }], those that look away from the user first.
//                             A browser does not say which there are before the user allows it. Then these are what a page may ask for
//        abilities            what is known of a camera only once it was opened, see `abilitiesOf`
//        codes                the kinds of printed codes that the browser can read, by its own names; none in many
//        angle                by how much the pictures of the sensor are turned to be upright, which the browser has done; 0 for a camera that is
//                             not held in the hand
//   changes({}, call)         tells `known()` each time it is another
//   ask({ microphone }) -> isAllowed     asks the user, if they have not said yet
//   open({ id, width, height }, call)    tells { width, height, camera } when it runs, then a picture each time, { isInterrupted }, and
//                             fails when the camera is taken away. It ends with the call
//   set({ camera, … })        `camera` is the call of `open`; the rest are constraints as `applyConstraints` has them: torch, zoom, focusMode, …
//   photo({ camera, flash, isQuick }, call)           tells { width, height, flash } when it is about to be taken; the JPEG is in `content`. A quick
//                             one is a picture of the video; the camera takes longer for a better one
//   codesSeen({ camera, formats }, call)              tells { codes: [{ text, format, corners }] } while there are any, and once when there are none any more;
//                             corners are from 0 to 1 of the picture

import { MediaPictures } from './page_media_pictures.mjs';
import { Reply } from './page_services.mjs';

const refusal = (message, name) => new DOMException(message, name);
/** Between two looks for codes: a look takes longer than a picture. */
const CODES_EVERY_MS = 100;

const isHeld = () => navigator.userAgentData?.mobile ?? (navigator.maxTouchPoints > 0 && matchMedia('(pointer: coarse)').matches);

function angle() {
  if (!isHeld()) return 0;
  return { 'landscape-primary': 0, 'portrait-primary': 90, 'landscape-secondary': 180, 'portrait-secondary': 270 }[screen.orientation?.type]
    ?? (innerWidth > innerHeight ? 0 : 90);
}

/** What a page can change of an open camera, of what it says that it can. */
function abilitiesOf(track) {
  const { torch, zoom, focusMode, exposureMode, pointsOfInterest, fillLightMode, width, height } = track.getCapabilities?.() ?? {};
  return {
    // Older browsers give a list of what it can be set to.
    hasTorch: torch === true || (Array.isArray(torch) && torch.includes(true)),
    zoom: zoom ? [zoom.min, zoom.max] : undefined,
    focusModes: focusMode ?? [], exposureModes: exposureMode ?? [],
    hasPoints: pointsOfInterest !== undefined && navigator.mediaDevices.getSupportedConstraints().pointsOfInterest === true,
    flashModes: fillLightMode ?? [], largest: width && height ? [width.max, height.max] : undefined,
  };
}

/** Where a camera looks: as it says itself, or as its name does. One that says nothing is at the screen. */
function facingOf(device) {
  const said = device.getCapabilities?.().facingMode?.[0];
  if (said === 'user' || said === 'environment') return said;
  return /\b(back|rear|environment)\b/i.test(device.label) ? 'environment' : 'user';
}

export class Cameras {
  constructor(pictures, access) {
    this._pictures = pictures;
    this._access = access;
    this._abilities = new Map();
    this._facing = new Map();
    this._codes = [];
    this._open = new Map();
  }

  async prepare() {
    this._codes = await globalThis.BarcodeDetector?.getSupportedFormats().catch(() => []) ?? [];
    await this._access.prepare();
    screen.orientation?.addEventListener('change', () => this._tell());
  }
  _tell() { for (const tell of this._access.listeners) tell(); }

  known() {
    const { devices } = this._access;
    const cameras = devices.filter((device) => device.kind === 'videoinput');
    // Without a permission a device has no number and no name, and one stands for all.
    const areNamed = cameras.some((device) => device.deviceId);
    const facings = isHeld() ? ['environment', 'user'] : ['user'];
    const listed = areNamed
      ? cameras.map((device) => ({ id: device.deviceId, name: device.label, facing: this._facing.get(device.deviceId) ?? facingOf(device), isBuiltIn: !/\busb\b|\bvirtual\b/i.test(device.label) }))
      : cameras.length > 0 ? facings.map((facing) => ({ id: facing, name: '', facing, isBuiltIn: true })) : [];
    return {
      camera: this._access.state('camera'), microphone: this._access.state('microphone'), codes: this._codes, angle: angle(),
      cameras: listed.map((camera) => ({ ...camera, abilities: this._abilities.get(camera.id) })).sort((a, b) => a.facing.localeCompare(b.facing)),
      microphones: devices.filter((device) => device.kind === 'audioinput').map((device) => ({ id: device.deviceId || 'microphone', name: device.label })),
    };
  }

  changes(values, call) {
    return new Promise((ended) => {
      const tell = () => call.tell(this.known());
      this._access.listeners.add(tell);
      call.signal.addEventListener('abort', () => {
        this._access.listeners.delete(tell);
        ended();
      });
    });
  }

  async ask({ microphone }) {
    const name = microphone ? 'microphone' : 'camera';
    if (this._access.state(name) === 'granted') return true;
    try {
      const stream = await this._access.open(name, microphone ? { audio: true } : { video: true });
      for (const track of stream.getTracks()) track.stop();
      return true;
    } catch (error) {
      console.warn(`[camera] ${error.message}`);
      return false;
    }
  }

  async open({ id, width, height }, call) {
    const which = id === 'user' || id === 'environment' ? { facingMode: { ideal: id } } : { deviceId: { exact: id } };
    const stream = await this._access.open('camera', { video: { ...which, width: width && { ideal: width }, height: height && { ideal: height } } });
    const [track] = stream.getVideoTracks();
    const video = document.createElement('video');
    const stop = () => {
      this._open.delete(call.number);
      track.stop();
      video.srcObject = null;
    };
    // It may have been over while the user was asked.
    if (call.signal.aborted) return stop();
    Object.assign(video, { muted: true, playsInline: true, srcObject: stream });
    const settings = track.getSettings();
    if (settings.deviceId) {
      if (settings.facingMode) this._facing.set(settings.deviceId, settings.facingMode);
      for (const key of [id, settings.deviceId]) this._abilities.set(key, abilitiesOf(track));
    }
    this._open.set(call.number, { track, video });
    try {
      await video.play();
      await new Promise((ended, fail) => {
        call.signal.addEventListener('abort', ended);
        track.onended = () => fail(refusal('The camera was taken away', 'NotReadableError'));
        // Another app, a call or the system has it for a while.
        track.onmute = () => call.tell({ isInterrupted: true });
        track.onunmute = () => call.tell({ isInterrupted: false });
        call.tell({ width: video.videoWidth, height: video.videoHeight, camera: settings.deviceId ?? id });
        this._tell();
        new MediaPictures(video, this._pictures, call).show();
      });
    } finally { stop(); }
    return undefined;
  }

  _running(number) {
    const open = this._open.get(number);
    if (!open) throw refusal('The camera is not running', 'InvalidStateError');
    return open;
  }

  async set({ camera, ...constraints }) {
    // One set of them takes the place of the one before.
    const open = this._running(camera);
    open.constraints = { ...open.constraints, ...constraints };
    await open.track.applyConstraints({ ...open.track.getConstraints(), advanced: Object.entries(open.constraints).map(([name, value]) => ({ [name]: value })) });
  }

  async photo({ camera, flash = 'off', isQuick = false }, call) {
    const { track, video } = this._running(camera);
    const capture = !isQuick && globalThis.ImageCapture ? new ImageCapture(track) : null;
    const settings = await capture?.getPhotoSettings().catch(() => undefined);
    const width = settings?.imageWidth || video.videoWidth;
    const height = settings?.imageHeight || video.videoHeight;
    // The size is that of the sensor, however it is held.
    const isTurned = (width > height) !== (video.videoWidth > video.videoHeight);
    call.tell({ width: isTurned ? height : width, height: isTurned ? width : height, flash: flash === 'flash' });
    // Not every camera takes a photo beside its video. Then the photo is a picture of the video.
    const blob = await capture?.takePhoto(flash === 'off' ? {} : { fillLightMode: flash }).catch(() => null) ?? await frameOf(video);
    const content = new Uint8Array(await blob.arrayBuffer());
    return new Reply(null, { content });
  }

  codesSeen({ camera, formats }, call) {
    const { video } = this._running(camera);
    return new Promise((ended, fail) => {
      const detector = new BarcodeDetector({ formats });
      let timer;
      let hadAny = false;
      const look = async () => {
        try {
          const codes = video.readyState >= 2 ? await detector.detect(video) : [];
          if (call.signal.aborted) return;
          if (codes.length > 0 || hadAny) {
            call.tell({ codes: codes.map(({ rawValue, format, cornerPoints }) => ({
              text: rawValue, format, corners: cornerPoints.map(({ x, y }) => [x / video.videoWidth, y / video.videoHeight]),
            })) });
          }
          hadAny = codes.length > 0;
          timer = setTimeout(look, CODES_EVERY_MS);
        } catch (error) { fail(error); }
      };
      call.signal.addEventListener('abort', () => {
        clearTimeout(timer);
        ended();
      });
      look();
    });
  }
}

async function frameOf(video) {
  const canvas = new OffscreenCanvas(video.videoWidth, video.videoHeight);
  canvas.getContext('2d').drawImage(video, 0, 0);
  return canvas.convertToBlob({ type: 'image/jpeg', quality: 0.92 });
}
