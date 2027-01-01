import CoreGraphics

/// The pixels of one picture, as the renderer has them: stretched to the view, in the resolution that they are seen in.
public final class _PixelView: UIView {
    private let picture = _RendererThing()
    public convenience init(image: CGImage?) {
        self.init(frame: .zero)
        self.image = image
    }
    public var image: CGImage? { didSet { if image !== oldValue { setNeedsDisplay() } } }
    public var _smoothing = CGImage._Smoothing.medium { didSet { if _smoothing != oldValue { setNeedsDisplay() } } }
    /// How many times larger than its bounds it is seen, by what is done to it and to the views around.
    var magnification: CGFloat = 1 { didSet { if magnification != oldValue { setNeedsDisplay() } } }
    /// What the renderer has.
    private var shown: (image: CGImage, fit: CGImage._Fit?)?

    public override var _picture: UInt32? { picture.id }
    public override func _draw(at time: Double) {
        guard let image else {
            shown = nil
            UIDisplay._renderer?.drop(picture.id)
            return
        }
        guard let renderer = UIDisplay._renderer else { return }
        let scale = UIScreen.main.scale * magnification, fit = image._fit(CGSize(width: bounds.width * scale, height: bounds.height * scale), _smoothing)
        if !picture.isMissing(), let shown, shown.image === image, shown.fit == fit { return }
        shown = (image, fit)
        renderer.show(picture.id, image, fit)
    }
}
