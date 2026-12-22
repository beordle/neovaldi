# Skyglass Valdi preview

`src/Skyglass.tsx` renders the controls on iOS and Android using Valdi and the
OpenCraft design gallery. The host places its sky renderer behind the transparent
Valdi surface at the same size. If used without a renderer, the component draws
tinted panels over its own solid background.

`src/scene.ts` defines the scene message. A host provides `safeAreaTop`,
`safeAreaBottom`, `reduceMotion` and `onSceneChange(sceneJson)`. Panes use
logical points in the component's coordinate space, ordered as conditions, time
selector and wind slider. Valdi sends snapshots on layout or control updates.
The renderer uses display callbacks to advance the palette and cloud drift and
stops drawing once a paused scene has settled. Each backend renders one shared
sky texture at 42% of display width and height and then composites the frosted
panes, the refracted edge and highlights. The TypeScript layer also renders and
updates all foreground text and controls.

The GLSL and Metal entry points are generated from the same `sky.inc` and
`glass.inc`. Android uses OpenGL ES 3.0. The iOS preview uses MetalKit.

## Build and run

Use a configured Valdi checkout matching the vendored runtime in
`app/native/valdi-model/modules/vela-valdi-model`. Set `VALDI_BAZEL` when the
checkout's required Bazel is outside PATH. Android builds also need an SDK with
the API 37 platform. The Apple build targets an arm64 iOS simulator.

```sh
VALDI_WORKSPACE=/path/to/valdi ANDROID_HOME=/path/to/android-sdk \
  node design/valdi/skyglass/build.mjs all /tmp/skyglass-preview

adb -d install -r /tmp/skyglass-preview/Skyglass-Valdi.apk
adb -d shell am start -n com.lightvela.skyglass/.MainActivity
xcrun simctl install booted /tmp/skyglass-preview/SkyglassValdi.app
xcrun simctl launch booted com.lightvela.skyglass
```

Pass `ios` or `android` to build only that preview. To use matching runtime
artifacts from a different checkout, set `VALDI_ANDROID_AAR` to its runtime AAR
and `VALDI_IOS_FRAMEWORKS` to the directory containing its simulator
`VelaValdi.framework`.

The sky positions and weather readouts are presets. Use **Pause** and **Rim**
together to compare the glass at a fixed cloud position.

## Lab

Open **Lab** from the main sky screen.

- **Lens** follows a drag across the sky and magnifies the clouds through its curved rim.
- **Ripple** starts at the tapped point. **Pulse** places a wave at the center.
- **Time** scrubs the sky palette continuously and shows the corresponding preview time.
- **Split** moves a divider across a single frosted pane, with refraction on the right.

The shared scene message includes the active effect and gesture coordinates.
Native display callbacks animate the ripple. Pausing freezes the clouds and
keeps the Lab controls available.
