import Foundation

/// The kinds of maps that there are here: what is drawn from map data. Pictures from above are none of them.
public enum MKMapType: UInt, Sendable { case standard = 0, mutedStandard = 5 }
public enum MKFeatureVisibility: Int, Sendable { case adaptive = 0, hidden, visible }
public enum MKUserTrackingMode: Int, Sendable { case none = 0, follow, followWithHeading }

open class MKMapConfiguration: NSObject, @unchecked Sendable {
    public enum ElevationStyle: Int, Sendable { case flat = 0, realistic }
    open var elevationStyle = ElevationStyle.flat
    override init() { super.init() }
}
open class MKStandardMapConfiguration: MKMapConfiguration, @unchecked Sendable {
    public enum EmphasisStyle: Int, Sendable { case `default` = 0, muted }
    open var emphasisStyle = EmphasisStyle.default
    open var pointOfInterestFilter: MKPointOfInterestFilter?
    public override init() { super.init() }
    public convenience init(elevationStyle: MKMapConfiguration.ElevationStyle) { self.init(elevationStyle: elevationStyle, emphasisStyle: .default) }
    public convenience init(emphasisStyle: MKStandardMapConfiguration.EmphasisStyle) { self.init(elevationStyle: .flat, emphasisStyle: emphasisStyle) }
    public convenience init(elevationStyle: MKMapConfiguration.ElevationStyle, emphasisStyle: MKStandardMapConfiguration.EmphasisStyle) {
        self.init()
        (self.elevationStyle, self.emphasisStyle) = (elevationStyle, emphasisStyle)
    }
    func style(hasHighBuildings: Bool) -> MapStyle {
        .standard(elevation: hasHighBuildings || elevationStyle == .realistic ? .realistic : .flat, emphasis: emphasisStyle == .muted ? .muted : .automatic, pointsOfInterest: pointOfInterestFilter?.categories ?? .all)
    }
}
