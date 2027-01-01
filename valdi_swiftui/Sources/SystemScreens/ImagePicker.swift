import AVFoundation
import PhotosUI
import SwiftUI

/// What the system shows for UIKit, made of SwiftUI and the modules that have the camera and the photos.
@MainActor public enum SystemScreens {
    public static func install() {
        UIImagePickerController._system = ImagePicker.self
        UIActivityViewController._makeScreen = ActivityScreen.make
    }
}

@MainActor @Observable private final class ImagePicker: _ImagePickerSystem {
    static func hasCamera(_ device: UIImagePickerController.CameraDevice?) -> Bool {
        let status = AVCaptureDevice.authorizationStatus(for: .video)
        return (status == .notDetermined || status == .authorized) && (device.map { camera($0) != nil } ?? (AVCaptureDevice.default(for: .video) != nil))
    }
    static func hasFlash(_ device: UIImagePickerController.CameraDevice) -> Bool { camera(device)?.hasFlash == true }
    /// The widest one of that side comes first.
    static func camera(_ device: UIImagePickerController.CameraDevice) -> AVCaptureDevice? {
        AVCaptureDevice.DiscoverySession(deviceTypes: [.builtInWideAngleCamera, .builtInDualCamera, .builtInDualWideCamera, .builtInTripleCamera, .builtInTrueDepthCamera, .external], mediaType: .video,
                                         position: device == .front ? .front : .back).devices.first
    }

    enum Step { case choosing, looking, seen(UIImage), cutting(UIImage), failed }
    var step = Step.choosing
    /// Goes up when the app changed something of the picker, for what is shown to follow.
    private(set) var changes = 0
    @ObservationIgnored private(set) weak var picker: UIImagePickerController?
    @ObservationIgnored private(set) var shooting: Shooting?
    @ObservationIgnored private let library = LibraryListener()
    /// Where the photo is, for a chosen one. It is the app's once it was told of it, as on a device: it may play or read it at any time after that.
    @ObservationIgnored private var file: URL?

    init(_ picker: UIImagePickerController) {
        self.picker = picker
        guard picker.sourceType == .camera else { return }
        step = .looking
        shooting = Shooting { [weak self] in self?.took($0) } failed: { [weak self] in self?.step = .failed }
    }
    isolated deinit { forget() }
    func makeScreen() -> UIViewController {
        guard let picker, picker.sourceType != .camera else { return UIHostingController(rootView: CameraScreen(system: self)) }
        var configuration = PHPickerConfiguration()
        configuration.filter = .any(of: picker._kinds.map { $0 == "public.movie" ? .videos : .images })
        configuration.preferredAssetRepresentationMode = .compatible
        let chooser = PHPickerViewController(configuration: configuration)
        chooser.delegate = library
        library.chosen = { [weak self] in self?.chose($0) }
        return UIHostingController(rootView: LibraryScreen(system: self, chooser: chooser))
    }
    /// Takes away a photo that the app never hears of.
    private func forget() {
        if let file { try? FileManager.default.removeItem(at: file.deletingLastPathComponent()) }
        file = nil
    }
    func changed() {
        changes += 1
        if let picker { shooting?.use(picker.cameraDevice) }
    }
    func takePicture() { if let picker { shooting?.shoot(picker.cameraFlashMode) } }

    func cancel() {
        forget()
        guard let picker else { return }
        if let delegate = picker.delegate { delegate.imagePickerControllerDidCancel(picker) } else { picker.dismiss(animated: true) }
    }
    private func took(_ photo: UIImage) {
        guard let picker else { return }
        // An app with its own controls has the photo at once.
        if picker.showsCameraControls { step = picker.allowsEditing ? .cutting(photo) : .seen(photo) } else { use(photo) }
    }
    private func chose(_ results: [PHPickerResult]) {
        guard let provider = results.first?.itemProvider else { return cancel() }
        let isVideo = provider.hasItemConformingToTypeIdentifier("public.movie")
        provider.loadFileRepresentation(forTypeIdentifier: isVideo ? "public.movie" : "public.image") { file, error in
            // The file goes when this returns, and the app may want it later.
            let kept = file.flatMap { file -> URL? in
                let folder = FileManager.default.temporaryDirectory.appendingPathComponent("picked-" + UUID().uuidString)
                let kept = folder.appendingPathComponent(file.lastPathComponent)
                do {
                    try FileManager.default.createDirectory(at: folder, withIntermediateDirectories: true)
                    try FileManager.default.moveItem(at: file, to: kept)
                    return kept
                } catch { return nil }
            }
            if kept == nil { print("What was chosen cannot be read: \(error.map { "\($0)" } ?? "there is no room for it")") }
            Task { @MainActor in self.loaded(kept, isVideo) }
        }
    }
    private func loaded(_ file: URL?, _ isVideo: Bool) {
        self.file = file
        guard let picker, let file else { return cancel() }
        if isVideo { return tell([.mediaType: "public.movie", .mediaURL: file]) }
        guard let photo = (try? Data(contentsOf: file)).flatMap({ UIImage(data: $0) }) else {
            print("\(file.lastPathComponent) is a kind of picture that cannot be read here")
            return cancel()
        }
        if picker.allowsEditing { step = .cutting(photo) } else { use(photo) }
    }
    func use(_ photo: UIImage, _ part: CGRect? = nil) {
        var info: [UIImagePickerController.InfoKey: Any] = [.mediaType: "public.image", .originalImage: photo]
        info[.imageURL] = file
        if let part {
            info[.cropRect] = part
            info[.editedImage] = photo._part(part)
        }
        tell(info)
    }
    private func tell(_ info: [UIImagePickerController.InfoKey: Any]) {
        guard let picker else { return }
        file = nil
        if let delegate = picker.delegate { delegate.imagePickerController(picker, didFinishPickingMediaWithInfo: info) } else { picker.dismiss(animated: true) }
    }
}
@MainActor private final class LibraryListener: PHPickerViewControllerDelegate {
    var chosen: ([PHPickerResult]) -> Void = { _ in }
    func picker(_ picker: PHPickerViewController, didFinishPicking results: [PHPickerResult]) { chosen(results) }
}

/// The camera behind the screen.
@MainActor private final class Shooting: NSObject, AVCapturePhotoCaptureDelegate {
    let session = AVCaptureSession()
    private let output = AVCapturePhotoOutput(), took: (UIImage) -> Void, failed: () -> Void
    private var device: UIImagePickerController.CameraDevice?
    init(took: @escaping (UIImage) -> Void, failed: @escaping () -> Void) {
        (self.took, self.failed) = (took, failed)
        super.init()
        session.sessionPreset = .photo
        session.addOutput(output)
    }
    func use(_ device: UIImagePickerController.CameraDevice) {
        guard device != self.device else { return }
        self.device = device
        guard let camera = ImagePicker.camera(device) ?? AVCaptureDevice.default(for: .video), let input = try? AVCaptureDeviceInput(device: camera) else { return failed() }
        session.beginConfiguration()
        session.inputs.forEach(session.removeInput)
        session.addInput(input)
        session.commitConfiguration()
    }
    func shoot(_ flash: UIImagePickerController.CameraFlashMode) {
        guard output.captureReadiness == .ready else { return }
        let settings = AVCapturePhotoSettings(), mode: AVCaptureDevice.FlashMode = switch flash { case .off: .off; case .auto: .auto; case .on: .on }
        if output.supportedFlashModes.contains(mode) { settings.flashMode = mode }
        output.capturePhoto(with: settings, delegate: self)
    }
    nonisolated func photoOutput(_ output: AVCapturePhotoOutput, didFinishProcessingPhoto photo: AVCapturePhoto, error: (any Error)?) {
        let data = photo.fileDataRepresentation()
        Task { @MainActor in if let image = data.flatMap({ UIImage(data: $0) }) { took(image) } }
    }
}

private struct Controller: UIViewControllerRepresentable {
    let controller: UIViewController
    func makeUIViewController(context: Context) -> UIViewController { controller }
    func updateUIViewController(_ controller: UIViewController, context: Context) {}
}
private struct Overlay: UIViewRepresentable {
    let view: UIView
    func makeUIView(context: Context) -> UIView { view }
    func updateUIView(_ view: UIView, context: Context) {}
}
private struct Preview: UIViewRepresentable {
    final class Screen: UIView {
        override class var layerClass: AnyClass { AVCaptureVideoPreviewLayer.self }
        var preview: AVCaptureVideoPreviewLayer { layer as! AVCaptureVideoPreviewLayer }
    }
    let session: AVCaptureSession
    func makeUIView(context: Context) -> Screen {
        let screen = Screen()
        screen.preview.session = session
        screen.preview.videoGravity = .resizeAspect
        return screen
    }
    func updateUIView(_ screen: Screen, context: Context) {}
}

private struct LibraryScreen: View {
    let system: ImagePicker, chooser: PHPickerViewController
    var body: some View { if case .cutting(let photo) = system.step { CutScreen(system: system, photo: photo) } else { Controller(controller: chooser) } }
}

private struct CameraScreen: View {
    let system: ImagePicker
    @Environment(\.locale) private var locale
    private var isChinese: Bool { locale.language.languageCode?.identifier == "zh" }
    var body: some View {
        ZStack {
            Color.black.ignoresSafeArea()
            switch system.step {
            case .cutting(let photo): CutScreen(system: system, photo: photo)
            case .seen(let photo):
                VStack {
                    Image(uiImage: photo).resizable().scaledToFit().frame(maxWidth: .infinity, maxHeight: .infinity).accessibilityLabel(isChinese ? "照片" : "Photo")
                    HStack {
                        Button(isChinese ? "重拍" : "Retake") { system.step = .looking }
                        Spacer()
                        Button(isChinese ? "使用照片" : "Use Photo") { system.use(photo) }
                    }.padding(24)
                }
            case .failed:
                ContentUnavailableView {
                    Label(isChinese ? "不能使用相机" : "The Camera Cannot Be Used", systemImage: "camera")
                } description: { Text(isChinese ? "请在浏览器中允许此网页使用相机。" : "Allow this page to use the camera in your browser.") } actions: { Button(isChinese ? "取消" : "Cancel") { system.cancel() } }
            case .looking, .choosing: camera
            }
        }
        .foregroundStyle(.white).tint(.white).environment(\.colorScheme, .dark)
    }

    @ViewBuilder private var camera: some View {
        // Whoever is shown here does not hold the picker, which holds this.
        let _ = system.changes, overlay = system.picker?.cameraOverlayView, showsControls = system.picker?.showsCameraControls != false
        ZStack {
            if let shooting = system.shooting {
                Preview(session: shooting.session)
                    .onAppear {
                        shooting.use(system.picker?.cameraDevice ?? .rear)
                        shooting.session.startRunning()
                    }
                    .onDisappear { shooting.session.stopRunning() }
                    .onReceive(NotificationCenter.default.publisher(for: AVCaptureSession.runtimeErrorNotification)) { if $0.object as? AVCaptureSession === shooting.session { system.step = .failed } }
            }
            if let overlay { Overlay(view: overlay) }
            if showsControls {
                VStack {
                    Spacer()
                    ZStack {
                        HStack {
                            Button(isChinese ? "取消" : "Cancel") { system.cancel() }
                            Spacer()
                            if ImagePicker.camera(.front) != nil, ImagePicker.camera(.rear) != nil {
                                Button { system.picker.map { $0.cameraDevice = $0.cameraDevice == .front ? .rear : .front } } label: { Image(systemName: "arrow.triangle.2.circlepath.camera").font(.title2) }
                                    .accessibilityLabel(isChinese ? "切换相机" : "Switch Camera")
                            }
                        }
                        Button { system.takePicture() } label: {
                            Circle().fill(.white).frame(width: 58, height: 58).padding(5).overlay { Circle().stroke(.white, lineWidth: 3) }.contentShape(Circle())
                        }.buttonStyle(.plain).accessibilityLabel(isChinese ? "拍照" : "Take Picture")
                    }.padding(24)
                }
            }
        }
    }
}

/// The user moves and enlarges the photo under a square.
private struct CutScreen: View {
    let system: ImagePicker, photo: UIImage
    @State private var zoom = 1.0
    @State private var offset = CGSize.zero
    @State private var before: (zoom: Double, offset: CGSize)?
    @Environment(\.locale) private var locale
    private var isChinese: Bool { locale.language.languageCode?.identifier == "zh" }

    /// How many points a pixel has.
    private func scale(_ side: CGFloat, _ zoom: Double) -> CGFloat { side / min(photo.size.width, photo.size.height) * zoom }
    /// The square stays full.
    private func held(_ offset: CGSize, _ side: CGFloat, _ zoom: Double) -> CGSize {
        let scale = scale(side, zoom), room = CGSize(width: max(0, photo.size.width * scale - side) / 2, height: max(0, photo.size.height * scale - side) / 2)
        return CGSize(width: min(max(offset.width, -room.width), room.width), height: min(max(offset.height, -room.height), room.height))
    }
    private func part(_ side: CGFloat) -> CGRect {
        let scale = scale(side, zoom), length = side / scale
        let place = CGRect(x: (photo.size.width - length) / 2 - offset.width / scale, y: (photo.size.height - length) / 2 - offset.height / scale, width: length, height: length)
        // In pixels.
        return CGRect(x: place.minX * photo.scale, y: place.minY * photo.scale, width: place.width * photo.scale, height: place.height * photo.scale)
    }

    var body: some View {
        GeometryReader { room in
            let side = min(room.size.width, room.size.height), scale = scale(side, zoom)
            ZStack {
                // The photo is larger than the room, and takes no more of it.
                Color.black.overlay { Image(uiImage: photo).resizable().frame(width: photo.size.width * scale, height: photo.size.height * scale).offset(offset) }.clipped()
                Rectangle().stroke(.white, lineWidth: 1).frame(width: side, height: side)
                VStack {
                    Text(isChinese ? "移动和缩放" : "Move and Scale").font(.headline).padding(24)
                    Spacer()
                    HStack {
                        Button(isChinese ? "取消" : "Cancel") { system.cancel() }
                        Spacer()
                        Button(isChinese ? "选取" : "Choose") { system.use(photo, part(side)) }
                    }.padding(24)
                }
            }
            .contentShape(Rectangle())
            .gesture(DragGesture().onChanged { change in
                let start = before ?? (zoom, offset)
                before = start
                offset = held(CGSize(width: start.offset.width + change.translation.width, height: start.offset.height + change.translation.height), side, zoom)
            }.onEnded { _ in before = nil })
            .simultaneousGesture(MagnifyGesture().onChanged { change in
                let start = before ?? (zoom, offset)
                before = start
                zoom = min(max(start.zoom * change.magnification, 1), 8)
                offset = held(CGSize(width: start.offset.width * zoom / start.zoom, height: start.offset.height * zoom / start.zoom), side, zoom)
            }.onEnded { _ in before = nil })
        }
        .foregroundStyle(.white).tint(.white)
    }
}
