import CoreGraphics
import Foundation

/// The way from a module of the system to what the host can do: the camera, the user's pictures, a decoder.
///
/// The host has services, and a service has functions ("camera.open"). A call gives one a few values and, if there is much of it, some
/// bytes. It is answered at once, later, or many times until it ends, and it goes on for no longer than something here holds its `HostCall`.
/// Whoever declares Apple's API decides what the answers mean; nothing here knows any of the services.
@MainActor public enum HostServices {
    /// Set by what connects the app with its host, or by a test that stands in for one.
    public static var provider: (any HostServiceProvider)?
    private static var open: [Int32: (HostEvent) -> Void] = [:]
    private static var last: Int32 = 0

    /// `heard` is called for each answer, on the main thread; perhaps before this returns.
    public static func call(_ function: String, _ values: [String: Any] = [:], content: Data = Data(), heard: @escaping @MainActor (HostEvent) -> Void) -> HostCall {
        HostCall(number: begin(function, values, content, heard))
    }
    /// The one answer of a call that goes on until it is there, whoever asked.
    public static func call(_ function: String, _ values: [String: Any] = [:], content: Data = Data(), answered: @escaping @MainActor (Result<HostAnswer, HostFailure>) -> Void) {
        _ = begin(function, values, content) { event in
            switch event {
            case .came: break
            case .ended(let answer): answered(.success(answer))
            case .failed(let failure): answered(.failure(failure))
            }
        }
    }
    private static func begin(_ function: String, _ values: [String: Any], _ content: Data, _ heard: @escaping (HostEvent) -> Void) -> Int32 {
        last += 1
        let number = last
        open[number] = heard
        if let provider { provider.call(number, function, encoded(values), content) } else { answer(number, .failed(.isMissing(function))) }
        return number
    }
    /// The last answer of a call; `heard` is told those before it. It ends early if the task is cancelled.
    public static func ask(_ function: String, _ values: [String: Any] = [:], content: Data = Data(), heard: @escaping @MainActor (HostAnswer) -> Void = { _ in }) async throws -> HostAnswer {
        try Task.checkCancellation()
        let waiting = Waiting()
        return try await withTaskCancellationHandler {
            try await withCheckedThrowingContinuation { continuation in
                waiting.continuation = continuation
                // It may have been cancelled before there was anything to end.
                guard !Task.isCancelled else { return waiting.end(.failure(CancellationError())) }
                waiting.call = call(function, values, content: content) { event in
                    switch event {
                    case .came(let answer): heard(answer)
                    case .ended(let answer): waiting.end(.success(answer))
                    case .failed(let failure): waiting.end(.failure(failure))
                    }
                }
            }
        } onCancel: { onMain { waiting.end(.failure(CancellationError())) } }
    }
    @MainActor private final class Waiting {
        var continuation: CheckedContinuation<HostAnswer, any Error>?
        var call: HostCall?
        func end(_ result: Result<HostAnswer, any Error>) {
            continuation?.resume(with: result)
            (continuation, call) = (nil, nil)
        }
    }
    /// The answer of a function that answers at once; it fails for one that does not.
    public static func tryNow(_ function: String, _ values: [String: Any] = [:], content: Data = Data()) throws -> HostAnswer {
        var result = Result<HostAnswer, HostFailure>.failure(HostFailure(name: "InvalidStateError", message: "\(function) has no answer yet"))
        let call = call(function, values, content: content) {
            switch $0 {
            case .came: break
            case .ended(let answer): result = .success(answer)
            case .failed(let failure): result = .failure(failure)
            }
        }
        call.cancel()
        return try result.get()
    }
    /// Nil if it has none, or not yet.
    public static func now(_ function: String, _ values: [String: Any] = [:], content: Data = Data()) -> HostAnswer? { try? tryNow(function, values, content: content) }
    /// What needs no answer.
    public static func tell(_ function: String, _ values: [String: Any] = [:], content: Data = Data()) {
        provider?.call(0, function, encoded(values), content)
    }

    /// The host answers a call. One that is over hears no more, and a picture that came for it is given back.
    public static func answer(_ call: Int32, _ event: HostEvent) {
        if case .came = event { open[call]?(event) } else { open.removeValue(forKey: call)?(event) }
    }
    fileprivate static func cancel(_ call: Int32) { if open.removeValue(forKey: call) != nil { provider?.cancel(call) } }

    private static func encoded(_ values: [String: Any]) -> Data {
        guard let data = try? JSONSerialization.data(withJSONObject: values, options: .sortedKeys) else { preconditionFailure("A host is given numbers, texts, and lists of them") }
        return data
    }
}

/// What has the services.
@MainActor public protocol HostServiceProvider: AnyObject {
    /// `values` is a JSON object. The answers go to `HostServices.answer`; to a call with the number 0 there are none.
    func call(_ call: Int32, _ function: String, _ values: Data, _ content: Data)
    /// Nobody waits for the call any more.
    func cancel(_ call: Int32)
}

/// A call that goes on for as long as something refers to this.
public final class HostCall: Sendable {
    /// By which other calls name it to the host.
    public let number: Int32
    fileprivate init(number: Int32) { self.number = number }
    public func cancel() { onMain { [number] in HostServices.cancel(number) } }
    deinit { cancel() }
}

public enum HostEvent: Sendable {
    /// One of several.
    case came(HostAnswer)
    /// The last, and for most calls the only one.
    case ended(HostAnswer)
    case failed(HostFailure)
}

public struct HostAnswer: Sendable {
    /// JSON; empty for nothing.
    private let values: Data
    public let content: Data
    /// One that the host holds.
    public let picture: CGImage?
    public init(values: Data = Data(), content: Data = Data(), picture: CGImage? = nil) { (self.values, self.content, self.picture) = (values, content, picture) }
    public func read<T: Decodable>(_ type: T.Type = T.self) throws -> T { try JSONDecoder().decode(type, from: values) }
}

/// Why the host did not do something, by the names that browsers have for it.
public struct HostFailure: Error, Decodable, Equatable, Sendable, CustomStringConvertible {
    public let name, message: String
    public init(name: String, message: String) { (self.name, self.message) = (name, message) }
    static func isMissing(_ function: String) -> Self { Self(name: "NotSupportedError", message: "There is nothing here that has \(function)") }
    public var description: String { "\(name): \(message)" }
}

/// Something that the host holds under a number, for as long as something here refers to it.
public final class HostThing: Sendable {
    public let number: UInt32
    private let release: String
    /// `release` is the function that is told the number when nobody needs the thing any more.
    public init(_ number: UInt32, release: String) { (self.number, self.release) = (number, release) }
    deinit { onMain { [number, release] in HostServices.tell(release, ["number": number]) } }
}

extension CGImage {
    /// A picture that the host holds. It is told when nothing here refers to it any more.
    public convenience init(_heldByHost number: UInt32, width: Int, height: Int) {
        self.init(_held: _HeldPicture(number) { number in onMain { HostServices.tell("pictures.release", ["number": number]) } }, width: width, height: height)
    }
}

#if !os(WASI)
private let mainKey: DispatchSpecificKey<Bool> = {
    let key = DispatchSpecificKey<Bool>()
    DispatchQueue.main.setSpecific(key: key, value: true)
    return key
}()
/// A program without a run loop has the main queue go on in any of its threads.
private var isMain: Bool { DispatchQueue.getSpecific(key: mainKey) == true || Thread.isMainThread }
#endif

/// Does something on the main thread: now if this is it, else soon.
public func onMain(_ work: @escaping @MainActor @Sendable () -> Void) {
    #if os(WASI)
    MainActor.assumeIsolated(work)
    #else
    if isMain { MainActor.assumeIsolated(work) } else { DispatchQueue.main.async { MainActor.assumeIsolated(work) } }
    #endif
}
/// Has something done on the main thread and waits for it.
public func nowOnMain<T: Sendable>(_ work: @MainActor @Sendable () -> T) -> T {
    #if os(WASI)
    MainActor.assumeIsolated(work)
    #else
    isMain ? MainActor.assumeIsolated(work) : DispatchQueue.main.sync { MainActor.assumeIsolated(work) }
    #endif
}
/// The same for what may not go from one thread to another. The one that waits does nothing with it meanwhile.
public func onMainNow<T, Failure: Error>(_ work: @MainActor () throws(Failure) -> T) throws(Failure) -> T {
    nonisolated(unsafe) var result: Result<T, Failure>?
    withoutActuallyEscaping(work) { work in
        nonisolated(unsafe) let work = work
        nowOnMain { do throws(Failure) { result = .success(try work()) } catch { result = .failure(error) } }
    }
    return try result!.get()
}
