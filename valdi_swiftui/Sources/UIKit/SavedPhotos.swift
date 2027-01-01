import FoundationAdditions
import Foundation
import HostServices
import UniformTypeIdentifiers

// A page cannot add to the user's photos by itself. It hands the photo or the video to the user: with the system's sheet, where a phone also offers to keep it
// among the photos, or as a download in browsers without one. An app hears whether they took it.

/// `completionSelector` is the target's `image(_:didFinishSavingWithError:contextInfo:)`.
public func UIImageWriteToSavedPhotosAlbum(_ image: UIImage, _ completionTarget: Any?, _ completionSelector: Selector?, _ contextInfo: UnsafeMutableRawPointer?) {
    handOver(image, completionTarget, completionSelector, contextInfo) { folder in
        guard let content = image.jpegData(compressionQuality: 0.95) else { return nil }
        let file = folder.appendingPathComponent("Photo.jpeg")
        return (try? content.write(to: file)).map { file }
    }
}
/// `completionSelector` is the target's `video(_:didFinishSavingWithError:contextInfo:)`.
public func UISaveVideoAtPathToSavedPhotosAlbum(_ videoPath: String, _ completionTarget: Any?, _ completionSelector: Selector?, _ contextInfo: UnsafeMutableRawPointer?) {
    handOver(videoPath, completionTarget, completionSelector, contextInfo) { _ in UIVideoAtPathIsCompatibleWithSavedPhotosAlbum(videoPath) ? URL(fileURLWithPath: videoPath) : nil }
}
/// Whether it is there, and a video.
public func UIVideoAtPathIsCompatibleWithSavedPhotosAlbum(_ videoPath: String) -> Bool {
    FileManager.default.fileExists(atPath: videoPath) && UTType(filenameExtension: URL(fileURLWithPath: videoPath).pathExtension)?.conforms(to: .movie) == true
}

private enum SavingError: Int {
    case invalidResource = 3302, userCancelled = 3072
    /// As the photo library has them.
    var error: NSError {
        NSError(domain: "PHPhotosErrorDomain", code: rawValue, userInfo: [NSLocalizedDescriptionKey: self == .userCancelled ? "The user did not take it" : "It is nothing that can be kept among the photos"])
    }
}
private func handOver(_ thing: Any, _ target: Any?, _ selector: Selector?, _ context: UnsafeMutableRawPointer?, _ write: (URL) -> URL?) {
    onMainNow {
        let folder = FileManager.default.temporaryDirectory.appendingPathComponent("saved-" + UUID().uuidString)
        try? FileManager.default.createDirectory(at: folder, withIntermediateDirectories: true)
        let tell: @MainActor (NSError?) -> Void = { error in
            try? FileManager.default.removeItem(at: folder)
            guard let target, let selector else {
                if let error { print("It was not saved: \(error.localizedDescription)") }
                return
            }
            _ = selector._call(target, [thing, error, context])
        }
        // Never before this returns.
        guard let file = write(folder) else {
            Task { tell(SavingError.invalidResource.error) }
            return
        }
        HostServices.call("files.handOver", ["path": file.path, "shares": true]) { result in
            let isGiven = (try? result.get().read(Bool.self)) ?? false
            Task { tell(isGiven ? nil : SavingError.userCancelled.error) }
        }
    }
}
