import MetalKit
import UIKit

@main
final class SkyglassApp: UIResponder, UIApplicationDelegate {
    var window: UIWindow?

    func application(_ application: UIApplication, didFinishLaunchingWithOptions options: [UIApplication.LaunchOptionsKey: Any]?) -> Bool {
        let window = UIWindow(frame: UIScreen.main.bounds)
        window.rootViewController = SkyglassController()
        window.makeKeyAndVisible()
        self.window = window
        return true
    }
}

private final class SkyglassController: UIViewController {
    private var sky: MTKView?
    private var renderer: SkyRenderer?
    private var controls: UIView?
    private var insets = UIEdgeInsets.zero

    override var preferredStatusBarStyle: UIStatusBarStyle { .lightContent }

    override func viewDidLoad() {
        super.viewDidLoad()
        view.backgroundColor = UIColor(red: 0.11, green: 0.12, blue: 0.26, alpha: 1)
        if let device = MTLCreateSystemDefaultDevice() {
            let metal = MTKView(frame: view.bounds, device: device)
            metal.autoresizingMask = [.flexibleWidth, .flexibleHeight]
            metal.isUserInteractionEnabled = false
            do {
                renderer = try SkyRenderer(view: metal, device: device)
                view.addSubview(metal)
                sky = metal
            } catch {
                NSLog("Skyglass Metal error: %@", String(describing: error))
            }
        }
        if let valdi = SkyglassLoadControls({ [weak self] json in
            guard let self, let sky else { return }
            renderer?.update(json: json, view: sky)
        }) {
            valdi.frame = view.bounds
            valdi.autoresizingMask = [.flexibleWidth, .flexibleHeight]
            view.addSubview(valdi)
            controls = valdi
        }
        NotificationCenter.default.addObserver(self, selector: #selector(appInactive),
            name: UIApplication.willResignActiveNotification, object: nil)
        NotificationCenter.default.addObserver(self, selector: #selector(appActive),
            name: UIApplication.didBecomeActiveNotification, object: nil)
    }

    override func viewSafeAreaInsetsDidChange() {
        super.viewSafeAreaInsetsDidChange()
        let next = view.safeAreaInsets
        guard let controls, next != insets else { return }
        insets = next
        SkyglassSetSafeArea(controls, next.top, next.bottom, UIAccessibility.isReduceMotionEnabled)
    }

    @objc private func appInactive() {
        if let sky { renderer?.setActive(false, view: sky) }
    }

    @objc private func appActive() {
        if let sky { renderer?.setActive(true, view: sky) }
    }

    deinit {
        NotificationCenter.default.removeObserver(self)
        if let controls { SkyglassDestroyControls(controls) }
    }
}
