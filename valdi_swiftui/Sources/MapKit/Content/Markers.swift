import CoreLocation
import SwiftUI

/// A balloon that points at a place.
@MainActor @preconcurrency public struct Marker<Label: View>: MapContent {
    nonisolated(unsafe) private let place: MapPlace
    public var body: Never { fatalError() }
    public func _collect(into items: _MapCollector) { items.add(.place(place)) }

    /// A label has its icon in the balloon and its title below.
    nonisolated public init(coordinate: CLLocationCoordinate2D, @ViewBuilder label: () -> Label) {
        let label = label(), hasIcon = Label.self is any IconLabel.Type
        place = MapPlace(coordinate: coordinate, anchor: .bottom, isMarker: true, content: hasIcon ? AnyView(label.labelStyle(.iconOnly)) : nil, title: AnyView(label.labelStyle(.titleOnly)))
    }
    nonisolated public init<S: StringProtocol>(_ title: S, coordinate: CLLocationCoordinate2D) where Label == Text { self.init(coordinate: coordinate) { Text(title) } }
    nonisolated public init(_ titleKey: LocalizedStringKey, coordinate: CLLocationCoordinate2D) where Label == Text { self.init(coordinate: coordinate) { Text(titleKey) } }
    nonisolated public init(_ titleResource: LocalizedStringResource, coordinate: CLLocationCoordinate2D) where Label == Text { self.init(coordinate: coordinate) { Text(titleResource) } }
    nonisolated public init<S: StringProtocol>(_ title: S, image: String, coordinate: CLLocationCoordinate2D) where Label == SwiftUI.Label<Text, Image> {
        self.init(coordinate: coordinate) { SwiftUI.Label(title, image: image) }
    }
    nonisolated public init(_ titleKey: LocalizedStringKey, image: String, coordinate: CLLocationCoordinate2D) where Label == SwiftUI.Label<Text, Image> {
        self.init(coordinate: coordinate) { SwiftUI.Label(titleKey, image: image) }
    }
    nonisolated public init(_ titleResource: LocalizedStringResource, image: String, coordinate: CLLocationCoordinate2D) where Label == SwiftUI.Label<Text, Image> {
        self.init(coordinate: coordinate) { SwiftUI.Label { Text(titleResource) } icon: { Image(image) } }
    }
    nonisolated public init<S: StringProtocol>(_ title: S, systemImage: String, coordinate: CLLocationCoordinate2D) where Label == SwiftUI.Label<Text, Image> {
        self.init(coordinate: coordinate) { SwiftUI.Label(title, systemImage: systemImage) }
    }
    nonisolated public init(_ titleKey: LocalizedStringKey, systemImage: String, coordinate: CLLocationCoordinate2D) where Label == SwiftUI.Label<Text, Image> {
        self.init(coordinate: coordinate) { SwiftUI.Label(titleKey, systemImage: systemImage) }
    }
    nonisolated public init(_ titleResource: LocalizedStringResource, systemImage: String, coordinate: CLLocationCoordinate2D) where Label == SwiftUI.Label<Text, Image> {
        self.init(coordinate: coordinate) { SwiftUI.Label { Text(titleResource) } icon: { Image(systemName: systemImage) } }
    }
    /// A few letters in the balloon.
    nonisolated public init<S: StringProtocol>(_ title: S, monogram: Text, coordinate: CLLocationCoordinate2D) where Label == SwiftUI.Label<Text, Text> {
        self.init(coordinate: coordinate) { SwiftUI.Label { Text(title) } icon: { monogram } }
    }
    nonisolated public init(_ titleKey: LocalizedStringKey, monogram: Text, coordinate: CLLocationCoordinate2D) where Label == SwiftUI.Label<Text, Text> {
        self.init(coordinate: coordinate) { SwiftUI.Label { Text(titleKey) } icon: { monogram } }
    }
    nonisolated public init(_ titleResource: LocalizedStringResource, monogram: Text, coordinate: CLLocationCoordinate2D) where Label == SwiftUI.Label<Text, Text> {
        self.init(coordinate: coordinate) { SwiftUI.Label { Text(titleResource) } icon: { monogram } }
    }
    nonisolated public init(item: MKMapItem) where Label == Text { self.init(item.name ?? "", coordinate: item.location.coordinate) }
}
/// Labels that have an icon beside their title.
private protocol IconLabel {}
extension SwiftUI.Label: IconLabel {}
extension ModifiedContent: IconLabel where Content: IconLabel {}

/// A view of the app's at a place.
@MainActor @preconcurrency public struct Annotation<Label: View, Content: View>: MapContent {
    nonisolated(unsafe) private let place: MapPlace
    public var body: Never { fatalError() }
    public func _collect(into items: _MapCollector) { items.add(.place(place)) }

    /// The anchor of the view is at the place. The label stands below the view.
    nonisolated public init(coordinate: CLLocationCoordinate2D, anchor: UnitPoint = .center, @ViewBuilder content: () -> Content, @ViewBuilder label: () -> Label) {
        place = MapPlace(coordinate: coordinate, anchor: anchor, isMarker: false, content: AnyView(content()), title: AnyView(label()), isNamed: Label.self != EmptyView.self)
    }
    nonisolated public init<S: StringProtocol>(_ title: S, coordinate: CLLocationCoordinate2D, anchor: UnitPoint = .center, @ViewBuilder content: () -> Content) where Label == Text {
        self.init(coordinate: coordinate, anchor: anchor, content: content) { Text(title) }
    }
    nonisolated public init(_ titleKey: LocalizedStringKey, coordinate: CLLocationCoordinate2D, anchor: UnitPoint = .center, @ViewBuilder content: () -> Content) where Label == Text {
        self.init(coordinate: coordinate, anchor: anchor, content: content) { Text(titleKey) }
    }
    nonisolated public init(_ titleResource: LocalizedStringResource, coordinate: CLLocationCoordinate2D, anchor: UnitPoint = .center, @ViewBuilder content: () -> Content) where Label == Text {
        self.init(coordinate: coordinate, anchor: anchor, content: content) { Text(titleResource) }
    }
}

/// Where the user is, as far as the browser says.
public struct UserLocation {
    public let heading: CLHeading?
    public let location: CLLocation?
}
/// Shows where the user is, once they have allowed the app to know it. The map does not ask them; the app does, by a `CLLocationManager`.
@MainActor @preconcurrency public struct UserAnnotation<Content: View>: MapContent {
    nonisolated(unsafe) private let place: MapUserPlace
    public var body: Never { fatalError() }
    public func _collect(into items: _MapCollector) { items.add(.user(place)) }

    nonisolated public init() where Content == DefaultUserAnnotationContent { place = MapUserPlace(anchor: .center, content: nil) }
    nonisolated public init(anchor: UnitPoint = .center) where Content == EmptyView { place = MapUserPlace(anchor: anchor, content: nil) }
    nonisolated public init(anchor: UnitPoint = .center, @ViewBuilder content: @escaping (UserLocation) -> Content) { place = MapUserPlace(anchor: anchor) { AnyView(content($0)) } }
    nonisolated public init(anchor: UnitPoint = .center, @ViewBuilder content: @escaping () -> Content) { place = MapUserPlace(anchor: anchor) { _ in AnyView(content()) } }
}
@MainActor @preconcurrency public struct DefaultUserAnnotationContent: View {
    public var body: some View { UserDot(isPrecise: true) }
}
