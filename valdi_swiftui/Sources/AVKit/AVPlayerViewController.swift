import AVFoundation
import SwiftUI

/// A speed that the user can choose.
open class AVPlaybackSpeed: NSObject, @unchecked Sendable {
    public let rate: Float, localizedName: String
    public init(rate: Float, localizedName: String) { (self.rate, self.localizedName) = (rate, localizedName) }
    open var localizedNumericName: String { "\(rate.formatted(.number.precision(.fractionLength(0...2))))×" }
    public static let systemDefaultSpeeds: [AVPlaybackSpeed] = [0.5, 1, 1.25, 1.5, 2].map { AVPlaybackSpeed(rate: $0, localizedName: "\($0)×") }
}

/// A view controller that shows what a player plays, with the controls of the system.
@preconcurrency @MainActor open class AVPlayerViewController: UIViewController {
    private let look = PlayerLook()
    private lazy var screen = UIHostingController(rootView: AnyView(EmptyView()))
    nonisolated public override init() { super.init() }

    open var player: AVPlayer? { didSet { if player !== oldValue { show() } } }
    open var showsPlaybackControls: Bool { get { look.showsControls } set { look.showsControls = newValue } }
    open var videoGravity: AVLayerVideoGravity { get { look.gravity } set { look.gravity = newValue } }
    /// The user can only start and stop it.
    open var requiresLinearPlayback: Bool { get { look.isLinear } set { look.isLinear = newValue } }
    /// None for no choice.
    open var speeds: [AVPlaybackSpeed] { get { look.speeds } set { look.speeds = newValue } }
    open var selectedSpeed: AVPlaybackSpeed? { look.speed ?? look.speeds.first { $0.rate == player?.defaultRate } }
    open func selectSpeed(_ speed: AVPlaybackSpeed) {
        guard look.speeds.contains(where: { $0 === speed || $0.rate == speed.rate }) else { return }
        look.speed = speed
        player?.defaultRate = speed.rate
        if let player, player.rate != 0 { player.rate = speed.rate }
    }
    open var entersFullScreenWhenPlaybackBegins: Bool { get { look.entersFull } set { look.entersFull = newValue } }
    open var exitsFullScreenWhenPlaybackEnds: Bool { get { look.exitsFull } set { look.exitsFull = newValue } }

    /// Whether there is a picture.
    open var isReadyForDisplay: Bool { look.layer?.isReadyForDisplay ?? false }
    /// Where the picture is in the view.
    open var videoBounds: CGRect { look.layer?.videoRect ?? .zero }
    /// Between the video and the controls; the app puts its own views into it.
    public private(set) lazy var contentOverlayView: UIView? = UIView()

    open override func loadView() {
        addChild(screen)
        view = screen.view
        show()
    }
    private func show() { screen.rootView = AnyView(PlayerScreen(player: player, look: look, overlay: Over(view: contentOverlayView!))) }

    private struct Over: UIViewRepresentable {
        let view: UIView
        func makeUIView(context: Context) -> UIView { view }
        func updateUIView(_ view: UIView, context: Context) {}
    }
}
