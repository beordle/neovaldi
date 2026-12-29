import CoreGraphics

/// Decodes one video, each of its pictures after the one before.
@MainActor public protocol _VideoDecoder: AnyObject {
    /// `isKey` says that the picture needs none of those before it.
    func decode(_ picture: Data, isKey: Bool)
    /// It shows nothing more.
    func stop()
}
extension UIDisplay {
    /// What makes a decoder, for a kind of video as RFC 6381 names it ("avc1.42001f") and the kind's own description of
    /// the video (for H.264, the one that an MP4 file has). It calls `show` with each picture, or with nil once it can
    /// decode no more. Nil where there is none.
    public static var _makeVideoDecoder: ((_ codec: String, _ description: Data, _ show: @escaping @MainActor (CGImage?) -> Void) -> any _VideoDecoder)?
}
