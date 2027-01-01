import CoreGraphics

/// What an image view shows, and how.
public struct _Showing: Equatable {
    public var image: UIImage, mode: UIView.ContentMode
    /// Of what is drawn in the color of what is around, and what the view says of its symbols where they say nothing themselves.
    public var tint: UIColor, symbol: UIImage.SymbolConfiguration?
    /// Shown without a word that it is another: a picture of a film.
    public static func == (a: _Showing, b: _Showing) -> Bool { a.image === b.image && a.mode == b.mode && a.tint == b.tint && a.symbol == b.symbol }
    /// The image as the view has it.
    public var configured: UIImage {
        guard let symbol, let own = image.symbolConfiguration else { return image }
        return image.withConfiguration(symbol.applying(own))
    }
}

/// Shows a picture, or one after another.
open class UIImageView: UIView {
    public override init(frame: CGRect) {
        super.init(frame: frame)
        isUserInteractionEnabled = false
        accessibilityTraits = .image
    }
    public convenience init(image: UIImage?) { self.init(image: image, highlightedImage: nil) }
    public convenience init(image: UIImage?, highlightedImage: UIImage?) {
        self.init(frame: CGRect(origin: .zero, size: image?.size ?? highlightedImage?.size ?? .zero))
        (self.image, self.highlightedImage) = (image, highlightedImage)
    }
    open var image: UIImage? { didSet { if image !== oldValue { changed() } } }
    open var highlightedImage: UIImage? { didSet { if highlightedImage !== oldValue { changed() } } }
    open var isHighlighted = false { didSet { if isHighlighted != oldValue { changed() } } }
    open var preferredSymbolConfiguration: UIImage.SymbolConfiguration? { didSet { if preferredSymbolConfiguration != oldValue { changed() } } }
    private var size: CGSize?
    private func changed() {
        let size = showing?.configured.size
        if size != self.size {
            self.size = size
            invalidateIntrinsicContentSize()
        }
        // One that moves by itself does so at once.
        if film?.images != nil, !hasFilm { hasFilm = true; startAnimating() } else if film?.images == nil { hasFilm = false }
        _changed()
    }
    open override func tintColorDidChange() { _changed() }

    // MARK: A film

    open var animationImages: [UIImage]? { didSet { if animationImages != oldValue { changed() } } }
    open var highlightedAnimationImages: [UIImage]? { didSet { if highlightedAnimationImages != oldValue { changed() } } }
    /// Of one time through all of them. 0 for a thirtieth of a second for each.
    open var animationDuration: TimeInterval = 0
    /// 0 for no end.
    open var animationRepeatCount = 0
    /// Whether its picture is one that moves by itself.
    private var hasFilm = false
    private var film: UIImage? { (isHighlighted ? highlightedImage : nil) ?? image }
    private var pictures: [UIImage] { (isHighlighted ? highlightedAnimationImages : nil) ?? animationImages ?? film?.images ?? [] }
    private var length: Double { animationImages == nil && highlightedAnimationImages == nil ? film?.duration ?? 0 : animationDuration > 0 ? animationDuration : Double(pictures.count) / 30 }
    /// When it began, once a frame was shown since, and which picture it is at.
    private var start: Double?, index = 0
    open private(set) var isAnimating = false
    open func startAnimating() {
        guard !pictures.isEmpty else { return }
        (isAnimating, start, index) = (true, nil, 0)
        _changed()
        UIDisplay._request()
    }
    open func stopAnimating() {
        guard isAnimating else { return }
        isAnimating = false
        _changed()
    }
    open override func _display(at time: Double) {
        super._display(at: time)
        guard isAnimating, !isHidden, length > 0, !pictures.isEmpty else { return }
        let start = start ?? time, times = (time - start) / length
        self.start = start
        if animationRepeatCount > 0, times >= Double(animationRepeatCount) { return stopAnimating() }
        let next = min(Int((times - times.rounded(.down)) * Double(pictures.count)), pictures.count - 1)
        if next != index { index = next; _changed() }
        UIDisplay._request()
    }

    // MARK: Place

    private var showing: _Showing? {
        let shown = isAnimating && pictures.indices.contains(index) ? pictures[index] : film
        return shown.map { _Showing(image: $0, mode: contentMode, tint: tintColor, symbol: preferredSymbolConfiguration) }
    }
    open override func _contents() -> (contents: _ViewContents, place: CGRect)? { showing.map { (.picture($0), bounds) } }
    open override var intrinsicContentSize: CGSize { film == nil && pictures.isEmpty ? super.intrinsicContentSize : showing?.configured.size ?? .zero }
    open override func sizeThatFits(_ size: CGSize) -> CGSize { showing?.configured.size ?? size }
}
