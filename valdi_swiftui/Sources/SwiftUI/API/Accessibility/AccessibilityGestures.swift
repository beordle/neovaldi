import Foundation

/// What a zoom gesture does to a view, made with a screen reader.
public struct AccessibilityZoomGestureAction {
    @frozen public enum Direction: Hashable, Sendable { case zoomIn, zoomOut }
    public let direction: Direction
    /// Where it is pressed: in the view, and in the window.
    public let location: UnitPoint
    public let point: CGPoint
}
/// How fingers get to a view that hears them itself, while a screen reader takes those on anything else.
public struct AccessibilityDirectTouchOptions: OptionSet, Sendable {
    public let rawValue: UInt
    public init(rawValue: UInt) { self.rawValue = rawValue }
    /// Only once the user has pressed it.
    public static let requiresActivation = AccessibilityDirectTouchOptions(rawValue: 1)
    /// Nothing is announced meanwhile: the view is heard itself.
    public static let silentOnTouch = AccessibilityDirectTouchOptions(rawValue: 2)
}

// Each of these is there twice: on any view, and on one of which something was said already.
extension View {
    /// Has it made larger or smaller by a screen reader, or by the plus and minus keys.
    nonisolated public func accessibilityZoomAction(_ handler: @escaping (AccessibilityZoomGestureAction) -> Void) -> ModifiedContent<Self, AccessibilityAttachmentModifier> { saying(.zooms(.init(call: handler))) }
    /// Has it scrolled towards an edge by a screen reader, or by the keys that go through pages.
    nonisolated public func accessibilityScrollAction(_ handler: @escaping (Edge) -> Void) -> ModifiedContent<Self, AccessibilityAttachmentModifier> { saying(.scrolls(.init(call: handler))) }
    nonisolated public func accessibilityDirectTouch(_ isDirectTouchArea: Bool = true, options: AccessibilityDirectTouchOptions = []) -> ModifiedContent<Self, AccessibilityAttachmentModifier> { saying(.directTouch(isDirectTouchArea ? options : nil)) }
    nonisolated public func accessibilityTextContentType(_ value: AccessibilityTextContentType) -> ModifiedContent<Self, AccessibilityAttachmentModifier> { saying(.contentType(value)) }
    /// What is read out as the user scrolls in the view, each time that it is another.
    nonisolated public func accessibilityScrollStatus(_ status: Text, isEnabled: Bool = true) -> ModifiedContent<Self, AccessibilityAttachmentModifier> { saying(.status(status), isEnabled) }
    nonisolated public func accessibilityScrollStatus(_ statusKey: LocalizedStringKey, isEnabled: Bool = true) -> ModifiedContent<Self, AccessibilityAttachmentModifier> { accessibilityScrollStatus(Text(statusKey), isEnabled: isEnabled) }
    @_disfavoredOverload
    nonisolated public func accessibilityScrollStatus(_ status: LocalizedStringResource, isEnabled: Bool = true) -> ModifiedContent<Self, AccessibilityAttachmentModifier> { accessibilityScrollStatus(Text(status), isEnabled: isEnabled) }
    @_disfavoredOverload
    nonisolated public func accessibilityScrollStatus(_ status: some StringProtocol, isEnabled: Bool = true) -> ModifiedContent<Self, AccessibilityAttachmentModifier> { accessibilityScrollStatus(Text(status), isEnabled: isEnabled) }
    /// Where it is lifted without a finger, and what that is called.
    nonisolated public func accessibilityDragPoint(_ point: UnitPoint, description: Text) -> ModifiedContent<Self, AccessibilityAttachmentModifier> { saying(.dragPoint(point, description)) }
    nonisolated public func accessibilityDragPoint(_ point: UnitPoint, description: Text, isEnabled: Bool) -> ModifiedContent<Self, AccessibilityAttachmentModifier> { saying(.dragPoint(point, description), isEnabled) }
    nonisolated public func accessibilityDragPoint(_ point: UnitPoint, description: LocalizedStringKey) -> ModifiedContent<Self, AccessibilityAttachmentModifier> { accessibilityDragPoint(point, description: Text(description)) }
    nonisolated public func accessibilityDragPoint(_ point: UnitPoint, description: LocalizedStringKey, isEnabled: Bool) -> ModifiedContent<Self, AccessibilityAttachmentModifier> { accessibilityDragPoint(point, description: Text(description), isEnabled: isEnabled) }
    @_disfavoredOverload
    nonisolated public func accessibilityDragPoint(_ point: UnitPoint, description: LocalizedStringResource) -> ModifiedContent<Self, AccessibilityAttachmentModifier> { accessibilityDragPoint(point, description: Text(description)) }
    @_disfavoredOverload
    nonisolated public func accessibilityDragPoint(_ point: UnitPoint, description: LocalizedStringResource, isEnabled: Bool) -> ModifiedContent<Self, AccessibilityAttachmentModifier> { accessibilityDragPoint(point, description: Text(description), isEnabled: isEnabled) }
    @_disfavoredOverload
    nonisolated public func accessibilityDragPoint<S: StringProtocol>(_ point: UnitPoint, description: S) -> ModifiedContent<Self, AccessibilityAttachmentModifier> { accessibilityDragPoint(point, description: Text(description)) }
    @_disfavoredOverload
    nonisolated public func accessibilityDragPoint<S: StringProtocol>(_ point: UnitPoint, description: S, isEnabled: Bool) -> ModifiedContent<Self, AccessibilityAttachmentModifier> { accessibilityDragPoint(point, description: Text(description), isEnabled: isEnabled) }
    /// Where something is let go of on it without a finger, and what that is called.
    nonisolated public func accessibilityDropPoint(_ point: UnitPoint, description: Text) -> ModifiedContent<Self, AccessibilityAttachmentModifier> { saying(.dropPoint(point, description)) }
    nonisolated public func accessibilityDropPoint(_ point: UnitPoint, description: Text, isEnabled: Bool) -> ModifiedContent<Self, AccessibilityAttachmentModifier> { saying(.dropPoint(point, description), isEnabled) }
    nonisolated public func accessibilityDropPoint(_ point: UnitPoint, description: LocalizedStringKey) -> ModifiedContent<Self, AccessibilityAttachmentModifier> { accessibilityDropPoint(point, description: Text(description)) }
    nonisolated public func accessibilityDropPoint(_ point: UnitPoint, description: LocalizedStringKey, isEnabled: Bool) -> ModifiedContent<Self, AccessibilityAttachmentModifier> { accessibilityDropPoint(point, description: Text(description), isEnabled: isEnabled) }
    @_disfavoredOverload
    nonisolated public func accessibilityDropPoint(_ point: UnitPoint, description: LocalizedStringResource) -> ModifiedContent<Self, AccessibilityAttachmentModifier> { accessibilityDropPoint(point, description: Text(description)) }
    @_disfavoredOverload
    nonisolated public func accessibilityDropPoint(_ point: UnitPoint, description: LocalizedStringResource, isEnabled: Bool) -> ModifiedContent<Self, AccessibilityAttachmentModifier> { accessibilityDropPoint(point, description: Text(description), isEnabled: isEnabled) }
    @_disfavoredOverload
    nonisolated public func accessibilityDropPoint<S: StringProtocol>(_ point: UnitPoint, description: S) -> ModifiedContent<Self, AccessibilityAttachmentModifier> { accessibilityDropPoint(point, description: Text(description)) }
    @_disfavoredOverload
    nonisolated public func accessibilityDropPoint<S: StringProtocol>(_ point: UnitPoint, description: S, isEnabled: Bool) -> ModifiedContent<Self, AccessibilityAttachmentModifier> { accessibilityDropPoint(point, description: Text(description), isEnabled: isEnabled) }
}
extension ModifiedContent where Modifier == AccessibilityAttachmentModifier {
    /// Has it made larger or smaller by a screen reader, or by the plus and minus keys.
    nonisolated public func accessibilityZoomAction(_ handler: @escaping (AccessibilityZoomGestureAction) -> Void) -> ModifiedContent<Content, Modifier> { saying(.zooms(.init(call: handler))) }
    /// Has it scrolled towards an edge by a screen reader, or by the keys that go through pages.
    nonisolated public func accessibilityScrollAction(_ handler: @escaping (Edge) -> Void) -> ModifiedContent<Content, Modifier> { saying(.scrolls(.init(call: handler))) }
    nonisolated public func accessibilityDirectTouch(_ isDirectTouchArea: Bool = true, options: AccessibilityDirectTouchOptions = []) -> ModifiedContent<Content, Modifier> { saying(.directTouch(isDirectTouchArea ? options : nil)) }
    nonisolated public func accessibilityTextContentType(_ value: AccessibilityTextContentType) -> ModifiedContent<Content, Modifier> { saying(.contentType(value)) }
    /// What is read out as the user scrolls in the view, each time that it is another.
    nonisolated public func accessibilityScrollStatus(_ status: Text, isEnabled: Bool = true) -> ModifiedContent<Content, Modifier> { saying(.status(status), isEnabled) }
    nonisolated public func accessibilityScrollStatus(_ statusKey: LocalizedStringKey, isEnabled: Bool = true) -> ModifiedContent<Content, Modifier> { accessibilityScrollStatus(Text(statusKey), isEnabled: isEnabled) }
    @_disfavoredOverload
    nonisolated public func accessibilityScrollStatus(_ status: LocalizedStringResource, isEnabled: Bool = true) -> ModifiedContent<Content, Modifier> { accessibilityScrollStatus(Text(status), isEnabled: isEnabled) }
    @_disfavoredOverload
    nonisolated public func accessibilityScrollStatus(_ status: some StringProtocol, isEnabled: Bool = true) -> ModifiedContent<Content, Modifier> { accessibilityScrollStatus(Text(status), isEnabled: isEnabled) }
    /// Where it is lifted without a finger, and what that is called.
    nonisolated public func accessibilityDragPoint(_ point: UnitPoint, description: Text) -> ModifiedContent<Content, Modifier> { saying(.dragPoint(point, description)) }
    nonisolated public func accessibilityDragPoint(_ point: UnitPoint, description: Text, isEnabled: Bool) -> ModifiedContent<Content, Modifier> { saying(.dragPoint(point, description), isEnabled) }
    nonisolated public func accessibilityDragPoint(_ point: UnitPoint, description: LocalizedStringKey) -> ModifiedContent<Content, Modifier> { accessibilityDragPoint(point, description: Text(description)) }
    nonisolated public func accessibilityDragPoint(_ point: UnitPoint, description: LocalizedStringKey, isEnabled: Bool) -> ModifiedContent<Content, Modifier> { accessibilityDragPoint(point, description: Text(description), isEnabled: isEnabled) }
    @_disfavoredOverload
    nonisolated public func accessibilityDragPoint(_ point: UnitPoint, description: LocalizedStringResource) -> ModifiedContent<Content, Modifier> { accessibilityDragPoint(point, description: Text(description)) }
    @_disfavoredOverload
    nonisolated public func accessibilityDragPoint(_ point: UnitPoint, description: LocalizedStringResource, isEnabled: Bool) -> ModifiedContent<Content, Modifier> { accessibilityDragPoint(point, description: Text(description), isEnabled: isEnabled) }
    @_disfavoredOverload
    nonisolated public func accessibilityDragPoint<S: StringProtocol>(_ point: UnitPoint, description: S) -> ModifiedContent<Content, Modifier> { accessibilityDragPoint(point, description: Text(description)) }
    @_disfavoredOverload
    nonisolated public func accessibilityDragPoint<S: StringProtocol>(_ point: UnitPoint, description: S, isEnabled: Bool) -> ModifiedContent<Content, Modifier> { accessibilityDragPoint(point, description: Text(description), isEnabled: isEnabled) }
    /// Where something is let go of on it without a finger, and what that is called.
    nonisolated public func accessibilityDropPoint(_ point: UnitPoint, description: Text) -> ModifiedContent<Content, Modifier> { saying(.dropPoint(point, description)) }
    nonisolated public func accessibilityDropPoint(_ point: UnitPoint, description: Text, isEnabled: Bool) -> ModifiedContent<Content, Modifier> { saying(.dropPoint(point, description), isEnabled) }
    nonisolated public func accessibilityDropPoint(_ point: UnitPoint, description: LocalizedStringKey) -> ModifiedContent<Content, Modifier> { accessibilityDropPoint(point, description: Text(description)) }
    nonisolated public func accessibilityDropPoint(_ point: UnitPoint, description: LocalizedStringKey, isEnabled: Bool) -> ModifiedContent<Content, Modifier> { accessibilityDropPoint(point, description: Text(description), isEnabled: isEnabled) }
    @_disfavoredOverload
    nonisolated public func accessibilityDropPoint(_ point: UnitPoint, description: LocalizedStringResource) -> ModifiedContent<Content, Modifier> { accessibilityDropPoint(point, description: Text(description)) }
    @_disfavoredOverload
    nonisolated public func accessibilityDropPoint(_ point: UnitPoint, description: LocalizedStringResource, isEnabled: Bool) -> ModifiedContent<Content, Modifier> { accessibilityDropPoint(point, description: Text(description), isEnabled: isEnabled) }
    @_disfavoredOverload
    nonisolated public func accessibilityDropPoint<S: StringProtocol>(_ point: UnitPoint, description: S) -> ModifiedContent<Content, Modifier> { accessibilityDropPoint(point, description: Text(description)) }
    @_disfavoredOverload
    nonisolated public func accessibilityDropPoint<S: StringProtocol>(_ point: UnitPoint, description: S, isEnabled: Bool) -> ModifiedContent<Content, Modifier> { accessibilityDropPoint(point, description: Text(description), isEnabled: isEnabled) }
}
