import AVFoundation
import Foundation
import HostServices
@testable import SwiftUI
import SystemScreens
import Testing
@testable import UIKit

@MainActor private final class PictureRenderer: _MeshRenderer {
    var shown: [UInt32: CGImage] = [:]
    func setProgram(_ id: UInt32, _ source: String) {}
    func setMesh(_ id: UInt32, corners: UnsafeRawBufferPointer, indices: UnsafeRawBufferPointer) {}
    func setPicture(_ id: UInt32, _ image: CGImage) {}
    func draw(_ id: UInt32, _ size: CGSize, background: SIMD4<Float>, _ draws: [_MeshDraw], uniforms: [UInt8]) {}
    func show(_ id: UInt32, _ image: CGImage, _ fit: CGImage._Fit?) { shown[id] = image }
    func drop(_ id: UInt32) { shown[id] = nil }
}

/// As apps show a camera.
private struct Preview: UIViewRepresentable {
    final class Screen: UIView {
        override class var layerClass: AnyClass { AVCaptureVideoPreviewLayer.self }
        var preview: AVCaptureVideoPreviewLayer { layer as! AVCaptureVideoPreviewLayer }
    }
    let session: AVCaptureSession, gravity: AVLayerVideoGravity
    var made: (Screen) -> Void = { _ in }
    func makeUIView(context: Context) -> Screen {
        let view = Screen()
        view.preview.session = session
        view.preview.videoGravity = gravity
        made(view)
        return view
    }
    func updateUIView(_ view: Screen, context: Context) {}
}
private final class Photographer: NSObject, AVCapturePhotoCaptureDelegate {
    var told: [String] = [], file: Data?, error: AVError?
    func photoOutput(_ output: AVCapturePhotoOutput, willBeginCaptureFor resolvedSettings: AVCaptureResolvedPhotoSettings) { told.append("begin \(resolvedSettings.photoDimensions.width)x\(resolvedSettings.photoDimensions.height)") }
    func photoOutput(_ output: AVCapturePhotoOutput, willCapturePhotoFor resolvedSettings: AVCaptureResolvedPhotoSettings) { told.append("will") }
    func photoOutput(_ output: AVCapturePhotoOutput, didCapturePhotoFor resolvedSettings: AVCaptureResolvedPhotoSettings) { told.append("did") }
    func photoOutput(_ output: AVCapturePhotoOutput, didFinishProcessingPhoto photo: AVCapturePhoto, error: (any Error)?) {
        told.append("photo")
        file = photo.fileDataRepresentation()
    }
    func photoOutput(_ output: AVCapturePhotoOutput, didFinishCaptureFor resolvedSettings: AVCaptureResolvedPhotoSettings, error: (any Error)?) {
        told.append("finish")
        self.error = error as? AVError
    }
}

extension SystemModules {
    /// A device is one for the whole program, so each test has cameras of its own.
    @MainActor @Suite struct CameraTests {
        private final class Cameras {
            var access = "granted", angle = 0, codes: [String] = [], cameras: [[String: Any]] = []
            var known: Any { ["camera": access, "microphone": "prompt", "angle": angle, "codes": codes, "cameras": cameras, "microphones": [["id": "m", "name": "Mic"]]] as [String: Any] }
        }
        private static var last = 0
        /// The call by which the program hears of changes, for as long as it runs.
        private static var changes: Int32?
        private func start(_ access: String = "granted", _ facings: [String] = ["environment", "user"]) -> (FakePage, Cameras) {
            Self.last += 1
            let cameras = Cameras(), page = FakePage()
            cameras.access = access
            cameras.cameras = facings.map { ["id": "\($0) \(Self.last)", "name": $0 == "user" ? "Front Camera" : "Back Camera", "facing": $0, "isBuiltIn": true] }
            page.known["camera.known"] = { cameras.known }
            _ = AVCaptureDevice.default(for: .video)
            if let first = page.asked("camera.changes").first { Self.changes = first.number }
            return (page, cameras)
        }
        private let abilities: [String: Any] = ["hasTorch": true, "zoom": [2, 20], "focusModes": ["continuous", "single-shot"], "exposureModes": [], "hasPoints": true, "flashModes": ["auto", "off", "flash"]]

        @Test func theStatusIsWhatTheBrowserSays() async {
            for (said, status) in [("prompt", AVAuthorizationStatus.notDetermined), ("granted", .authorized), ("denied", .denied), ("unable", .restricted)] {
                _ = start(said)
                #expect(AVCaptureDevice.authorizationStatus(for: .video) == status)
            }
            #expect(AVCaptureDevice.authorizationStatus(for: .audio) == .notDetermined)
            HostServices.provider = nil
            #expect(AVCaptureDevice.authorizationStatus(for: .video) == .restricted && AVCaptureDevice.default(for: .video) == nil)
            #expect(await AVCaptureDevice.requestAccess(for: .video) == false)
        }
        @Test func theUserIsAskedOnceAndOnlyIfTheyWereNot() async {
            let (page, _) = start("prompt")
            async let one = AVCaptureDevice.requestAccess(for: .video), other = AVCaptureDevice.requestAccess(for: .video)
            await soon { !page.asked("camera.ask").isEmpty }
            try? await Task.sleep(for: .milliseconds(20))
            #expect(page.asked("camera.ask").map { $0.values["microphone"] as? Bool } == [false])
            page.end("camera.ask", true)
            let answers = await [one, other]
            #expect(answers == [true, true])
            let (denied, _) = start("denied")
            #expect(await AVCaptureDevice.requestAccess(for: .video) == false && denied.asked("camera.ask").isEmpty)
        }
        @Test func devicesAreFoundByWhatTheyAre() throws {
            let (_, cameras) = start()
            cameras.cameras.append(["id": "wide \(Self.last)", "name": "Back Ultra Wide Camera", "facing": "environment", "isBuiltIn": true])
            let back = try #require(AVCaptureDevice.default(for: .video))
            #expect(back.position == .back && back.localizedName == "Back Camera" && back === AVCaptureDevice.default(.builtInWideAngleCamera, for: .video, position: .back))
            #expect(AVCaptureDevice.default(.builtInWideAngleCamera, for: .video, position: .front)?.localizedName == "Front Camera")
            #expect(AVCaptureDevice.default(.builtInTelephotoCamera, for: .video, position: .back) == nil)
            let found = AVCaptureDevice.DiscoverySession(deviceTypes: [.builtInUltraWideCamera, .builtInWideAngleCamera], mediaType: .video, position: .back).devices
            #expect(found.map(\.localizedName) == ["Back Ultra Wide Camera", "Back Camera"])
            #expect(AVCaptureDevice(uniqueID: back.uniqueID) === back && AVCaptureDevice(uniqueID: "none") == nil)
            #expect(AVCaptureDevice.default(for: .audio)?.hasMediaType(.audio) == true)
        }
        @Test func aCameraComesAndGoes() throws {
            let (_, cameras) = start()
            let there = try #require(AVCaptureDevice.default(for: .video))
            var told: [String] = []
            let listeners = [AVCaptureDevice.wasConnectedNotification, AVCaptureDevice.wasDisconnectedNotification].map { name in
                NotificationCenter.default.addObserver(forName: name, object: nil, queue: nil) { note in
                    let device = note.object as! AVCaptureDevice
                    told.append("\(name == AVCaptureDevice.wasConnectedNotification ? "+" : "-")\(device.localizedName)")
                }
            }
            defer { listeners.forEach(NotificationCenter.default.removeObserver) }
            func changed() { HostServices.answer(Self.changes!, .came(HostAnswer(values: try! JSONSerialization.data(withJSONObject: cameras.known)))) }
            cameras.cameras.append(["id": "usb \(Self.last)", "name": "USB Camera", "facing": "user", "isBuiltIn": false])
            changed()
            told.removeAll { !$0.hasSuffix("USB Camera") }
            #expect(told == ["+USB Camera"] && AVCaptureDevice.default(.external, for: .video, position: .unspecified)?.localizedName == "USB Camera")
            let gone = cameras.cameras.removeFirst()
            changed()
            #expect(!there.isConnected && told.contains("-\(gone["name"]!)"))
            #expect(throws: AVError(.deviceNotConnected)) { try AVCaptureDeviceInput(device: there) }
        }
        @Test func aRefusedCameraIsNoInput() throws {
            let (_, _) = start("denied")
            #expect(throws: AVError(.applicationIsNotAuthorizedToUseDevice)) { try AVCaptureDeviceInput(device: AVCaptureDevice.default(for: .video)!) }
            do { _ = try AVCaptureDeviceInput(device: AVCaptureDevice.default(for: .video)!) } catch AVError.applicationIsNotAuthorizedToUseDevice { return }
            Issue.record("It is caught by its name")
        }

        private func session(_ position: AVCaptureDevice.Position) throws -> AVCaptureSession {
            let session = AVCaptureSession(), input = try AVCaptureDeviceInput(device: AVCaptureDevice.default(.builtInWideAngleCamera, for: .video, position: position)!)
            session.beginConfiguration()
            #expect(session.canAddInput(input))
            session.addInput(input)
            #expect(!session.canAddInput(input))
            session.sessionPreset = .hd1280x720
            session.commitConfiguration()
            return session
        }
        private func opened(_ page: FakePage) { page.tell("camera.open", ["width": 640, "height": 480, "camera": page.asked("camera.open").last!.values["id"]!]) }

        @Test func aPreviewShowsWhatTheCameraSees() throws {
            let (page, _) = start(), renderer = PictureRenderer()
            UIDisplay._renderer = renderer
            defer { UIDisplay._renderer = nil }
            for (position, gravity, frame, isMirrored) in [(AVCaptureDevice.Position.back, AVLayerVideoGravity.resizeAspect, CGRect(x: 0, y: 125, width: 200, height: 150), false),
                                                           (.front, .resizeAspectFill, CGRect(x: -166.67, y: 0, width: 533.33, height: 400), true)] {
                let session = try session(position)
                var view: Preview.Screen?
                let screen = Screen { Preview(session: session, gravity: gravity) { view = $0 } }
                #expect(!session.isRunning && page.asked("camera.open").count == (position == .back ? 0 : 1))
                session.startRunning()
                let open = page.asked("camera.open").last!
                #expect(session.isRunning && open.values["width"] as? Int == 1280 && open.values["height"] as? Int == 720 && (open.values["id"] as! String).hasPrefix(position == .front ? "user" : "environment"))
                opened(page)
                let picture = CGImage(_heldByHost: 3, width: 640, height: 480)
                page.tell("camera.open", picture: picture)
                let shown = screen.all.first { $0.name == "ExternalTextureView" }!
                #expect(abs(shown.frame.minX - frame.minX) < 0.01 && abs(shown.frame.width - frame.width) < 0.01 && abs(shown.frame.height - frame.height) < 0.01 && shown.frame.minY == frame.minY)
                #expect((shown.attributes["scaleX"] as? Double == -1) == isMirrored)
                UIDisplay._frame(at: 1)
                #expect(renderer.shown.values.contains { $0 === picture })
                // Another picture has nothing laid out again.
                let batches = screen.backend.batches
                page.tell("camera.open", picture: CGImage(_heldByHost: 4, width: 640, height: 480))
                screen.session.update()
                #expect(screen.backend.batches == batches)
                // Here and back again.
                let point = CGPoint(x: 60, y: 200), preview = view!.preview, back = preview.layerPointConverted(fromCaptureDevicePoint: preview.captureDevicePointConverted(fromLayerPoint: point))
                #expect(abs(back.x - point.x) < 0.01 && abs(back.y - point.y) < 0.01 && preview.connection?.isVideoMirrored == isMirrored)
                session.stopRunning()
                #expect(!session.isRunning && page.cancelled.contains(open.number) && !screen.all.contains { $0.name == "ExternalTextureView" })
            }
        }
        @Test func theSensorLiesOnItsSideInTheHand() throws {
            let (_, cameras) = start()
            cameras.angle = 90
            let layer = AVCaptureVideoPreviewLayer(session: try session(.back))
            layer.frame = CGRect(x: 0, y: 0, width: 300, height: 400)
            // The top right of what is seen is where the sensor begins.
            #expect(layer.layerPointConverted(fromCaptureDevicePoint: .zero) == CGPoint(x: 300, y: 0))
            #expect(layer.captureDevicePointConverted(fromLayerPoint: CGPoint(x: 150, y: 100)) == CGPoint(x: 0.25, y: 0.5))
            #expect(layer.connection?.isVideoRotationAngleSupported(90) == true && layer.connection?.isVideoRotationAngleSupported(0) == false)
        }
        @Test func aSessionTellsWhatHappens() throws {
            let (page, _) = start(), session = try session(.back)
            var told: [String] = []
            let names = [AVCaptureSession.didStartRunningNotification, AVCaptureSession.didStopRunningNotification, AVCaptureSession.wasInterruptedNotification, AVCaptureSession.interruptionEndedNotification, AVCaptureSession.runtimeErrorNotification]
            let listeners = names.map { NotificationCenter.default.addObserver(forName: $0, object: session, queue: nil) { note in told.append(note.name.rawValue + ((note.userInfo?[AVCaptureSessionErrorKey] as? AVError).map { "\($0.code)" } ?? (note.userInfo?[AVCaptureSessionInterruptionReasonKey] as? Int).flatMap(AVCaptureSession.InterruptionReason.init).map { "\($0)" } ?? "")) } }
            defer { listeners.forEach(NotificationCenter.default.removeObserver) }
            session.startRunning()
            #expect(told.isEmpty)
            opened(page)
            page.tell("camera.open", ["isInterrupted": true, "why": "taken"])
            #expect(session.isInterrupted)
            page.tell("camera.open", ["isInterrupted": false])
            page.tell("camera.open", ["isInterrupted": true, "why": "hidden"])
            page.tell("camera.open", ["isInterrupted": false])
            page.fail("camera.open", "NotReadableError")
            #expect(!session.isRunning)
            #expect(told == ["AVCaptureSessionDidStartRunningNotification", "AVCaptureSessionWasInterruptedNotificationvideoDeviceInUseByAnotherClient", "AVCaptureSessionInterruptionEndedNotification", "AVCaptureSessionWasInterruptedNotificationvideoDeviceNotAvailableInBackground", "AVCaptureSessionInterruptionEndedNotification", "AVCaptureSessionRuntimeErrorNotificationdeviceInUseByAnotherApplication"])
        }
        @Test func aSessionThatNobodyHoldsClosesItsCamera() throws {
            let (page, _) = start()
            var session: AVCaptureSession? = try session(.back)
            session?.startRunning()
            session = nil
            #expect(page.cancelled.contains(page.asked("camera.open")[0].number))
        }
        @Test func theUserAnswersBeforeTheCameraIsOpened() throws {
            let (page, cameras) = start("prompt")
            let session = try session(.back)
            session.startRunning()
            #expect(page.asked("camera.ask").count == 1 && page.asked("camera.open").isEmpty)
            cameras.access = "granted"
            page.end("camera.ask", true)
            #expect(page.asked("camera.open").count == 1)
        }

        @Test func aPhotoIsTakenWhenTheCameraIsThere() async throws {
            let (page, cameras) = start(), session = try session(.back), output = AVCapturePhotoOutput(), photographer = Photographer()
            #expect(session.canAddOutput(output) && output.availablePhotoCodecTypes.isEmpty)
            session.addOutput(output)
            #expect(output.availablePhotoCodecTypes == [.jpeg] && output.supportedFlashModes == [.off] && output.captureReadiness == .sessionNotRunning)
            output.capturePhoto(with: AVCapturePhotoSettings(), delegate: photographer)
            await soon { photographer.error != nil }
            #expect(photographer.told == ["finish"] && photographer.error?.code == .sessionNotRunning)
            photographer.told = []
            session.startRunning()
            let settings = AVCapturePhotoSettings(format: [AVVideoCodecKey: AVVideoCodecType.jpeg])
            settings.flashMode = .auto
            output.capturePhoto(with: settings, delegate: photographer)
            #expect(page.asked("camera.photo").isEmpty)
            for at in cameras.cameras.indices { cameras.cameras[at]["abilities"] = abilities }
            opened(page)
            let photo = page.asked("camera.photo")[0].values
            #expect(photo["camera"] as? Int32 == page.asked("camera.open")[0].number && photo["flash"] as? String == "auto" && photo["isQuick"] as? Bool == false)
            page.tell("camera.photo", ["width": 4000, "height": 3000, "flash": false])
            page.end("camera.photo", content: onePixel)
            await soon { photographer.told.last == "finish" }
            #expect(photographer.told == ["begin 4000x3000", "will", "did", "photo", "finish"] && photographer.file == onePixel && photographer.error == nil)
            let other = AVCapturePhotoSettings(format: [AVVideoCodecKey: AVVideoCodecType.hevc])
            output.capturePhoto(with: other, delegate: photographer)
            await soon { photographer.error != nil }
            #expect(photographer.error?.code == .unsupportedOutputSettings)
        }
        @Test func aCameraIsChangedAsFarAsItCanBe() throws {
            let (page, cameras) = start(), session = try session(.back), device = try #require(AVCaptureDevice.default(for: .video))
            #expect(!device.hasTorch && device.activeFormat.videoMaxZoomFactor == 1 && !device.isFocusModeSupported(.autoFocus))
            #expect(throws: AVError(.torchLevelUnavailable)) { try device.setTorchModeOn(level: 1) }
            for at in cameras.cameras.indices { cameras.cameras[at]["abilities"] = abilities }
            session.startRunning()
            opened(page)
            #expect(device.hasTorch && device.isTorchAvailable && device.hasFlash && device.activeFormat.videoMaxZoomFactor == 10 && device.isFocusModeSupported(.autoFocus) && !device.isExposureModeSupported(.locked))
            try device.lockForConfiguration()
            device.torchMode = .on
            device.videoZoomFactor = 3
            device.videoZoomFactor = 99
            device.focusPointOfInterest = CGPoint(x: 0.2, y: 0.4)
            device.exposureMode = .locked
            device.unlockForConfiguration()
            let set = page.asked("camera.set").map(\.values)
            #expect(set.count == 4 && set[0]["torch"] as? Bool == true && set[1]["zoom"] as? Double == 6 && set[2]["zoom"] as? Double == 20)
            #expect(device.torchLevel == 1 && device.videoZoomFactor == 10 && device.exposureMode == .continuousAutoExposure)
            session.stopRunning()
            #expect(!device.isTorchAvailable)
        }
        @Test func codesAreFoundWhereTheBrowserReadsThem() async throws {
            final class Reader: NSObject, AVCaptureMetadataOutputObjectsDelegate {
                var found: [[AVMetadataObject]] = []
                func metadataOutput(_ output: AVCaptureMetadataOutput, didOutput metadataObjects: [AVMetadataObject], from connection: AVCaptureConnection) { found.append(metadataObjects) }
            }
            let (page, cameras) = start(), session = try session(.back), output = AVCaptureMetadataOutput(), reader = Reader()
            session.addOutput(output)
            output.setMetadataObjectsDelegate(reader, queue: .main)
            #expect(output.availableMetadataObjectTypes.isEmpty)
            output.metadataObjectTypes = [.qr]
            #expect(output.metadataObjectTypes.isEmpty)
            cameras.codes = ["qr_code", "upc_a"]
            #expect(output.availableMetadataObjectTypes == [.qr, .ean13])
            output.metadataObjectTypes = [.qr, .ean13]
            session.startRunning()
            #expect(page.asked("camera.codesSeen").isEmpty)
            opened(page)
            #expect(page.asked("camera.codesSeen")[0].values["formats"] as? [String] == ["ean_13", "qr_code", "upc_a"])
            let corners = [[0.25, 0.25], [0.5, 0.25], [0.5, 0.5], [0.25, 0.5]]
            page.tell("camera.codesSeen", ["codes": [["text": "hello", "format": "qr_code", "corners": corners], ["text": "123", "format": "upc_a", "corners": corners]]])
            await soon { reader.found.count == 1 }
            let codes = try #require(reader.found.first).compactMap { $0 as? AVMetadataMachineReadableCodeObject }
            #expect(codes.map(\.stringValue) == ["hello", "0123"] && codes.map(\.type) == [.qr, .ean13] && codes[0].bounds == CGRect(x: 0.25, y: 0.25, width: 0.25, height: 0.25))
            let layer = AVCaptureVideoPreviewLayer(session: session)
            layer.frame = CGRect(x: 0, y: 0, width: 400, height: 400)
            #expect(layer.transformedMetadataObject(for: codes[0])?.bounds == CGRect(x: 100, y: 100, width: 100, height: 100))
            // Nothing is left of it.
            page.tell("camera.codesSeen", ["codes": []])
            await soon { reader.found.count == 2 }
            #expect(reader.found.last?.isEmpty == true)
            let looking = page.asked("camera.codesSeen")[0].number
            session.stopRunning()
            #expect(page.cancelled.contains(looking))
        }

        // MARK: UIKit's picker

        private final class PickerListener: NSObject, UINavigationControllerDelegate, UIImagePickerControllerDelegate {
            var info: [UIImagePickerController.InfoKey: Any]?, cancelled = 0
            func imagePickerController(_ picker: UIImagePickerController, didFinishPickingMediaWithInfo info: [UIImagePickerController.InfoKey: Any]) {
                self.info = info
                picker.dismiss(animated: true)
            }
            func imagePickerControllerDidCancel(_ picker: UIImagePickerController) {
                cancelled += 1
                picker.dismiss(animated: true)
            }
        }
        private struct Picker: UIViewControllerRepresentable {
            let listener: PickerListener, source: UIImagePickerController.SourceType, edits: Bool
            var made: (UIImagePickerController) -> Void = { _ in }
            func makeUIViewController(context: Context) -> UIImagePickerController {
                let picker = UIImagePickerController()
                (picker.sourceType, picker.delegate, picker.allowsEditing) = (source, listener, edits)
                made(picker)
                return picker
            }
            func updateUIViewController(_ controller: UIImagePickerController, context: Context) {}
        }
        @Observable @MainActor final class Shown { var picker = false }

        @Test func thereIsACameraIfItMayBeUsed() {
            _ = start("prompt")
            UIImagePickerController._system = nil
            #expect(!UIImagePickerController.isSourceTypeAvailable(.photoLibrary))
            SystemScreens.install()
            #expect(UIImagePickerController.isSourceTypeAvailable(.photoLibrary) && UIImagePickerController.isSourceTypeAvailable(.camera))
            #expect(UIImagePickerController.availableMediaTypes(for: .camera) == ["public.image"])
            _ = start("denied")
            #expect(!UIImagePickerController.isSourceTypeAvailable(.camera))
            _ = start("granted", ["user"])
            #expect(!UIImagePickerController.isCameraDeviceAvailable(.rear) && UIImagePickerController.isCameraDeviceAvailable(.front))
        }
        @Test func aPickerOffersWhatThereIsOfWhatIsWanted() async {
            _ = start()
            SystemScreens.install()
            let picker = UIImagePickerController()
            picker.mediaTypes = ["public.movie", "public.image"]
            #expect(picker._kinds == ["public.image", "public.movie"])
            picker.sourceType = .camera
            #expect(picker._kinds == ["public.image"])
            picker.sourceType = .photoLibrary
            picker.mediaTypes = ["public.audiovisual-content"]
            #expect(picker._kinds == ["public.movie"])
            await #expect(processExitsWith: .failure) { await MainActor.run { UIImagePickerController().mediaTypes = [] } }
            await #expect(processExitsWith: .failure) {
                await MainActor.run {
                    let picker = UIImagePickerController()
                    picker.mediaTypes = ["public.movie"]
                    picker.sourceType = .camera
                    picker.loadViewIfNeeded()
                }
            }
        }
        /// Each would keep its photo, and the camera's its session.
        @Test func aPickerIsGoneOnceItWasClosed() async {
            for source in [UIImagePickerController.SourceType.camera, .photoLibrary] {
                let (page, _) = start(), shown = Shown(), listener = PickerListener()
                SystemScreens.install()
                weak var picker: UIImagePickerController?
                let screen = Screen(CGSize(width: 400, height: 800)) { Text(verbatim: "page").sheet(isPresented: Bindable(shown).picker) { Picker(listener: listener, source: source, edits: false) { picker = $0 } } }
                shown.picker = true
                _ = screen.all
                #expect(picker != nil)
                if source == .camera { opened(page) }
                shown.picker = false
                await soon { _ = screen.all; return picker == nil }
                #expect(picker == nil, "\(source)")
                if source == .camera {
                    #expect(page.cancelled.contains(page.asked("camera.open").last!.number))
                } else {
                    // Nothing closes a browser's own chooser. What the user chooses there after all is not kept.
                    page.end("photos.choose", [["number": 1, "name": "a.png", "type": "image/png", "size": 1, "modified": 1, "converts": false]])
                    await soon { !page.asked("photos.release").isEmpty }
                    #expect(page.asked("photos.release").map { $0.values["number"] as? Int } == [1])
                }
            }
        }
        @Test func aPhotoIsTakenSeenAndUsed() async {
            let (page, _) = start(), listener = PickerListener(), shown = Shown()
            SystemScreens.install()
            let screen = Screen(CGSize(width: 400, height: 800)) { Text(verbatim: "page").fullScreenCover(isPresented: Bindable(shown).picker) { Picker(listener: listener, source: .camera, edits: false) } }
            shown.picker = true
            _ = screen.all
            #expect((page.asked("camera.open").last?.values["id"] as? String)?.hasPrefix("environment") == true)
            opened(page)
            screen.send("onTap", toNamed: "切换相机")
            _ = screen.all
            #expect((page.asked("camera.open").last?.values["id"] as? String)?.hasPrefix("user") == true)
            opened(page)
            screen.send("onTap", toNamed: "拍照")
            page.tell("camera.photo", ["width": 1, "height": 1, "flash": false])
            page.end("camera.photo", content: onePixel)
            await soon { screen.texts.contains("使用照片") }
            screen.send("onTap", to: "使用照片")
            #expect((listener.info?[.originalImage] as? UIImage)?.size == CGSize(width: 1, height: 1) && listener.info?[.mediaType] as? String == "public.image")
            _ = screen.all
            #expect(!shown.picker && page.cancelled.contains(page.asked("camera.open").last!.number))
        }
        @Test func aSquareIsCutOutOfAChosenPhoto() async throws {
            let (page, _) = start(), listener = PickerListener(), shown = Shown()
            // The beginning of a file, as far as the size goes: 160 by 90.
            let wide = Data([0xFF, 0xD8, 0xFF, 0xC2, 0, 11, 8, 0, 90, 0, 160, 1, 1, 0x11, 0])
            SystemScreens.install()
            let screen = Screen(CGSize(width: 400, height: 800)) { Text(verbatim: "page").sheet(isPresented: Bindable(shown).picker) { Picker(listener: listener, source: .photoLibrary, edits: true) } }
            shown.picker = true
            _ = screen.all
            #expect(page.asked("photos.choose")[0].values["images"] as? Bool == true && page.asked("photos.choose")[0].values["videos"] as? Bool == false)
            page.end("photos.choose", [["number": 1, "name": "a.png", "type": "image/png", "size": 1, "modified": 1, "converts": false]])
            await soon { !page.asked("photos.load").isEmpty }
            let folder = FileManager.default.temporaryDirectory.appendingPathComponent(UUID().uuidString)
            try FileManager.default.createDirectory(at: folder, withIntermediateDirectories: true)
            try wide.write(to: folder.appendingPathComponent("a.png"))
            page.end("photos.load", ["path": folder.appendingPathComponent("a.png").path])
            await soon { screen.texts.contains("移动和缩放") }
            // A photo that is larger than the room does not push the buttons out of it.
            #expect(screen.text("选取").maxX <= 400 && screen.text("取消").minX >= 0)
            screen.send("onTap", to: "选取")
            #expect(listener.info?[.cropRect] as? CGRect == CGRect(x: 35, y: 0, width: 90, height: 90))
            let kept = try #require(listener.info?[.imageURL] as? URL)
            #expect(try Data(contentsOf: kept) == wide)
            _ = screen.all
            #expect(!shown.picker)
        }
    }
}
