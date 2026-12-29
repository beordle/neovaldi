import CoreGraphics

/// Shows a picture, stretched to the view.
open class UIImageView: UIView {
    private let picture = _RendererThing()
    public init(image: UIImage?) {
        self.image = image
        super.init(frame: CGRect(origin: .zero, size: image?.size ?? .zero))
    }
    open var image: UIImage? { didSet { if image?.cgImage !== oldValue?.cgImage { setNeedsDisplay() } } }

    public override var _picture: UInt32? { picture.id }
    public override func _draw(at time: Double) {
        guard let image = image?.cgImage else {
            UIDisplay._renderer?.drop(picture.id)
            return
        }
        UIDisplay._renderer?.show(picture.id, image)
    }
}
