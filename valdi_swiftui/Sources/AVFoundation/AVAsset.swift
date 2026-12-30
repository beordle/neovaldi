import CoreGraphics
import Foundation
import HostServices

/// Something of an asset that takes a while to be known.
public class AVPartialAsyncProperty<Root>: @unchecked Sendable {
    fileprivate init() {}
}
public class AVAsyncProperty<Root, Value>: AVPartialAsyncProperty<Root>, @unchecked Sendable {
    public enum Status { case notYetLoaded, loading, loaded(Value), failed(NSError) }
    fileprivate let read: @Sendable (AVAsset.Looked) -> Value
    fileprivate init(_ read: @escaping @Sendable (AVAsset.Looked) -> Value) { self.read = read }
}
/// What has such things.
public protocol AVAsynchronousKeyValueLoading: AnyObject {}
extension AVAsynchronousKeyValueLoading where Self: AVAsset {
    public func load<A>(_ propertyA: AVAsyncProperty<Self, A>) async throws -> A { propertyA.read(try await look()) }
    public func load<A, B>(_ propertyA: AVAsyncProperty<Self, A>, _ propertyB: AVAsyncProperty<Self, B>) async throws -> (A, B) {
        let looked = try await look()
        return (propertyA.read(looked), propertyB.read(looked))
    }
    public func load<A, B, C>(_ propertyA: AVAsyncProperty<Self, A>, _ propertyB: AVAsyncProperty<Self, B>, _ propertyC: AVAsyncProperty<Self, C>) async throws -> (A, B, C) {
        let looked = try await look()
        return (propertyA.read(looked), propertyB.read(looked), propertyC.read(looked))
    }
    public func load<A, B, C, D>(_ propertyA: AVAsyncProperty<Self, A>, _ propertyB: AVAsyncProperty<Self, B>, _ propertyC: AVAsyncProperty<Self, C>, _ propertyD: AVAsyncProperty<Self, D>) async throws -> (A, B, C, D) {
        let looked = try await look()
        return (propertyA.read(looked), propertyB.read(looked), propertyC.read(looked), propertyD.read(looked))
    }
    public func status<A>(of property: AVAsyncProperty<Self, A>) -> AVAsyncProperty<Self, A>.Status {
        onMainNow {
            switch looked {
            case .success(let looked): .loaded(property.read(looked))
            case .failure(let error): .failed(error as NSError)
            case nil: looking == nil ? .notYetLoaded : .loading
            }
        }
    }
}
extension AVPartialAsyncProperty where Root: AVAsset {
    /// Indefinite for what goes on for ever.
    public static var duration: AVAsyncProperty<Root, CMTime> { AVAsyncProperty { $0.length } }
    public static var isPlayable: AVAsyncProperty<Root, Bool> { AVAsyncProperty { $0.isPlayable } }
    /// A browser knows both exactly, as soon as it knows them.
    public static var providesPreciseDurationAndTiming: AVAsyncProperty<Root, Bool> { AVAsyncProperty { $0.isPlayable } }
}
public let AVURLAssetPreferPreciseDurationAndTimingKey = "AVURLAssetPreferPreciseDurationAndTimingKey"

/// A video or a sound, which may be played by several items.
open class AVAsset: NSObject, AVAsynchronousKeyValueLoading, _MadeByAddress, @unchecked Sendable {
    /// What the browser says of it.
    struct Looked: Decodable {
        var duration: Double?, width = 0.0, height = 0.0, isPlayable = true
        enum CodingKeys: CodingKey { case duration, width, height }
        var length: CMTime { isPlayable ? duration.map { CMTime(seconds: $0) } ?? .indefinite : .zero }
        static var nothing: Self { Self(duration: 0, isPlayable: false) }
        init(duration: Double?, isPlayable: Bool) { (self.duration, self.isPlayable) = (duration, isPlayable) }
        init(from decoder: any Decoder) throws {
            let values = try decoder.container(keyedBy: CodingKeys.self)
            duration = try values.decodeIfPresent(Double.self, forKey: .duration)
            (width, height) = (try values.decode(Double.self, forKey: .width), try values.decode(Double.self, forKey: .height))
        }
    }
    let source: _Playback.Source
    @MainActor fileprivate var looked: Result<Looked, any Error>?, looking: Task<Looked, any Error>?
    init(_ source: _Playback.Source) { self.source = source }

    @MainActor fileprivate func look() async throws -> Looked {
        if let looked { return try looked.get() }
        let looking = looking ?? Task { [source] in
            do { return try await HostServices.ask("player.look", source.values).read() } catch let failure as HostFailure where failure.name == "NotSupportedError" || failure.name == "EncodingError" {
                // It is there, and cannot be played: that is an answer too.
                return .nothing
            } catch let failure as HostFailure { throw AVError(playing: failure) }
        }
        self.looking = looking
        let result = await looking.result
        // One that was taken back may be asked for again.
        if self.looking == looking { (self.looking, looked) = (nil, looking.isCancelled ? nil : result) }
        return try result.get()
    }
    open func cancelLoading() {
        onMain { [self] in
            looking?.cancel()
            looking = nil
        }
    }
}
extension CMTime {
    /// As fine as players tell it.
    init(seconds: Double) { self.init(seconds: seconds, preferredTimescale: 1_000_000_000) }
}

/// An asset is one of its subclass, and only the initializer of a protocol can choose that.
public protocol _MadeByAddress {}
extension _MadeByAddress where Self: AVAsset {
    public init(url URL: URL) { self = AVURLAsset(url: URL, options: nil) as! Self }
}

/// One at an address, or in a file of the app's. The server of another site must let the page see its videos (`Access-Control-Allow-Origin`).
open class AVURLAsset: AVAsset, @unchecked Sendable {
    public let url: URL
    /// A browser fetches it by itself, and knows its times exactly; there is nothing else to be chosen.
    public init(url URL: URL, options: [String: Any]? = nil) {
        url = URL
        super.init(.url(URL))
        for key in (options ?? [:]).keys where key != AVURLAssetPreferPreciseDurationAndTimingKey { print("AVURLAsset: a browser loads \(URL.lastPathComponent) by itself, without \(key)") }
    }
}

/// Gives pictures of a video at the times that are asked for.
open class AVAssetImageGenerator: NSObject, @unchecked Sendable {
    public enum Result: Int, Sendable { case succeeded = 0, failed, cancelled }
    public let asset: AVAsset
    public init(asset: AVAsset) { self.asset = asset }
    /// What a picture is made to fit; zero for as large as it is.
    open var maximumSize = CGSize.zero
    /// The browser gives the picture that is seen at the time itself, whatever is allowed.
    open var requestedTimeToleranceBefore = CMTime.positiveInfinity
    open var requestedTimeToleranceAfter = CMTime.positiveInfinity
    /// The browser turns each picture upright.
    open var appliesPreferredTrackTransform: Bool { get { true } set {} }
    @MainActor private var tasks: [Int: Task<Void, Never>] = [:], last = 0

    open func image(at time: CMTime) async throws -> (image: CGImage, actualTime: CMTime) {
        struct Answer: Decodable { let time: Double }
        guard time.isNumeric else { throw AVError(.noImageAtTime, "\(time) is no time of a video") }
        do {
            let answer = try await HostServices.ask("player.picture", asset.source.values.merging(["time": time.seconds, "size": [Double(maximumSize.width), Double(maximumSize.height)]]) { $1 })
            guard let picture = answer.picture else { throw AVError(.noImageAtTime) }
            return (picture, CMTime(seconds: try answer.read(Answer.self).time))
        } catch let failure as HostFailure { throw AVError(playing: failure) }
    }
    /// One after the other, as they are asked for.
    open func images(for times: [CMTime]) -> Images { Images(generator: self, times: times) }
    public struct Images: AsyncSequence, Sendable {
        public enum Element: Sendable {
            case success(requestedTime: CMTime, image: CGImage, actualTime: CMTime), failure(requestedTime: CMTime, error: any Error)
            public var requestedTime: CMTime { switch self { case .success(let time, _, _), .failure(let time, _): time } }
            public var image: CGImage { get throws { switch self { case .success(_, let image, _): return image; case .failure(_, let error): throw error } } }
            public var actualTime: CMTime { get throws { switch self { case .success(_, _, let time): return time; case .failure(_, let error): throw error } } }
        }
        fileprivate let generator: AVAssetImageGenerator, times: [CMTime]
        public struct AsyncIterator: AsyncIteratorProtocol {
            fileprivate let generator: AVAssetImageGenerator
            fileprivate var times: ArraySlice<CMTime>
            public mutating func next() async -> Element? {
                guard !Task.isCancelled, let time = times.popFirst() else { return nil }
                do {
                    let made = try await generator.image(at: time)
                    return .success(requestedTime: time, image: made.image, actualTime: made.actualTime)
                } catch { return .failure(requestedTime: time, error: error) }
            }
        }
        public func makeAsyncIterator() -> AsyncIterator { AsyncIterator(generator: generator, times: times[...]) }
    }
    open func generateCGImageAsynchronously(for requestedTime: CMTime, completionHandler handler: @escaping @Sendable (CGImage?, CMTime, (any Error)?) -> Void) {
        generateCGImagesAsynchronously(forTimes: [NSValue(time: requestedTime)]) { _, image, time, _, error in handler(image, time, error) }
    }
    open func generateCGImagesAsynchronously(forTimes requestedTimes: [NSValue], completionHandler handler: @escaping AVAssetImageGeneratorCompletionHandler) {
        let times = requestedTimes.map(\.timeValue)
        onMain { [self] in
            last += 1
            let number = last
            tasks[number] = Task {
                for time in times {
                    do {
                        let made = try await image(at: time)
                        handler(time, made.image, made.actualTime, .succeeded, nil)
                    } catch { handler(time, nil, .invalid, error is CancellationError ? .cancelled : .failed, error) }
                }
                tasks[number] = nil
            }
        }
    }
    open func cancelAllCGImageGeneration() { onMain { [self] in tasks.values.forEach { $0.cancel() } } }
}
public typealias AVAssetImageGeneratorCompletionHandler = @Sendable (_ requestedTime: CMTime, _ image: CGImage?, _ actualTime: CMTime, _ result: AVAssetImageGenerator.Result, _ error: (any Error)?) -> Void
