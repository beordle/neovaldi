import Foundation
import FoundationAdditions
import HostServices

/// Shows the video of a player. The pictures go from the browser to the screen; the app only says where.
open class AVPlayerLayer: CALayer, _KeyValueObserved {
    public required init() {
        super.init()
        contentsGravity = videoGravity.contents
        masksToBounds = true
    }
    public convenience init(player: AVPlayer?) {
        self.init()
        self.player = player
        // An initializer has no observers called.
        onMainNow { follow(nil) }
    }
    deinit { onMain { [player, id = ObjectIdentifier(self)] in player?.forget(id) } }

    open var player: AVPlayer? { didSet { if player !== oldValue { onMainNow { follow(oldValue) } } } }
    open var videoGravity = AVLayerVideoGravity.resizeAspect { didSet { contentsGravity = videoGravity.contents } }
    /// Whether there is a picture of what is played now.
    public private(set) var isReadyForDisplay = false { didSet { if isReadyForDisplay != oldValue { _announce(\AVPlayerLayer.isReadyForDisplay) } } }
    /// Where the picture is in the layer.
    open var videoRect: CGRect { isReadyForDisplay ? _picture?.frame ?? .zero : .zero }

    private var pictures: HostCall?
    @MainActor private func follow(_ old: AVPlayer?) {
        old?.watch(self, nil)
        player?.watch(self) { [weak self] in self?.show() }
        show()
    }
    /// The last picture of one stays until the next one has its own.
    @MainActor private func show() {
        isReadyForDisplay = false
        guard let playback = player?.currentItem?.playback else {
            pictures = nil
            return _show(nil)
        }
        pictures = playback.pictures { [weak self] in
            guard let self, let picture = $0.picture else { return }
            _show(picture)
            isReadyForDisplay = true
        }
    }
}
