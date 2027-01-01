import SwiftUI

/// Whether a picker is a button that opens it, or stands in the view itself: as a grid, or in one row.
public struct PhotosPickerStyle: Equatable, Hashable, Sendable {
    private let name: String
    public static let presentation = Self(name: "presentation"), inline = Self(name: "inline"), compact = Self(name: "compact")
}
/// What a picker has beside the photos, and an app may leave out. Of these the one here has the buttons that end the selection: the page is given
/// photos without albums, nothing in them can be searched, and nobody looks into them.
public struct PHPickerCapabilities: OptionSet, Sendable {
    public let rawValue: UInt
    public init(rawValue: UInt) { self.rawValue = rawValue }
    public static var search: Self { Self(rawValue: 1) }
    public static var stagingArea: Self { Self(rawValue: 2) }
    public static var collectionNavigation: Self { Self(rawValue: 4) }
    public static var selectionActions: Self { Self(rawValue: 8) }
    public static var sensitivityAnalysisIntervention: Self { Self(rawValue: 16) }
}

private struct PickerLook { var style = PhotosPickerStyle.presentation, bar = Visibility.automatic, disabled: PHPickerCapabilities = [] }
private enum PickerLookKey: EnvironmentKey { static var defaultValue: PickerLook { PickerLook() } }
extension EnvironmentValues {
    private var pickerLook: PickerLook { get { self[PickerLookKey.self] } set { self[PickerLookKey.self] = newValue } }
    fileprivate(set) var photosPickerStyle: PhotosPickerStyle { get { pickerLook.style } set { pickerLook.style = newValue } }
    fileprivate(set) var disabledPickerCapabilities: PHPickerCapabilities { get { pickerLook.disabled } set { pickerLook.disabled = newValue } }
    /// Only the bar at the top is there: beside and below the photos is nothing.
    fileprivate(set) var pickerBar: Visibility { get { pickerLook.bar } set { pickerLook.bar = newValue } }
}
extension View {
    nonisolated public func photosPickerStyle(_ mode: PhotosPickerStyle) -> some View { environment(\.photosPickerStyle, mode) }
    /// Whether the bars at these edges are there.
    nonisolated public func photosPickerAccessoryVisibility(_ visibility: Visibility, edges: Edge.Set = .all) -> some View {
        transformEnvironment(\.pickerBar) { if edges.contains(.top) { $0 = visibility } }
    }
    nonisolated public func photosPickerDisabledCapabilities(_ disabledCapabilities: PHPickerCapabilities) -> some View { environment(\.disabledPickerCapabilities, disabledCapabilities) }
}

/// A picker that stays where it is. What the user chooses from the device is selected at once, as far as there is room.
struct InlinePicker: View {
    let picked: Picked, request: PickerRequest
    @State private var picking = Picking()
    var body: some View {
        let give = { (photos: [GivenPhoto]) in picked.set(photos.map { PhotosPickerItem($0, knowsLibrary: request.knowsLibrary) }) }
        PickerScreen(picking: picking).onChange(of: request, initial: true) { picking.stand(request, changed: give) }
    }
}
