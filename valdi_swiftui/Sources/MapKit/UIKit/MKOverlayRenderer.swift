import CoreLocation
import SwiftUI
import UIKit

/// How an overlay looks. The map draws it with the ground, so what a renderer can say of it are colors and lines.
@preconcurrency @MainActor open class MKOverlayRenderer: NSObject {
    public let overlay: any MKOverlay
    open var alpha: CGFloat = 1 { didSet { changed() } }
    public init(overlay: any MKOverlay) { self.overlay = overlay }
    var redraw: () -> Void = {}
    func changed() { redraw() }
    var look: MapLook? { nil }
}
@preconcurrency @MainActor open class MKOverlayPathRenderer: MKOverlayRenderer {
    open var fillColor: UIColor? { didSet { changed() } }
    open var strokeColor: UIColor? { didSet { changed() } }
    open var lineWidth: CGFloat = 0 { didSet { changed() } }
    open var lineJoin = CGLineJoin.round { didSet { changed() } }
    open var lineCap = CGLineCap.round { didSet { changed() } }
    open var miterLimit: CGFloat = 10 { didSet { changed() } }
    open var lineDashPhase: CGFloat = 0 { didSet { changed() } }
    open var lineDashPattern: [NSNumber]? { didSet { changed() } }
    override var look: MapLook? {
        var look = MapLook()
        look.foreground = fillColor.map { AnyShapeStyle(Color(uiColor: $0).opacity(Double(alpha))) }
        if let strokeColor {
            look.strokePaint = AnyShapeStyle(Color(uiColor: strokeColor).opacity(Double(alpha)))
            look.stroke = StrokeStyle(lineWidth: lineWidth > 0 ? lineWidth : 1, lineCap: lineCap, lineJoin: lineJoin, miterLimit: miterLimit, dash: (lineDashPattern ?? []).map { CGFloat($0.doubleValue) }, dashPhase: lineDashPhase)
        }
        return fillColor == nil && strokeColor == nil ? nil : look
    }
}
@preconcurrency @MainActor open class MKPolylineRenderer: MKOverlayPathRenderer {
    public init(polyline: MKPolyline) { super.init(overlay: polyline) }
    public override init(overlay: any MKOverlay) { super.init(overlay: overlay) }
    open var polyline: MKPolyline { overlay as! MKPolyline }
}
@preconcurrency @MainActor open class MKPolygonRenderer: MKOverlayPathRenderer {
    public init(polygon: MKPolygon) { super.init(overlay: polygon) }
    public override init(overlay: any MKOverlay) { super.init(overlay: overlay) }
    open var polygon: MKPolygon { overlay as! MKPolygon }
}
@preconcurrency @MainActor open class MKCircleRenderer: MKOverlayPathRenderer {
    public init(circle: MKCircle) { super.init(overlay: circle) }
    public override init(overlay: any MKOverlay) { super.init(overlay: overlay) }
    open var circle: MKCircle { overlay as! MKCircle }
}
@preconcurrency @MainActor open class MKMultiPolylineRenderer: MKOverlayPathRenderer {
    public init(multiPolyline: MKMultiPolyline) { super.init(overlay: multiPolyline) }
    public override init(overlay: any MKOverlay) { super.init(overlay: overlay) }
    open var multiPolyline: MKMultiPolyline { overlay as! MKMultiPolyline }
}
@preconcurrency @MainActor open class MKMultiPolygonRenderer: MKOverlayPathRenderer {
    public init(multiPolygon: MKMultiPolygon) { super.init(overlay: multiPolygon) }
    public override init(overlay: any MKOverlay) { super.init(overlay: overlay) }
    open var multiPolygon: MKMultiPolygon { overlay as! MKMultiPolygon }
}
extension MapOutline {
    /// Nil for an overlay of the app's own kind, whose outline nobody knows.
    init?(_ overlay: any MKOverlay) {
        switch overlay {
        case let line as MKPolyline: self = .lines([line.way])
        case let lines as MKMultiPolyline: self = .lines(lines.polylines.map(\.way))
        case let area as MKPolygon: self = .areas([area.rings])
        case let areas as MKMultiPolygon: self = .areas(areas.polygons.map(\.rings))
        case let circle as MKCircle: self = .circle(in: circle.boundingMapRect)
        default: return nil
        }
    }
}
