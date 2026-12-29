import Foundation

/// The text of a control's label, for the part of the control that is touched, beside it.
func spokenText(of label: Any, depth: Int = 0) -> String? {
    if let text = label as? Text { return text.text }
    guard depth < 8 else { return nil }
    if let erased = label as? AnyView { return spokenText(of: erased.view, depth: depth + 1) }
    let parts: [Any] = (label as? any ManyViews)?.views ?? Mirror(reflecting: label).children.map(\.value)
    let inside = parts.compactMap { spokenText(of: $0, depth: depth + 1) }
    return inside.isEmpty ? nil : inside.joined(separator: ", ")
}

private enum LabelsVisibilityKey: EnvironmentKey { static let defaultValue = Visibility.automatic }
extension EnvironmentValues {
    public var labelsVisibility: Visibility { get { self[LabelsVisibilityKey.self] } set { self[LabelsVisibilityKey.self] = newValue } }
    var labelsAreHidden: Bool { labelsVisibility == .hidden }
}
extension View {
    /// Controls take only their own room; a screen reader still reads what they are called.
    nonisolated public func labelsHidden() -> some View { labelsVisibility(.hidden) }
    nonisolated public func labelsVisibility(_ visibility: Visibility) -> some View { environment(\.labelsVisibility, visibility) }
}

/// The view that an erased one holds.
func innermost(_ view: Any) -> Any {
    var view = view
    while true {
        if let erased = view as? AnyView { view = erased.view } else if let label = view as? any ErasedLabel { view = label.view } else { return view }
    }
}
/// What a style gets of a control's label.
protocol ErasedLabel { nonisolated var view: AnyView { get } }

/// A label that says more in a second text has that one below the first, smaller and paler.
struct TitleAndDetails<Label: View>: View {
    let label: Label
    var body: some View {
        if let views = (innermost(label) as? any ManyViews)?.views, views.count > 1 {
            VStack(alignment: .leading, spacing: 2) {
                AnyView(views[0])
                ForEach(1..<views.count, id: \.self) { AnyView(views[$0]) }.font(.subheadline).foregroundStyle(Color.secondary)
            }
        } else { label }
    }
}

/// A control at the end of its row and its label at the start, or only the control where labels are hidden.
struct LabeledControl<Label: View, Control: View>: View {
    let label: Label
    @ViewBuilder let control: () -> Control
    @Environment(\.labelsAreHidden) private var isAlone
    var body: some View { if isAlone { control() } else { HStack { TitleAndDetails(label: label); Spacer(); control() } } }
}

// MARK: Labeled content

@MainActor @preconcurrency public protocol LabeledContentStyle {
    associatedtype Body: View
    typealias Configuration = LabeledContentStyleConfiguration
    @ViewBuilder @MainActor @preconcurrency func makeBody(configuration: Configuration) -> Body
}
public struct LabeledContentStyleConfiguration {
    @MainActor @preconcurrency public struct Label: View, ErasedLabel { nonisolated let view: AnyView; public var body: some View { view } }
    @MainActor @preconcurrency public struct Content: View, ErasedLabel { nonisolated let view: AnyView; public var body: some View { view } }
    public let label: Label
    public let content: Content
}
public struct AutomaticLabeledContentStyle: LabeledContentStyle {
    nonisolated public init() {}
    public func makeBody(configuration: Configuration) -> some View { Row(configuration: configuration) }
    private struct Row: View {
        let configuration: Configuration
        @Environment(\.labelsAreHidden) private var isAlone
        var body: some View {
            if isAlone { configuration.content.foregroundStyle(Color.secondary) } else {
                HStack { configuration.label; Spacer(); configuration.content.foregroundStyle(Color.secondary) }
            }
        }
    }
}
extension LabeledContentStyle where Self == AutomaticLabeledContentStyle {
    @MainActor @preconcurrency public static var automatic: AutomaticLabeledContentStyle { AutomaticLabeledContentStyle() }
}
private enum LabeledContentStyleKey: StyleKey { typealias Style = any LabeledContentStyle; static var defaultValue: StyleChain<any LabeledContentStyle> { StyleChain(AutomaticLabeledContentStyle()) } }
extension EnvironmentValues { fileprivate var labeledContentStyle: StyleChain<any LabeledContentStyle> { self[LabeledContentStyleKey.self] } }
extension View { nonisolated public func labeledContentStyle<S: LabeledContentStyle>(_ style: S) -> some View { styled(LabeledContentStyleKey.self, style) } }

public struct LabeledContent<Label, Content> {
    nonisolated(unsafe) let label: Label
    nonisolated(unsafe) let content: Content
    @Environment(\.labeledContentStyle) private var style
}
extension LabeledContent: View where Label: View, Content: View {
    nonisolated public init(@ViewBuilder content: () -> Content, @ViewBuilder label: () -> Label) {
        self.label = label()
        self.content = content()
    }
    @MainActor @preconcurrency public var body: some View { styled(style.style) }
    private func styled<S: LabeledContentStyle>(_ style: S) -> AnyView {
        let configuration = LabeledContentStyleConfiguration(label: .init(view: AnyView(TitleAndDetails(label: label))), content: .init(view: AnyView(content.inside(LabeledContentStyleKey.self, self.style))))
        return AnyView(StyledControl.erased(style) { $0.makeBody(configuration: configuration) }.outside(LabeledContentStyleKey.self))
    }
}
extension LabeledContent where Label == Text, Content: View {
    nonisolated public init(_ titleKey: LocalizedStringKey, @ViewBuilder content: () -> Content) { self.init(content: content) { Text(titleKey) } }
    @_disfavoredOverload
    nonisolated public init<S: StringProtocol>(_ title: S, @ViewBuilder content: () -> Content) { self.init(content: content) { Text(title) } }
}
extension LabeledContent where Label == Text, Content == Text {
    nonisolated public init<S: StringProtocol>(_ titleKey: LocalizedStringKey, value: S) { self.init { Text(value) } label: { Text(titleKey) } }
    @_disfavoredOverload
    nonisolated public init<S1: StringProtocol, S2: StringProtocol>(_ title: S1, value: S2) { self.init { Text(value) } label: { Text(title) } }
    nonisolated public init<F: FormatStyle>(_ titleKey: LocalizedStringKey, value: F.FormatInput, format: F) where F.FormatInput: Equatable, F.FormatOutput == String {
        self.init { Text(value, format: format) } label: { Text(titleKey) }
    }
    @_disfavoredOverload
    nonisolated public init<S: StringProtocol, F: FormatStyle>(_ title: S, value: F.FormatInput, format: F) where F.FormatInput: Equatable, F.FormatOutput == String {
        self.init { Text(value, format: format) } label: { Text(title) }
    }
}
extension LabeledContent where Label == LabeledContentStyleConfiguration.Label, Content == LabeledContentStyleConfiguration.Content {
    nonisolated public init(_ configuration: LabeledContentStyleConfiguration) { (label, content) = (configuration.label, configuration.content) }
}
