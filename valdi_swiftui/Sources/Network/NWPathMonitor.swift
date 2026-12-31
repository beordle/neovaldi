import Dispatch
@_exported import Foundation
import HostServices

/// What the way to the network is. A page has no sockets, so there are no connections here: `URLSession` is what goes to the network.
public struct NWPath: Equatable, Sendable {
    public enum Status: Equatable, Sendable { case satisfied, unsatisfied, requiresConnection }
    public enum UnsatisfiedReason: Equatable, Sendable { case notAvailable, cellularDenied, wifiDenied, localNetworkDenied, vpnInactive }
    public let status: Status
    /// The one that is in use. A browser that does not say what it is has one of the type `other`.
    public let availableInterfaces: [NWInterface]
    /// A cellular one, where the browser says so.
    public let isExpensive: Bool
    /// The user asked for less data.
    public let isConstrained: Bool
    public var unsatisfiedReason: UnsatisfiedReason { .notAvailable }
    public func usesInterfaceType(_ type: NWInterface.InterfaceType) -> Bool { availableInterfaces.contains { $0.type == type } }
}
public struct NWInterface: Equatable, Hashable, Sendable {
    public enum InterfaceType: CaseIterable, Hashable, Sendable { case other, wifi, cellular, wiredEthernet, loopback }
    public let type: InterfaceType
}
extension NWPath: CustomDebugStringConvertible {
    public var debugDescription: String { status == .satisfied ? "satisfied, interface: \(availableInterfaces.map { "\($0.type)" }.joined())" : "unsatisfied (No network route)" }
}

/// Tells whether there is a network and what it is like, as the browser sees it: the start, and each change. A browser that takes a network without a way
/// out for one that works says that there is one.
public final class NWPathMonitor: AsyncSequence, @unchecked Sendable {
    private let fits: @Sendable (NWInterface.InterfaceType) -> Bool
    private let lock = NSLock()
    private var handler: (@Sendable (NWPath) -> Void)?, started: DispatchQueue?, isOver = false
    private var call: HostCall?
    private var last: NWPath?

    public init() { fits = { _ in true } }
    /// Where the browser does not say what the network is, there is none of a type that is asked for.
    public init(requiredInterfaceType: NWInterface.InterfaceType) { fits = { $0 == requiredInterfaceType } }
    public init(prohibitedInterfaceTypes: [NWInterface.InterfaceType]) { fits = { !prohibitedInterfaceTypes.contains($0) } }

    @preconcurrency public var pathUpdateHandler: (@Sendable (NWPath) -> Void)? {
        get { lock.withLock { handler } }
        set { lock.withLock { handler = newValue } }
    }
    public var queue: DispatchQueue? { lock.withLock { started } }
    public var currentPath: NWPath { onMainNow { path } }

    private struct Known: Decodable { let isOnline: Bool, type: String?, savesData: Bool }
    @MainActor private var path: NWPath {
        let known = try? HostServices.now("connection.known")?.read(Known.self)
        let type: NWInterface.InterfaceType = switch known?.type { case "wifi": .wifi; case "cellular": .cellular; case "ethernet": .wiredEthernet; default: .other }
        guard known?.isOnline == true, fits(type) else { return NWPath(status: .unsatisfied, availableInterfaces: [], isExpensive: false, isConstrained: false) }
        return NWPath(status: .satisfied, availableInterfaces: [NWInterface(type: type)], isExpensive: type == .cellular, isConstrained: known!.savesData)
    }

    /// One that was cancelled does not start again.
    public func start(queue: DispatchQueue) {
        let isFirst = lock.withLock {
            guard started == nil, !isOver else { return false }
            started = queue
            return true
        }
        guard isFirst else { return }
        onMain { [self] in
            tell()
            call = HostServices.call("connection.changes") { [weak self] _ in self?.tell() }
        }
    }
    public func cancel() {
        lock.withLock { isOver = true }
        onMain { [self] in call = nil }
    }
    @MainActor private func tell() {
        let path = path
        guard path != last else { return }
        last = path
        queue?.async { [weak self] in
            guard let self, let handler = lock.withLock({ self.isOver ? nil : self.handler }) else { return }
            handler(path)
        }
    }

    public typealias Element = NWPath
    public struct Iterator: AsyncIteratorProtocol {
        fileprivate var paths: AsyncStream<NWPath>.Iterator
        public mutating func next() async -> NWPath? { await paths.next() }
    }
    /// Starts it, and cancels it when nobody waits any more.
    public func makeAsyncIterator() -> Iterator {
        Iterator(paths: AsyncStream { paths in
            pathUpdateHandler = { paths.yield($0) }
            paths.onTermination = { [self] _ in cancel() }
            start(queue: .main)
        }.makeAsyncIterator())
    }
}
