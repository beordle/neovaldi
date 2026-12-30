@_exported import Foundation
import HostServices

public enum PHAuthorizationStatus: Int, Sendable { case notDetermined, restricted, denied, authorized, limited }
public enum PHAccessLevel: Int, Sendable { case addOnly = 1, readWrite }

/// The user's photo library. A page cannot look into it or add to it, and nobody can allow it to: the user gives single photos with `PhotosPicker`.
open class PHPhotoLibrary: NSObject, @unchecked Sendable {
    private static let library = PHPhotoLibrary()
    open class func shared() -> PHPhotoLibrary { library }
    open class func authorizationStatus(for accessLevel: PHAccessLevel) -> PHAuthorizationStatus { .restricted }
    @available(*, deprecated) open class func authorizationStatus() -> PHAuthorizationStatus { .restricted }
    /// The user is not asked: they could not allow it.
    open class func requestAuthorization(for accessLevel: PHAccessLevel, handler: @escaping @Sendable (PHAuthorizationStatus) -> Void) { onMain { Task { handler(authorizationStatus(for: accessLevel)) } } }
    open class func requestAuthorization(for accessLevel: PHAccessLevel) async -> PHAuthorizationStatus { authorizationStatus(for: accessLevel) }
    @available(*, deprecated) open class func requestAuthorization(_ handler: @escaping (PHAuthorizationStatus) -> Void) {
        nonisolated(unsafe) let handler = handler
        requestAuthorization(for: .readWrite) { handler($0) }
    }
}
