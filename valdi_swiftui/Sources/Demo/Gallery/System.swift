import AVFoundation
import PhotosUI
import SwiftUI

/// What the system has for an app: its camera and the user's photos. `tools/system_check.mjs` uses it.
struct SystemGallery: View {
    var body: some View {
        ScrollView {
            VStack(alignment: .leading, spacing: 24) {
                CameraSection()
                PhotosSection()
                PickerSection()
            }.padding().frame(maxWidth: .infinity, alignment: .leading)
        }
    }
}

/// The camera of an app that has its own screen for it.
@MainActor @Observable private final class Camera: NSObject, AVCapturePhotoCaptureDelegate {
    @ObservationIgnored let session = AVCaptureSession()
    @ObservationIgnored private let output = AVCapturePhotoOutput()
    private(set) var status = AVCaptureDevice.authorizationStatus(for: .video)
    private(set) var isRunning = false
    private(set) var photo: UIImage?
    private(set) var note = "no photo"
    private(set) var zoom: ClosedRange<CGFloat>?

    override init() {
        super.init()
        session.addOutput(output)
    }
    var word: String { switch status { case .notDetermined: "notDetermined"; case .restricted: "restricted"; case .denied: "denied"; case .authorized: "authorized" } }

    func start() async {
        _ = await AVCaptureDevice.requestAccess(for: .video)
        status = AVCaptureDevice.authorizationStatus(for: .video)
        guard status == .authorized, let device = AVCaptureDevice.default(for: .video) else { return }
        do {
            let input = try AVCaptureDeviceInput(device: device)
            session.beginConfiguration()
            session.inputs.forEach(session.removeInput)
            if session.canAddInput(input) { session.addInput(input) }
            session.sessionPreset = .hd1280x720
            session.commitConfiguration()
            session.startRunning()
        } catch { note = error.localizedDescription }
    }
    func stop() {
        session.stopRunning()
        isRunning = false
    }
    func opened() {
        isRunning = true
        if let device = (session.inputs.first as? AVCaptureDeviceInput)?.device, device.maxAvailableVideoZoomFactor > 1 { zoom = 1...device.maxAvailableVideoZoomFactor }
    }
    func shoot() { output.capturePhoto(with: AVCapturePhotoSettings(), delegate: self) }
    nonisolated func photoOutput(_ output: AVCapturePhotoOutput, didFinishProcessingPhoto photo: AVCapturePhoto, error: (any Error)?) {
        let data = photo.fileDataRepresentation()
        Task { @MainActor in
            self.photo = data.flatMap { UIImage(data: $0) }
            note = self.photo.map { "photo \(Int($0.size.width))x\(Int($0.size.height))" } ?? "\(error.map { "\($0)" } ?? "nothing")"
        }
    }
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
        screen.preview.videoGravity = .resizeAspectFill
        return screen
    }
    func updateUIView(_ screen: Screen, context: Context) {}
}

private struct CameraSection: View {
    @State private var camera = Camera()
    var body: some View {
        VStack(alignment: .leading, spacing: 12) {
            Text("Camera").font(.title2.bold())
            Text(verbatim: "camera \(camera.word) \(camera.isRunning ? "running" : "stopped") \(camera.note)").font(.footnote).foregroundStyle(.secondary)
            HStack(spacing: 12) {
                Preview(session: camera.session).background(.black).frame(width: 210, height: 140).clipShape(RoundedRectangle(cornerRadius: 16)).accessibilityElement().accessibilityLabel("Preview")
                if let photo = camera.photo { Image(uiImage: photo).resizable().scaledToFill().frame(width: 105, height: 140).clipShape(RoundedRectangle(cornerRadius: 16)).accessibilityLabel("Taken photo") }
            }
            HStack {
                Button(camera.isRunning ? "Stop camera" : "Start camera") { if camera.isRunning { camera.stop() } else { Task { await camera.start() } } }
                Button("Shoot") { camera.shoot() }.disabled(!camera.isRunning)
            }.buttonStyle(.bordered)
        }
        .onReceive(NotificationCenter.default.publisher(for: AVCaptureSession.didStartRunningNotification)) { if $0.object as? AVCaptureSession === camera.session { camera.opened() } }
    }
}

private struct PhotosSection: View {
    @State private var one: PhotosPickerItem?
    @State private var some: [PhotosPickerItem] = []
    @State private var pictures: [UIImage] = []
    @State private var note = "nothing"
    var body: some View {
        VStack(alignment: .leading, spacing: 12) {
            Text("Photos").font(.title2.bold())
            Text(verbatim: "photos \(note)").font(.footnote).foregroundStyle(.secondary)
            HStack {
                PhotosPicker("Pick one", selection: $one, matching: .images)
                PhotosPicker("Pick two", selection: $some, maxSelectionCount: 2, selectionBehavior: .ordered, matching: .images)
            }.buttonStyle(.bordered)
            HStack { ForEach(pictures.indices, id: \.self) { at in Image(uiImage: pictures[at]).resizable().scaledToFill().frame(width: 72, height: 72).clipShape(RoundedRectangle(cornerRadius: 12)).accessibilityLabel("Picked \(at + 1)") } }
        }
        .onChange(of: one) { show(one.map { [$0] } ?? []) }
        .onChange(of: some) { show(some) }
    }
    private func show(_ items: [PhotosPickerItem]) {
        Task {
            var new: [UIImage] = [], sizes: [String] = []
            for item in items {
                guard let data = try? await item.loadTransferable(type: Data.self), let image = UIImage(data: data) else { continue }
                new.append(image)
                // A JPEG of it, made while the app waits, and one of its own bytes again.
                let jpeg = image.jpegData(compressionQuality: 0.5).flatMap { UIImage(data: $0) }
                sizes.append("\(item.supportedContentTypes[0].preferredFilenameExtension ?? "?") \(Int(image.size.width))x\(Int(image.size.height)) jpeg \(jpeg.map { "\(Int($0.size.width))x\(Int($0.size.height))" } ?? "none")")
            }
            (pictures, note) = (new, sizes.joined(separator: ", "))
        }
    }
}

/// UIKit's picker, as apps bring it into SwiftUI.
private struct ImagePicker: UIViewControllerRepresentable {
    final class Coordinator: NSObject, UINavigationControllerDelegate, UIImagePickerControllerDelegate {
        let done: (UIImage?) -> Void
        init(_ done: @escaping (UIImage?) -> Void) { self.done = done }
        func imagePickerController(_ picker: UIImagePickerController, didFinishPickingMediaWithInfo info: [UIImagePickerController.InfoKey: Any]) { done((info[.editedImage] ?? info[.originalImage]) as? UIImage) }
        func imagePickerControllerDidCancel(_ picker: UIImagePickerController) { done(nil) }
    }
    let source: UIImagePickerController.SourceType, edits: Bool, done: (UIImage?) -> Void
    func makeCoordinator() -> Coordinator { Coordinator(done) }
    func makeUIViewController(context: Context) -> UIImagePickerController {
        let picker = UIImagePickerController()
        picker.sourceType = source
        picker.allowsEditing = edits
        picker.delegate = context.coordinator
        return picker
    }
    func updateUIViewController(_ picker: UIImagePickerController, context: Context) {}
}
private struct PickerSection: View {
    @State private var takes = false
    @State private var chooses = false
    @State private var image: UIImage?
    var body: some View {
        VStack(alignment: .leading, spacing: 12) {
            Text("Image picker").font(.title2.bold())
            Text(verbatim: "picker \(image.map { "\(Int($0.size.width))x\(Int($0.size.height))" } ?? "nothing")").font(.footnote).foregroundStyle(.secondary)
            HStack {
                Button("Take") { takes = true }.disabled(!UIImagePickerController.isSourceTypeAvailable(.camera))
                Button("Choose and cut") { chooses = true }
            }.buttonStyle(.bordered)
            if let image { Image(uiImage: image).resizable().scaledToFit().frame(height: 120).clipShape(RoundedRectangle(cornerRadius: 12)).accessibilityLabel("From the picker") }
        }
        .fullScreenCover(isPresented: $takes) { ImagePicker(source: .camera, edits: false) { take($0) }.ignoresSafeArea() }
        .sheet(isPresented: $chooses) { ImagePicker(source: .photoLibrary, edits: true) { take($0) } }
    }
    private func take(_ image: UIImage?) {
        if let image { self.image = image }
        (takes, chooses) = (false, false)
    }
}
