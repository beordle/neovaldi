import Foundation
import FoundationAdditions
import HostServices

public enum LAPolicy: Int, Sendable {
    /// By a finger or a face.
    case deviceOwnerAuthenticationWithBiometrics = 1
    /// By those, or by the code of the device.
    case deviceOwnerAuthentication
}
public enum LABiometryType: Int, Sendable { case none = 0, touchID, faceID, opticID }

/// Has the device find out whether its owner is there. On a page it does so by a passkey of the app's, which the user is asked to make the first time. The device
/// decides by itself how it asks, and says neither how nor what it could have asked for: the two policies are the same here, and `biometryType` is not known.
open class LAContext: NSObject, @unchecked Sendable {
    public override init() { super.init() }
    /// What the app would say; a browser asks in its own words.
    open var localizedFallbackTitle: String?, localizedCancelTitle: String?, localizedReason = ""
    open var biometryType: LABiometryType { .none }
    /// Whether only what needs no question may be found out.
    open var interactionNotAllowed = false
    private var isOver = false
    private var asking: Task<Void, Never>?

    private struct Known: Decodable { let canAsk: Bool }
    private func obstacle() -> LAError? {
        if isOver { return LAError(.invalidContext) }
        guard nowOnMain({ (try? HostServices.now("identity.known")?.read(Known.self))?.canAsk }) == true else { return LAError(.biometryNotAvailable) }
        return interactionNotAllowed ? LAError(.notInteractive) : nil
    }
    open func canEvaluatePolicy(_ policy: LAPolicy, error: NSErrorPointer) -> Bool {
        let obstacle = obstacle()
        if let obstacle { error?.pointee = obstacle as NSError }
        return obstacle == nil
    }
    /// The browser lets a page ask when the user has just touched something.
    open func evaluatePolicy(_ policy: LAPolicy, localizedReason: String, reply: @escaping @Sendable (Bool, (any Error)?) -> Void) {
        asking = Task { @MainActor in
            do {
                reply(try await evaluatePolicy(policy, localizedReason: localizedReason), nil)
            } catch { reply(false, error) }
        }
    }
    @discardableResult open func evaluatePolicy(_ policy: LAPolicy, localizedReason: String) async throws -> Bool {
        precondition(!localizedReason.isEmpty, "The reason must not be empty")
        if let obstacle = obstacle() { throw obstacle }
        let name = Bundle.main.object(forInfoDictionaryKey: "CFBundleDisplayName") as? String ?? Bundle.main.object(forInfoDictionaryKey: "CFBundleName") as? String ?? ProcessInfo.processInfo.processName
        do {
            _ = try await HostServices.ask("identity.ask", ["name": name, "reason": localizedReason])
            return true
        } catch let failure as HostFailure { throw LAError(failure) } catch { throw LAError(.appCancel) }
    }
    /// It asks no more, and what it asks is over.
    open func invalidate() {
        isOver = true
        asking?.cancel()
    }
}

public let LAErrorDomain = "com.apple.LocalAuthentication"
public struct LAError: Error, Hashable, Sendable, LocalizedError, CustomNSError {
    public enum Code: Int, Sendable {
        case authenticationFailed = -1, userCancel = -2, userFallback = -3, systemCancel = -4, passcodeNotSet = -5, biometryNotAvailable = -6, biometryNotEnrolled = -7, biometryLockout = -8
        case appCancel = -9, invalidContext = -10, notInteractive = -1004
        /// For `catch LAError.userCancel`.
        public static func ~= (code: Self, error: any Error) -> Bool { (error as? LAError)?.code == code }
    }
    public let code: Code
    private let reason: String
    public init(_ code: Code) { self.init(code, "The operation couldn’t be completed.") }
    init(_ code: Code, _ reason: String) { (self.code, self.reason) = (code, reason) }
    init(_ failure: HostFailure) {
        let code: Code = switch failure.name {
        // The user said no, or took too long: a browser does not tell the two apart.
        case "NotAllowedError": .userCancel
        case "AbortError": .appCancel
        case "NotSupportedError", "SecurityError": .biometryNotAvailable
        default: .authenticationFailed
        }
        self.init(code, failure.message)
    }
    public static var authenticationFailed: Code { .authenticationFailed }
    public static var userCancel: Code { .userCancel }
    public static var userFallback: Code { .userFallback }
    public static var systemCancel: Code { .systemCancel }
    public static var passcodeNotSet: Code { .passcodeNotSet }
    public static var biometryNotAvailable: Code { .biometryNotAvailable }
    public static var biometryNotEnrolled: Code { .biometryNotEnrolled }
    public static var biometryLockout: Code { .biometryLockout }
    public static var appCancel: Code { .appCancel }
    public static var invalidContext: Code { .invalidContext }
    public static var notInteractive: Code { .notInteractive }
    public static var errorDomain: String { LAErrorDomain }
    public var errorCode: Int { code.rawValue }
    public var errorUserInfo: [String: Any] { [NSLocalizedDescriptionKey: reason] }
    public var errorDescription: String? { reason }
}
