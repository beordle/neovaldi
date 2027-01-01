import Foundation
import HostServices

extension View {
    /// A finger that comes from one of these edges is the app's: the browser does not take it to go back to the page before.
    nonisolated public func defersSystemGestures(on edges: Edge.Set) -> some View { modifier(DeferredEdges(edges: edges)) }

    /// What the app would like to be done with what the system shows over it. No browser asks: as Apple says of it, the system may not be able to honor it.
    nonisolated public func persistentSystemOverlays(_ visibility: Visibility) -> some View { self }
}
extension Scene {
    nonisolated public func persistentSystemOverlays(_ preferredVisibility: Visibility) -> some Scene { self }
}
private struct DeferredEdges: ViewModifier {
    let edges: Edge.Set
    @Environment(\.layoutDirection) private var direction
    @State private var held: HostCall?
    @State private var isThere = false
    private var sides: [String] {
        let isMirrored = direction == .rightToLeft
        return [(Edge.Set.top, "top"), (.bottom, "bottom"), (.leading, isMirrored ? "right" : "left"), (.trailing, isMirrored ? "left" : "right")].filter { edges.contains($0.0) }.map(\.1)
    }
    private func hold() {
        // The one before may be remembered for a while.
        held?.cancel()
        held = isThere && !sides.isEmpty ? HostServices.call("edges.hold", ["sides": sides]) { _ in } : nil
    }
    func body(content: Content) -> some View {
        content.onAppear { isThere = true; hold() }.onDisappear { isThere = false; hold() }.onChange(of: sides) { hold() }
    }
}

// MARK: Apple Pencil

// Nothing tells a browser that a pencil was tapped twice or squeezed: here none ever is, as on a device whose pencil knows neither. The actions wait for that.

public struct PencilHoverPose: Equatable, Hashable {
    public let location: CGPoint
    public let anchor: UnitPoint
    public let zDistance: CGFloat
    public let altitude: Angle
    public let azimuth: Angle
    public let roll: Angle
}
public struct PencilDoubleTapGestureValue: Equatable, Hashable { public let hoverPose: PencilHoverPose? }
public struct PencilSqueezeGestureValue: Equatable, Hashable { public let hoverPose: PencilHoverPose? }
@frozen public enum PencilSqueezeGesturePhase: Equatable { case active(PencilSqueezeGestureValue), ended(PencilSqueezeGestureValue), failed }
/// What the user would have such a gesture do.
public struct PencilPreferredAction: Equatable, Hashable {
    private let name: String
    public static let ignore = Self(name: "ignore"), switchEraser = Self(name: "switchEraser"), switchPrevious = Self(name: "switchPrevious"), showColorPalette = Self(name: "showColorPalette")
    public static let showInkAttributes = Self(name: "showInkAttributes"), showContextualPalette = Self(name: "showContextualPalette"), runSystemShortcut = Self(name: "runSystemShortcut")
}
extension View {
    nonisolated public func onPencilDoubleTap(perform action: @escaping (PencilDoubleTapGestureValue) -> Void) -> some View { self }
    nonisolated public func onPencilSqueeze(perform action: @escaping (PencilSqueezeGesturePhase) -> Void) -> some View { self }
}
extension EnvironmentValues {
    /// Of a user who has not set anything.
    public var preferredPencilDoubleTapAction: PencilPreferredAction { .switchEraser }
    public var preferredPencilSqueezeAction: PencilPreferredAction { .showContextualPalette }
}
