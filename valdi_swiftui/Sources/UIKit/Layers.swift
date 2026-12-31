import CoreGraphics

/// Where what a layer shows is in it, and whether it is made to fit.
public struct CALayerContentsGravity: RawRepresentable, Hashable, Sendable {
    public let rawValue: String
    public init(rawValue: String) { self.rawValue = rawValue }
    public static let center = Self(rawValue: "center"), top = Self(rawValue: "top"), bottom = Self(rawValue: "bottom"), left = Self(rawValue: "left"), right = Self(rawValue: "right")
    public static let topLeft = Self(rawValue: "topLeft"), topRight = Self(rawValue: "topRight"), bottomLeft = Self(rawValue: "bottomLeft"), bottomRight = Self(rawValue: "bottomRight")
    public static let resize = Self(rawValue: "resize"), resizeAspect = Self(rawValue: "resizeAspect"), resizeAspectFill = Self(rawValue: "resizeAspectFill")

    /// Where a picture of that size, in points, is in a layer.
    public func _place(_ size: CGSize, in bounds: CGSize) -> CGRect {
        var placed = size
        if self == .resize { placed = bounds } else if self == .resizeAspect || self == .resizeAspectFill, size.width > 0, size.height > 0 {
            let across = bounds.width / size.width, down = bounds.height / size.height, scale = self == .resizeAspect ? min(across, down) : max(across, down)
            placed = CGSize(width: size.width * scale, height: size.height * scale)
        }
        let room = CGSize(width: bounds.width - placed.width, height: bounds.height - placed.height), name = rawValue.lowercased()
        return CGRect(origin: CGPoint(x: name.hasSuffix("left") ? 0 : name.hasSuffix("right") ? room.width : room.width / 2,
                                      y: name.hasPrefix("top") ? 0 : name.hasPrefix("bottom") ? room.height : room.height / 2), size: placed)
    }
}

/// What shows a view, and what is shown in one without being a view: a color, a picture, and other layers.
open class CALayer: NSObject {
    public required override init() {}
    /// The view whose own layer this is. Its place is that of the view then.
    weak var view: UIView?
    public private(set) weak var superlayer: CALayer?
    /// The view that is another when this is.
    private var home: UIView? { view ?? superlayer?.home }
    public func _changed() { onMainThread { [weak self] in self?.home?._changed() } }
    /// Layers are not bound to the main thread, but are shown there.
    private func onMainThread<T>(_ work: @MainActor () -> T) -> T { MainActor.assumeIsolated(work) }

    // MARK: Place

    private var place = CGRect.zero, origin = CGPoint.zero
    open var frame: CGRect {
        get { view.map { view in onMainThread { view.frame } } ?? place }
        set {
            guard newValue != frame else { return }
            if let view { onMainThread { view.frame = newValue } } else {
                place = newValue
                _changed()
            }
        }
    }
    open var bounds: CGRect {
        get { view.map { view in onMainThread { view.bounds } } ?? CGRect(origin: origin, size: place.size) }
        set {
            if let view { onMainThread { view.bounds = newValue } } else {
                origin = newValue.origin
                // It grows on all sides.
                frame = CGRect(x: position.x - newValue.width / 2, y: position.y - newValue.height / 2, width: newValue.width, height: newValue.height)
            }
        }
    }
    /// The middle of it, in the layer that it is in.
    open var position: CGPoint {
        get { CGPoint(x: frame.midX, y: frame.midY) }
        set { frame.origin = CGPoint(x: newValue.x - frame.width / 2, y: newValue.y - frame.height / 2) }
    }

    // MARK: Look

    /// A view's own color, which goes with the light and the dark; one that the layer is given stays as it is.
    var color: UIColor? { didSet { if color != oldValue { _changed() } } }
    open var backgroundColor: CGColor? {
        get { color?.cgColor }
        set { color = newValue.map(UIColor.init(cgColor:)) }
    }
    open var cornerRadius: CGFloat = 0 { didSet { if cornerRadius != oldValue { _changed() } } }
    /// A line along its edge, within it; black where no color is given.
    open var borderWidth: CGFloat = 0 { didSet { if borderWidth != oldValue { _changed() } } }
    open var borderColor: CGColor? = CGColor(red: 0, green: 0, blue: 0, alpha: 1) { didSet { _changed() } }
    open var opacity: Float = 1 { didSet { if opacity != oldValue { _changed() } } }
    open var isHidden = false { didSet { if isHidden != oldValue { _changed() } } }
    /// Whether what is in it ends where it does.
    open var masksToBounds = false { didSet { if masksToBounds != oldValue { _changed() } } }

    // MARK: Others in it

    private var inside: [CALayer] = []
    open var sublayers: [CALayer]? {
        get { inside.isEmpty ? nil : inside }
        set {
            inside.forEach { $0.superlayer = nil }
            inside = []
            newValue?.forEach(addSublayer)
            _changed()
        }
    }
    open func addSublayer(_ layer: CALayer) { insertSublayer(layer, at: UInt32(inside.count)) }
    open func insertSublayer(_ layer: CALayer, at idx: UInt32) {
        layer.removeFromSuperlayer()
        layer.superlayer = self
        inside.insert(layer, at: min(Int(idx), inside.count))
        _changed()
    }
    open func insertSublayer(_ layer: CALayer, below sibling: CALayer?) { insert(layer, beside: sibling, 0) }
    open func insertSublayer(_ layer: CALayer, above sibling: CALayer?) { insert(layer, beside: sibling, 1) }
    private func insert(_ layer: CALayer, beside sibling: CALayer?, _ step: Int) {
        guard layer !== sibling else { return }
        layer.removeFromSuperlayer()
        insertSublayer(layer, at: UInt32(sibling.flatMap { sibling in inside.firstIndex { $0 === sibling } }.map { $0 + step } ?? step * inside.count))
    }
    open func removeFromSuperlayer() {
        guard let above = superlayer else { return }
        above.inside.removeAll { $0 === self }
        superlayer = nil
        above._changed()
    }

    // MARK: A picture

    /// A `CGImage`, or nothing.
    open var contents: Any? {
        get { image }
        set { _show(newValue as? CGImage) }
    }
    open var contentsGravity = CALayerContentsGravity.resize { didSet { if contentsGravity != oldValue { _changed() } } }
    /// How many pixels of its picture make a point.
    open var contentsScale: CGFloat = 1 { didSet { if contentsScale != oldValue { _changed() } } }
    private var image: CGImage?
    private var thing: _RendererThing?
    private var needsDisplay = false
    /// Whether the picture is seen as in a mirror.
    public var _isMirrored = false { didSet { if _isMirrored != oldValue { _changed() } } }

    /// Another picture in the place of the last one, as of a video, has nothing laid out again.
    public func _show(_ image: CGImage?) {
        let old = self.image
        guard image !== old else { return }
        self.image = image
        needsDisplay = true
        if old?.width != image?.width || old?.height != image?.height { _changed() }
        onMainThread { UIDisplay._request() }
    }
    /// What a picture is to be drawn as: its number for an `ExternalTextureView`, and where.
    public var _picture: (id: UInt32, frame: CGRect, isMirrored: Bool)? {
        guard let image, contentsScale > 0 else { return nil }
        let thing = thing ?? _RendererThing()
        self.thing = thing
        return (thing.id, contentsGravity._place(CGSize(width: CGFloat(image.width) / contentsScale, height: CGFloat(image.height) / contentsScale), in: bounds.size), _isMirrored)
    }
    @MainActor func display() {
        inside.forEach { $0.display() }
        guard let picture = _picture, let image, let thing, let renderer = UIDisplay._renderer else { return }
        let isMissing = thing.isMissing()
        guard needsDisplay || isMissing else { return }
        needsDisplay = false
        let scale = UIScreen.main.scale
        renderer.show(thing.id, image, image._fit(CGSize(width: picture.frame.width * scale, height: picture.frame.height * scale), .medium))
    }
}
