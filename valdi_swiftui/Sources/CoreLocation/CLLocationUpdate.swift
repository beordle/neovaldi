import Foundation
import HostServices

/// Where the device is, or why that is not known.
public struct CLLocationUpdate: Sendable {
    public internal(set) var location: CLLocation?
    public internal(set) var authorizationDenied = false
    /// The user turned it off for all apps. A browser does not tell that from the above.
    public var authorizationDeniedGlobally: Bool { false }
    public internal(set) var authorizationRestricted = false
    public internal(set) var authorizationRequestInProgress = false
    public internal(set) var locationUnavailable = false
    public var accuracyLimited: Bool { false }
    /// A page may know where it is for as long as it is there, and needs no session for it.
    public var insufficientlyInUse: Bool { false }
    public var serviceSessionRequired: Bool { false }
    /// What a page is told goes on when it does not move.
    public var stationary: Bool { false }
    @available(*, deprecated, renamed: "stationary") public var isStationary: Bool { stationary }

    public enum LiveConfiguration: Int, Sendable { case `default`, automotiveNavigation, otherNavigation, fitness, airborne }
    /// Goes on for as long as someone waits for the next. The user is asked if they have not said yet whether the page may know.
    public static func liveUpdates(_ configuration: LiveConfiguration = .default) -> Updates { Updates() }

    public struct Updates: AsyncSequence, Sendable {
        public typealias Element = CLLocationUpdate
        public struct Iterator: AsyncIteratorProtocol {
            fileprivate var updates: AsyncStream<CLLocationUpdate>.Iterator
            public mutating func next() async throws -> CLLocationUpdate? {
                let next = await updates.next()
                try Task.checkCancellation()
                return next
            }
        }
        public func makeAsyncIterator() -> Iterator {
            // Whoever takes them late wants to know where the device is, and not where it was.
            Iterator(updates: AsyncStream(bufferingPolicy: .bufferingNewest(1)) { updates in
                onMain {
                    let live = Live { updates.yield($0) }
                    updates.onTermination = { _ in onMain { live.end() } }
                }
            }.makeAsyncIterator())
        }
    }
}

@MainActor private final class Live {
    private let tell: (CLLocationUpdate) -> Void
    private var updates: HostCall?
    init(_ tell: @escaping (CLLocationUpdate) -> Void) {
        self.tell = tell
        PageLocation.listen(self) { [weak self] in self?.follow() }
        PageLocation.ask()
        follow()
    }
    func end() {
        updates = nil
        PageLocation.forget(ObjectIdentifier(self))
    }
    private func follow() {
        switch PageLocation.status {
        case .authorizedWhenInUse, .authorizedAlways:
            guard updates == nil else { return }
            updates = PageLocation.watch(once: false, accuracy: kCLLocationAccuracyBest) { [weak self] result in
                switch result {
                case .success(let location): self?.tell(CLLocationUpdate(location: location))
                case .failure(let error): self?.tell(CLLocationUpdate(authorizationDenied: error.code == .denied, locationUnavailable: error.code != .denied))
                }
            }
            return
        case .denied: tell(CLLocationUpdate(authorizationDenied: true))
        case .restricted: tell(CLLocationUpdate(authorizationRestricted: true))
        case .notDetermined: if PageLocation.isAsking { tell(CLLocationUpdate(authorizationRequestInProgress: true)) }
        }
        updates = nil
    }
}

/// For as long as it is there, the app wants to know where the device is; the user is asked if they have not said yet.
public final class CLServiceSession: Sendable {
    /// `always` is more than a user can allow a page: they are asked for what they can.
    public enum AuthorizationRequirement: Int, Sendable { case none, whenInUse, always }
    public let diagnostics: Diagnostics
    public init(authorization: AuthorizationRequirement) {
        diagnostics = Diagnostics(authorization)
        if authorization != .none { onMain { PageLocation.ask() } }
    }
    public func invalidate() { diagnostics.end() }

    public struct Diagnostic: Sendable {
        public internal(set) var authorizationDenied = false, authorizationRestricted = false, authorizationRequestInProgress = false, alwaysAuthorizationDenied = false
        public var authorizationDeniedGlobally: Bool { false }
        public var fullAccuracyDenied: Bool { false }
        public var insufficientlyInUse: Bool { false }
        public var serviceSessionRequired: Bool { false }
    }
    /// How it stands, and again each time that this is another.
    public final class Diagnostics: AsyncSequence, Sendable {
        public typealias Element = Diagnostic
        private let requirement: AuthorizationRequirement
        private let waiting = Waiting()
        @MainActor private final class Waiting {
            var continuations: [AsyncStream<Diagnostic>.Continuation] = [], isOver = false
            nonisolated init() {}
        }
        fileprivate init(_ requirement: AuthorizationRequirement) { self.requirement = requirement }
        public struct Iterator: AsyncIteratorProtocol {
            fileprivate var diagnostics: AsyncStream<Diagnostic>.Iterator
            public mutating func next() async throws -> Diagnostic? {
                let next = await diagnostics.next()
                try Task.checkCancellation()
                return next
            }
        }
        public func makeAsyncIterator() -> Iterator {
            Iterator(diagnostics: AsyncStream(bufferingPolicy: .bufferingNewest(1)) { [waiting, requirement] diagnostics in
                onMain {
                    guard !waiting.isOver else { return diagnostics.finish() }
                    waiting.continuations.append(diagnostics)
                    let listener = Listener()
                    let tell: @MainActor () -> Void = {
                        let status = PageLocation.status
                        diagnostics.yield(Diagnostic(authorizationDenied: status == .denied, authorizationRestricted: status == .restricted, authorizationRequestInProgress: PageLocation.isAsking,
                                                     alwaysAuthorizationDenied: requirement == .always && status != .notDetermined))
                    }
                    PageLocation.listen(listener) { tell() }
                    tell()
                    diagnostics.onTermination = { _ in onMain { PageLocation.forget(ObjectIdentifier(listener)) } }
                }
            }.makeAsyncIterator())
        }
        private final class Listener: Sendable {}
        fileprivate func end() {
            onMain { [waiting] in
                waiting.isOver = true
                waiting.continuations.forEach { $0.finish() }
                waiting.continuations = []
            }
        }
    }
}
