import CoreGraphics
import Foundation

/// The pictures or the sound of an asset.
///
/// A browser says how large the pictures are, as they are seen, and whether there is a sound; what they are coded in, how many come in a second and
/// which languages there are it keeps to itself, so none of that is here.
open class AVAssetTrack: NSObject, AVAsynchronousKeyValueLoading, @unchecked Sendable {
    public let mediaType: AVMediaType
    public let trackID: CMPersistentTrackID
    /// The track holds it: what is to be loaded comes from there.
    public let _whole: AVAsset
    open var asset: AVAsset? { _whole }
    fileprivate init(_ mediaType: AVMediaType, _ trackID: CMPersistentTrackID, of asset: AVAsset) { (self.mediaType, self.trackID, _whole) = (mediaType, trackID, asset) }
    fileprivate var characteristic: AVMediaCharacteristic { mediaType == .video ? .visual : .audible }
    open func hasMediaCharacteristic(_ mediaCharacteristic: AVMediaCharacteristic) -> Bool { mediaCharacteristic == characteristic }
    open override func isEqual(_ object: Any?) -> Bool { (object as? AVAssetTrack).map { $0._whole === _whole && $0.trackID == trackID } ?? false }
    open override var hash: Int { ObjectIdentifier(_whole).hashValue ^ Int(trackID) }
}
extension AVPartialAsyncProperty where Root: AVAssetTrack {
    /// Upright; zero for a sound.
    public static var naturalSize: AVAsyncProperty<Root, CGSize> { AVAsyncProperty { $0.mediaType == .video ? CGSize(width: $1.width, height: $1.height) : .zero } }
    /// The browser turns the pictures itself, and there is nothing left to be done.
    public static var preferredTransform: AVAsyncProperty<Root, CGAffineTransform> { AVAsyncProperty { _, _ in .identity } }
    public static var timeRange: AVAsyncProperty<Root, CMTimeRange> { AVAsyncProperty { CMTimeRange(start: .zero, duration: $1.length) } }
    public static var isPlayable: AVAsyncProperty<Root, Bool> { AVAsyncProperty { $1.isPlayable } }
    public static var isDecodable: AVAsyncProperty<Root, Bool> { AVAsyncProperty { $1.isPlayable } }
    public static var mediaCharacteristics: AVAsyncProperty<Root, [AVMediaCharacteristic]> { AVAsyncProperty { track, _ in [track.characteristic] } }
}

extension AVAsset {
    func tracks(_ looked: Looked, _ isWanted: (AVMediaType) -> Bool = { _ in true }) throws -> [AVAssetTrack] {
        guard looked.isPlayable else { throw AVError(.fileFormatNotRecognized, "The browser does not say what is in something that it cannot play") }
        let hasPictures = looked.width > 0
        var tracks: [AVAssetTrack] = []
        if hasPictures, isWanted(.video) { tracks.append(AVAssetTrack(.video, 1, of: self)) }
        if isWanted(.audio) {
            guard let hasSound = hasPictures ? looked.hasSound : true else { throw AVError(.unknown, "This browser does not say whether the video has a sound") }
            if hasSound { tracks.append(AVAssetTrack(.audio, hasPictures ? 2 : 1, of: self)) }
        }
        return tracks
    }
    public func loadTracks(withMediaType mediaType: AVMediaType) async throws -> [AVAssetTrack] { try await tracks(look()) { $0 == mediaType } }
    public func loadTracks(withMediaCharacteristic mediaCharacteristic: AVMediaCharacteristic) async throws -> [AVAssetTrack] {
        try await tracks(look()) { mediaCharacteristic == ($0 == .video ? .visual : .audible) }
    }
    public func loadTrack(withTrackID trackID: CMPersistentTrackID) async throws -> AVAssetTrack? { try await tracks(look()).first { $0.trackID == trackID } }
    public func loadTracks(withMediaType mediaType: AVMediaType, completionHandler: @escaping @Sendable ([AVAssetTrack]?, (any Error)?) -> Void) {
        Task { do { completionHandler(try await loadTracks(withMediaType: mediaType), nil) } catch { completionHandler(nil, error) } }
    }
    public func loadTracks(withMediaCharacteristic mediaCharacteristic: AVMediaCharacteristic, completionHandler: @escaping @Sendable ([AVAssetTrack]?, (any Error)?) -> Void) {
        Task { do { completionHandler(try await loadTracks(withMediaCharacteristic: mediaCharacteristic), nil) } catch { completionHandler(nil, error) } }
    }
    public func loadTrack(withTrackID trackID: CMPersistentTrackID, completionHandler: @escaping @Sendable (AVAssetTrack?, (any Error)?) -> Void) {
        Task { do { completionHandler(try await loadTrack(withTrackID: trackID), nil) } catch { completionHandler(nil, error) } }
    }
}
