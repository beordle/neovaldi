import CoreGraphics
import Observation

public enum UIModalPresentationStyle: Int, Sendable { case fullScreen = 0, pageSheet, formSheet, currentContext, custom, overFullScreen, overCurrentContext, popover, none = -1, automatic = -2 }
/// How a view comes. SwiftUI's own way is used for all.
public enum UIModalTransitionStyle: Int, Sendable { case coverVertical = 0, flipHorizontal, crossDissolve, partialCurl }

/// What a controller presents. Followed by what shows the controller, which puts it over that.
@Observable @MainActor public final class _Presented {
    @ObservationIgnored private weak var owner: UIViewController?
    public fileprivate(set) var controller: UIViewController?
    /// Goes up when something changed of how it is presented.
    public var changes = 0
    @ObservationIgnored fileprivate var shown: (() -> Void)?
    nonisolated init(_ owner: UIViewController) { self.owner = owner }
    fileprivate func begin(_ controller: UIViewController, _ completion: (() -> Void)?) {
        controller._presenter = owner
        (self.controller, shown) = (controller, completion)
    }
    /// It is on the screen.
    public func _isThere() {
        shown?()
        shown = nil
    }
    func end() {
        controller?._presenter = nil
        controller = nil
    }
    /// The user put it away.
    public func _endedByUser() {
        guard let controller else { return }
        end()
        if let presentation = controller.presentation { presentation.delegate?.presentationControllerDidDismiss(presentation) }
    }
}
extension UIViewController {
    open var presentedViewController: UIViewController? { _presented.controller }
    open var presentingViewController: UIViewController? { _presenter ?? parent?.presentingViewController }
    /// Shows another controller over what there is. One that stands in a SwiftUI view does so from what is on top.
    open func present(_ viewControllerToPresent: UIViewController, animated flag: Bool, completion: (() -> Void)? = nil) {
        let root = UIApplication.shared.keyWindow?.rootViewController
        var place = self
        while let parent = place.parent { place = parent }
        if place !== root, place._presenter == nil, let root {
            place = root
            while let next = place.presentedViewController { place = next }
        }
        guard place.presentedViewController == nil, viewControllerToPresent._presenter == nil else {
            return FileHandle.standardError.write(Data("Attempt to present a controller where one is already presented\n".utf8))
        }
        place._presented.begin(viewControllerToPresent, completion)
    }

    private func presentation<P: UIPresentationController>(_ kind: P.Type, _ make: () -> P) -> P {
        if let known = presentation as? P { return known }
        let made = make()
        made.delegate = presentation?.delegate
        presentation = made
        return made
    }
    /// How it is presented.
    open var presentationController: UIPresentationController? {
        switch modalPresentationStyle {
        case .popover: popoverPresentationController
        case .automatic, .pageSheet, .formSheet: sheetPresentationController
        default: presentation(UIPresentationController.self) { UIPresentationController(self) }
        }
    }
    /// Of one that is presented as a sheet.
    open var sheetPresentationController: UISheetPresentationController? {
        [.automatic, .pageSheet, .formSheet].contains(modalPresentationStyle) ? presentation(UISheetPresentationController.self) { UISheetPresentationController(self) } : nil
    }
    /// Of one that is presented beside something.
    open var popoverPresentationController: UIPopoverPresentationController? {
        modalPresentationStyle == .popover ? presentation(UIPopoverPresentationController.self) { UIPopoverPresentationController(self) } : nil
    }
}

/// How a controller is presented, and who hears of it.
@preconcurrency @MainActor open class UIPresentationController: NSObject {
    fileprivate init(_ presented: UIViewController) { presentedViewController = presented }
    public private(set) unowned var presentedViewController: UIViewController
    open var presentingViewController: UIViewController? { presentedViewController.presentingViewController }
    open weak var delegate: (any UIAdaptivePresentationControllerDelegate)?
    fileprivate func changed() { presentedViewController._presenter?._presented.changes += 1 }
}
@preconcurrency @MainActor public protocol UIAdaptivePresentationControllerDelegate: NSObjectProtocol {
    /// After the user has put it away, and not after the app has.
    func presentationControllerDidDismiss(_ presentationController: UIPresentationController)
}
extension UIAdaptivePresentationControllerDelegate { public func presentationControllerDidDismiss(_ presentationController: UIPresentationController) {} }

open class UISheetPresentationController: UIPresentationController {
    /// How high a sheet can stand.
    @preconcurrency @MainActor open class Detent: NSObject {
        public struct Identifier: RawRepresentable, Hashable, Sendable {
            public let rawValue: String
            public init(rawValue: String) { self.rawValue = rawValue }
            public init(_ rawValue: String) { self.rawValue = rawValue }
            public static let medium = Identifier("com.apple.UIKit.medium"), large = Identifier("com.apple.UIKit.large")
        }
        public let identifier: Identifier
        /// Nil for the two that the system has.
        public let _height: ((CGFloat) -> CGFloat?)?
        private init(_ identifier: Identifier, _ height: ((CGFloat) -> CGFloat?)? = nil) { (self.identifier, _height) = (identifier, height) }
        open class func medium() -> Detent { Detent(.medium) }
        open class func large() -> Detent { Detent(.large) }
        /// As high as the app says, of as much as there can be.
        open class func custom(identifier: Identifier? = nil, resolver: @escaping (any UISheetPresentationControllerDetentResolutionContext) -> CGFloat?) -> Detent {
            Detent(identifier ?? Identifier(UUID().uuidString)) { resolver(Room(maximumDetentValue: $0)) }
        }
        private final class Room: NSObject, UISheetPresentationControllerDetentResolutionContext {
            let maximumDetentValue: CGFloat
            var containerTraitCollection: UITraitCollection { .current }
            init(maximumDetentValue: CGFloat) { self.maximumDetentValue = maximumDetentValue }
        }
    }
    open var detents = [Detent.large()] { didSet { changed() } }
    open var selectedDetentIdentifier: Detent.Identifier? { didSet { if selectedDetentIdentifier != oldValue { changed() } } }
    open var largestUndimmedDetentIdentifier: Detent.Identifier? { didSet { changed() } }
    open var prefersGrabberVisible = false { didSet { changed() } }
    open var preferredCornerRadius: CGFloat? { didSet { changed() } }
    /// Brings changes about in the system's own movement.
    open func animateChanges(_ changes: () -> Void) { UIView.animate(withDuration: 0.35, animations: changes) }
}
@preconcurrency @MainActor public protocol UISheetPresentationControllerDetentResolutionContext: NSObjectProtocol {
    var containerTraitCollection: UITraitCollection { get }
    var maximumDetentValue: CGFloat { get }
}

public struct UIPopoverArrowDirection: OptionSet, Sendable {
    public let rawValue: UInt
    public init(rawValue: UInt) { self.rawValue = rawValue }
    public static let up = Self(rawValue: 1), down = Self(rawValue: 2), left = Self(rawValue: 4), right = Self(rawValue: 8), any = Self(rawValue: 15), unknown = Self(rawValue: .max)
}
open class UIPopoverPresentationController: UIPresentationController {
    /// What it stands beside: a part of a view, or all of it where none is said. Without one it is in the middle of the screen.
    open var sourceView: UIView? { didSet { changed() } }
    open var sourceRect = CGRect.null { didSet { changed() } }
    open var permittedArrowDirections = UIPopoverArrowDirection.any { didSet { changed() } }
    /// On the screen.
    public var _source: CGRect {
        guard let sourceView else { return CGRect(x: UIScreen.main.bounds.midX, y: UIScreen.main.bounds.midY, width: 0, height: 0) }
        return sourceView.convert(sourceRect.isNull ? sourceView.bounds : sourceRect, to: nil)
    }
}
