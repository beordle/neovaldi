import CoreLocation
import SwiftUI
import UIKit

/// The user on the map.
open class MKUserLocation: NSObject, MKAnnotation, @unchecked Sendable {
    public internal(set) var location: CLLocation?
    public internal(set) var heading: CLHeading?
    public internal(set) var isUpdating = false
    open var title: String?
    open var subtitle: String?
    open var coordinate: CLLocationCoordinate2D { location?.coordinate ?? kCLLocationCoordinate2DInvalid }
}

/// What an `MKMapView` shows for an annotation: a picture, or whatever views are in it.
@preconcurrency @MainActor open class MKAnnotationView: UIView {
    public init(annotation: (any MKAnnotation)?, reuseIdentifier: String?) {
        (self.annotation, self.reuseIdentifier) = (annotation, reuseIdentifier)
        super.init(frame: .zero)
    }
    open var annotation: (any MKAnnotation)?
    public let reuseIdentifier: String?
    open var image: UIImage? {
        didSet {
            picture.image = image
            if picture.superview == nil, image != nil { insertSubview(picture, at: 0) }
            picture.frame = CGRect(origin: .zero, size: image?.size ?? .zero)
            frame.size = image?.size ?? .zero
            redraw()
        }
    }
    /// Of whatever size the app makes it, its middle is what stands at the place.
    open override var bounds: CGRect { didSet { if bounds.size != oldValue.size { redraw() } } }
    open override var isHidden: Bool { didSet { if isHidden != oldValue { redraw() } } }
    open override var alpha: CGFloat { didSet { if alpha != oldValue { redraw() } } }
    private let picture = UIImageView(image: nil)
    /// Where the middle of the view is, from the place that it stands for.
    open var centerOffset = CGPoint.zero { didSet { redraw() } }
    open var calloutOffset = CGPoint.zero { didSet { redraw() } }
    open var isEnabled = true
    /// Whether the title appears over it once it is selected.
    open var canShowCallout = false { didSet { redraw() } }
    open var leftCalloutAccessoryView: UIView? { didSet { redraw() } }
    open var rightCalloutAccessoryView: UIView? { didSet { redraw() } }
    open var detailCalloutAccessoryView: UIView? { didSet { redraw() } }
    open var isSelected: Bool { get { isChosen } set { setSelected(newValue, animated: false) } }
    private var isChosen = false
    open func setSelected(_ selected: Bool, animated: Bool) { isChosen = selected }
    /// Before it is given out for another annotation.
    open func prepareForReuse() {}
    /// Before it is shown.
    open func prepareForDisplay() {}
    var redraw: () -> Void = {}

    /// As something that the map shows.
    func place(at coordinate: CLLocationCoordinate2D) -> MapPlace {
        let size = bounds.size, anchor = size.width > 0 && size.height > 0 ? UnitPoint(x: 0.5 - centerOffset.x / size.width, y: 0.5 - centerOffset.y / size.height) : .center
        return MapPlace(coordinate: coordinate, anchor: anchor, isMarker: false, content: AnyView(Shown(view: self).frame(width: size.width, height: size.height).overlay(alignment: .top) { callout }), title: AnyView(EmptyView()), isNamed: false)
    }
    struct Shown: UIViewRepresentable {
        let view: UIView
        /// How large the view is, the app says. What is laid out is around it.
        final class Room: UIView {
            override func layoutSubviews() { for view in subviews { view.frame.origin = .zero } }
        }
        func makeUIView(context: Context) -> Room {
            let room = Room()
            room.addSubview(view)
            return room
        }
        func updateUIView(_ room: Room, context: Context) {}
    }
    var hasCallout: Bool { canShowCallout && isSelected && annotation?.title?.isEmpty == false }
    @ViewBuilder fileprivate var callout: some View {
        if hasCallout, let title = annotation?.title {
            HStack(spacing: 8) {
                accessory(leftCalloutAccessoryView)
                VStack(alignment: .leading, spacing: 1) {
                    Text(verbatim: title).font(.subheadline.weight(.semibold))
                    if let detailCalloutAccessoryView { accessory(detailCalloutAccessoryView) } else if let subtitle = annotation?.subtitle, !subtitle.isEmpty { Text(verbatim: subtitle).font(.caption).foregroundStyle(.secondary) }
                }
                accessory(rightCalloutAccessoryView)
            }
            .padding(.horizontal, 12).padding(.vertical, 8).background(.regularMaterial, in: RoundedRectangle(cornerRadius: 12)).shadow(color: .black.opacity(0.2), radius: 6, y: 2)
            .fixedSize().alignmentGuide(.top) { $0[.bottom] + 6 }.offset(x: calloutOffset.x, y: calloutOffset.y)
        }
    }
    @ViewBuilder private func accessory(_ view: UIView?) -> some View { if let view { Shown(view: view).frame(width: view.bounds.width, height: view.bounds.height) } }
}

/// A balloon with a letter or a picture in it.
@preconcurrency @MainActor open class MKMarkerAnnotationView: MKAnnotationView {
    public override init(annotation: (any MKAnnotation)?, reuseIdentifier: String?) {
        super.init(annotation: annotation, reuseIdentifier: reuseIdentifier)
        frame.size = CGSize(width: 30, height: 38)
    }
    open var markerTintColor: UIColor? { didSet { redraw() } }
    open var glyphText: String? { didSet { redraw() } }
    open var glyphImage: UIImage? { didSet { redraw() } }
    open var selectedGlyphImage: UIImage? { didSet { redraw() } }
    open var glyphTintColor: UIColor? { didSet { redraw() } }
    open var titleVisibility = MKFeatureVisibility.adaptive { didSet { redraw() } }
    open var subtitleVisibility = MKFeatureVisibility.adaptive { didSet { redraw() } }

    override func place(at coordinate: CLLocationCoordinate2D) -> MapPlace {
        let title = annotation?.title ?? "", image = isSelected ? selectedGlyphImage ?? glyphImage : glyphImage
        var content: AnyView?
        // Of the two, the text is what is shown.
        if let glyphText { content = AnyView(Text(verbatim: glyphText)) } else if let image { content = AnyView(Image(uiImage: image).renderingMode(.template).resizable().scaledToFit()) }
        // The subtitle is there for the one that is selected, unless the app wants it always or it is in the callout.
        let subtitle = subtitleVisibility == .visible || subtitleVisibility == .adaptive && isSelected && !hasCallout ? annotation?.subtitle : nil
        var place = MapPlace(coordinate: coordinate, anchor: .bottom, isMarker: true, content: content, title: AnyView(Text(verbatim: title)), subtitle: subtitle, glyph: glyphTintColor.map { AnyShapeStyle(Color(uiColor: $0)) },
                        isNamed: !title.isEmpty && titleVisibility != .hidden)
        if hasCallout { place.callout = AnyView(callout) }
        place.opacity = alpha
        // The balloon is drawn, and what the app has put into the view lies over it.
        if !subviews.isEmpty { place.over = AnyView(Shown(view: self).frame(width: bounds.width, height: bounds.height)) }
        return place
    }
    var look: MapLook {
        var look = MapLook()
        look.tint = markerTintColor.map { AnyShapeStyle(Color(uiColor: $0)) }
        // The view has decided on it already.
        look.subtitles = .visible
        return look
    }
}
/// A pin, whose point is at the place.
@available(*, deprecated, renamed: "MKMarkerAnnotationView")
@preconcurrency @MainActor open class MKPinAnnotationView: MKAnnotationView {
    public override init(annotation: (any MKAnnotation)?, reuseIdentifier: String?) {
        super.init(annotation: annotation, reuseIdentifier: reuseIdentifier)
        frame.size = CGSize(width: 16, height: 33)
        centerOffset = CGPoint(x: 0, y: -16.5)
    }
    open class func redPinColor() -> UIColor { .red }
    open class func greenPinColor() -> UIColor { .green }
    open class func purplePinColor() -> UIColor { .purple }
    open var pinTintColor: UIColor! = .red { didSet { redraw() } }
    override func place(at coordinate: CLLocationCoordinate2D) -> MapPlace {
        var place = super.place(at: coordinate)
        place.content = AnyView(ZStack { PinShape(color: Color(uiColor: pinTintColor)); place.content })
        return place
    }
}
