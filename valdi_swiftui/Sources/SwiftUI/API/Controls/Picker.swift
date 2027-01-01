import Foundation

/// One of several values, chosen by the tag of its view.
public struct Picker<Label: View, SelectionValue: Hashable, Content: View>: View {
    private nonisolated(unsafe) let label: Label
    private nonisolated(unsafe) let content: Content
    /// Not the same everywhere, where it stands for several values that are not.
    private nonisolated(unsafe) let selection: [Binding<SelectionValue>]
    /// Shown for the chosen one, in place of its view.
    private let current: AnyView?
    @Environment(\.pickerStyle) private var style
    @Environment(\.isInForm) private var isInForm
    @Environment(\.isInMenu) private var isInMenu
    @Environment(\.isInMiddleOfBar) private var isInMiddleOfBar
    @Environment(\.labelsVisibility) private var labels

    nonisolated private init(_ selection: Binding<SelectionValue>, _ content: Content, _ label: Label, _ current: AnyView?) {
        (self.selection, self.content, self.label, self.current) = ([selection], content, label, current)
    }
    nonisolated private init<C: RandomAccessCollection>(sources: C, _ selection: KeyPath<C.Element, Binding<SelectionValue>>, _ content: Content, _ label: Label, _ current: AnyView?) {
        (self.selection, self.content, self.label, self.current) = (sources.map { $0[keyPath: selection] }, content, label, current)
    }

    private var choice: PickerChoice {
        let values = selection.map(\.wrappedValue), first = values.first
        return PickerChoice(selected: values.allSatisfy { $0 == first } ? first.map { plainTag(AnyHashable($0)) } : nil) { tag in
            if let value = tag.base as? SelectionValue { selection.forEach { $0.wrappedValue = value } }
        }
    }
    @MainActor @preconcurrency public var body: some View {
        let choice = choice
        Named(label) { name in styled(choice, name ?? "") }
    }
    @ViewBuilder private func styled(_ choice: PickerChoice, _ name: String) -> some View {
        switch style._kind {
        case .menu where isInMenu:
            // Its choices are a menu of their own, and below its name stands what is chosen.
            MenuAnchor(place: .inMenu, title: AnyView(label), isFixed: true, rows: { ChoiceRows(choice: choice, content: content) }) { open in
                ButtonBody(configuration: PrimitiveButtonStyleConfiguration(role: nil, label: .init(view: AnyView(HStack {
                    VStack(alignment: .leading, spacing: 1) { label; ChosenView(choice: choice, content: content).font(.footnote).foregroundStyle(Color.secondary) }
                    Spacer(minLength: 0)
                    Image(systemName: "chevron.right").font(.system(size: 14, weight: .semibold))
                })), tapped: open))
            }
        case .palette where isInMenu: titled { ChoicePalette(choice: choice, name: name, content: content) }
        case _ where isInMenu: titled { ChoiceRows(choice: choice, content: content) }
        case .segmented, .palette: Segments(choice: choice, name: name, content: content).font(.system(size: isInMiddleOfBar ? 15 : 13, weight: .medium)).lineLimit(1)
        case .inline where isInForm:
            if labels != .hidden { TitleAndDetails(label: label) }
            InlineChoices(choice: choice, content: content)
        case .wheel, .inline:
            ZStack { WheelBand(); ChoiceWheel(choice: choice, name: name, content: content).font(TextWheel.font).lineLimit(1) }.frame(maxWidth: 320).frame(maxWidth: .infinity)
        case .link: LinkedChoices(choice: choice, name: name, label: label, content: content, current: current)
        default:
            let menu = ChoiceMenu(choice: choice, name: name, content: content, current: current)
            // Outside a form a menu shows no label.
            if isInForm || labels == .visible { LabeledControl(label: label) { menu } } else { menu }
        }
    }
    @ViewBuilder private func titled<Choices: View>(@ViewBuilder _ choices: () -> Choices) -> some View {
        if labels == .visible { Section { choices() } header: { label } } else { choices() }
    }
}
extension Picker {
    nonisolated public init(selection: Binding<SelectionValue>, @ViewBuilder content: () -> Content, @ViewBuilder label: () -> Label) {
        self.init(selection, content(), label(), nil)
    }
    nonisolated public init(_ titleKey: LocalizedStringKey, selection: Binding<SelectionValue>, @ViewBuilder content: () -> Content) where Label == Text {
        self.init(selection, content(), Text(titleKey), nil)
    }
    @_disfavoredOverload
    nonisolated public init<S: StringProtocol>(_ title: S, selection: Binding<SelectionValue>, @ViewBuilder content: () -> Content) where Label == Text {
        self.init(selection, content(), Text(title), nil)
    }
    nonisolated public init(_ titleKey: LocalizedStringKey, systemImage: String, selection: Binding<SelectionValue>, @ViewBuilder content: () -> Content) where Label == SwiftUI.Label<Text, Image> {
        self.init(selection, content(), SwiftUI.Label(titleKey, systemImage: systemImage), nil)
    }
    @_disfavoredOverload
    nonisolated public init<S: StringProtocol>(_ title: S, systemImage: String, selection: Binding<SelectionValue>, @ViewBuilder content: () -> Content) where Label == SwiftUI.Label<Text, Image> {
        self.init(selection, content(), SwiftUI.Label(title, systemImage: systemImage), nil)
    }
    nonisolated public init<C: RandomAccessCollection>(sources: C, selection: KeyPath<C.Element, Binding<SelectionValue>>, @ViewBuilder content: () -> Content, @ViewBuilder label: () -> Label) {
        self.init(sources: sources, selection, content(), label(), nil)
    }
    nonisolated public init<C: RandomAccessCollection>(_ titleKey: LocalizedStringKey, sources: C, selection: KeyPath<C.Element, Binding<SelectionValue>>, @ViewBuilder content: () -> Content) where Label == Text {
        self.init(sources: sources, selection, content(), Text(titleKey), nil)
    }
    @_disfavoredOverload
    nonisolated public init<C: RandomAccessCollection, S: StringProtocol>(_ title: S, sources: C, selection: KeyPath<C.Element, Binding<SelectionValue>>, @ViewBuilder content: () -> Content) where Label == Text {
        self.init(sources: sources, selection, content(), Text(title), nil)
    }
    nonisolated public init<C: RandomAccessCollection>(_ titleKey: LocalizedStringKey, systemImage: String, sources: C, selection: KeyPath<C.Element, Binding<SelectionValue>>, @ViewBuilder content: () -> Content) where Label == SwiftUI.Label<Text, Image>, C.Element == Binding<SelectionValue> {
        self.init(sources: sources, selection, content(), SwiftUI.Label(titleKey, systemImage: systemImage), nil)
    }
    @_disfavoredOverload
    nonisolated public init<C: RandomAccessCollection, S: StringProtocol>(_ title: S, systemImage: String, sources: C, selection: KeyPath<C.Element, Binding<SelectionValue>>, @ViewBuilder content: () -> Content) where Label == SwiftUI.Label<Text, Image>, C.Element == Binding<SelectionValue> {
        self.init(sources: sources, selection, content(), SwiftUI.Label(title, systemImage: systemImage), nil)
    }
    nonisolated public init(selection: Binding<SelectionValue>, @ViewBuilder content: () -> Content, @ViewBuilder label: () -> Label, @ViewBuilder currentValueLabel: () -> some View) {
        self.init(selection, content(), label(), AnyView(currentValueLabel()))
    }
    nonisolated public init(_ titleKey: LocalizedStringKey, selection: Binding<SelectionValue>, @ViewBuilder content: () -> Content, @ViewBuilder currentValueLabel: () -> some View) where Label == Text {
        self.init(selection, content(), Text(titleKey), AnyView(currentValueLabel()))
    }
    @_disfavoredOverload
    nonisolated public init<S: StringProtocol>(_ title: S, selection: Binding<SelectionValue>, @ViewBuilder content: () -> Content, @ViewBuilder currentValueLabel: () -> some View) where Label == Text {
        self.init(selection, content(), Text(title), AnyView(currentValueLabel()))
    }
    nonisolated public init(_ titleKey: LocalizedStringKey, systemImage: String, selection: Binding<SelectionValue>, @ViewBuilder content: () -> Content, @ViewBuilder currentValueLabel: () -> some View) where Label == SwiftUI.Label<Text, Image> {
        self.init(selection, content(), SwiftUI.Label(titleKey, systemImage: systemImage), AnyView(currentValueLabel()))
    }
    @_disfavoredOverload
    nonisolated public init<S: StringProtocol>(_ title: S, systemImage: String, selection: Binding<SelectionValue>, @ViewBuilder content: () -> Content, @ViewBuilder currentValueLabel: () -> some View) where Label == SwiftUI.Label<Text, Image> {
        self.init(selection, content(), SwiftUI.Label(title, systemImage: systemImage), AnyView(currentValueLabel()))
    }
    nonisolated public init<C: RandomAccessCollection>(sources: C, selection: KeyPath<C.Element, Binding<SelectionValue>>, @ViewBuilder content: () -> Content, @ViewBuilder label: () -> Label, @ViewBuilder currentValueLabel: () -> some View) {
        self.init(sources: sources, selection, content(), label(), AnyView(currentValueLabel()))
    }
    nonisolated public init<C: RandomAccessCollection>(_ titleKey: LocalizedStringKey, sources: C, selection: KeyPath<C.Element, Binding<SelectionValue>>, @ViewBuilder content: () -> Content, @ViewBuilder currentValueLabel: () -> some View) where Label == Text {
        self.init(sources: sources, selection, content(), Text(titleKey), AnyView(currentValueLabel()))
    }
    @_disfavoredOverload
    nonisolated public init<C: RandomAccessCollection, S: StringProtocol>(_ title: S, sources: C, selection: KeyPath<C.Element, Binding<SelectionValue>>, @ViewBuilder content: () -> Content, @ViewBuilder currentValueLabel: () -> some View) where Label == Text {
        self.init(sources: sources, selection, content(), Text(title), AnyView(currentValueLabel()))
    }
    nonisolated public init<C: RandomAccessCollection>(_ titleKey: LocalizedStringKey, systemImage: String, sources: C, selection: KeyPath<C.Element, Binding<SelectionValue>>, @ViewBuilder content: () -> Content, @ViewBuilder currentValueLabel: () -> some View) where Label == SwiftUI.Label<Text, Image>, C.Element == Binding<SelectionValue> {
        self.init(sources: sources, selection, content(), SwiftUI.Label(titleKey, systemImage: systemImage), AnyView(currentValueLabel()))
    }
    @_disfavoredOverload
    nonisolated public init<C: RandomAccessCollection, S: StringProtocol>(_ title: S, systemImage: String, sources: C, selection: KeyPath<C.Element, Binding<SelectionValue>>, @ViewBuilder content: () -> Content, @ViewBuilder currentValueLabel: () -> some View) where Label == SwiftUI.Label<Text, Image>, C.Element == Binding<SelectionValue> {
        self.init(sources: sources, selection, content(), SwiftUI.Label(title, systemImage: systemImage), AnyView(currentValueLabel()))
    }
    nonisolated public init(selection: Binding<SelectionValue>, label: Label, @ViewBuilder content: () -> Content) { self.init(selection, content(), label, nil) }
}

/// What is chosen, and two arrows that say that there is more.
private struct ChoiceMenu<Content: View>: View {
    let choice: PickerChoice
    let name: String
    let content: Content
    let current: AnyView?
    @Environment(\.isInForm) private var isInForm
    @Environment(\.isEnabled) private var isEnabled
    @Environment(\.font) private var font
    @Environment(\.menuIndicatorVisibility) private var indicator
    var body: some View {
        MenuAnchor(isFixed: true, rows: { ChoiceRows(choice: choice, content: content) }) { open in
            // On its own it is a button of the system: it keeps the size of its text, and only its arrows are tinted.
            HStack(spacing: 4) {
                if let current { current.lineLimit(1) } else { ChosenView(choice: choice, content: content).lineLimit(1) }
                if indicator != .hidden {
                    Image(systemName: "chevron.up.chevron.down").imageScale(.small).foregroundStyle(isInForm ? AnyShapeStyle(Color.secondary) : AnyShapeStyle(TintShapeStyle()))
                }
            }
            .font(isInForm ? font : .body).foregroundStyle(isInForm ? Color.secondary : .primary).padding(.horizontal, isInForm ? 0 : 12).padding(.vertical, isInForm ? 0 : 7)
            .opacity(isEnabled ? 1 : 0.4).modifier(GestureModifier { ["onTap": open] }).modifier(NamedButton(name: name)).focusableControl()
        }
    }
}
/// A button that is called one thing and shows another, its value.
private struct NamedButton: PrimitiveModifier {
    let name: String
    func makeItem(_ inner: LayoutItem, _ node: _ViewNode) -> LayoutItem { NamedButtonItem(self, inner, node) }
}
@MainActor private final class NamedButtonItem: ModifierItem<NamedButton> {
    override func render(_ frame: CGRect, _ proposal: ProposedViewSize, _ pass: inout RenderPass) {
        wrap(frame, proposal, &pass, ["accessibilityCategory": .string("button"), "accessibilityStateDisabled": .bool(!node.environment.isEnabled)])
        let last = pass.elements.count - 1, value = pass.elements[last].controlName ?? ""
        pass.elements[last].attributes["accessibilityLabel"] = .string(modifier.name.isEmpty ? value : modifier.name)
        if !modifier.name.isEmpty { pass.elements[last].attributes["accessibilityValue"] = .string(value) }
        if let identifier = pass.elements[last].takeInnerIdentifier() { pass.elements[last].attributes["accessibilityId"] = identifier }
    }
}
/// A row that opens a page with the choices, and closes it after one.
private struct LinkedChoices<Label: View, Content: View>: View {
    let choice: PickerChoice
    let name: String
    let label: Label
    let content: Content
    let current: AnyView?
    @State private var isOpen = false
    @Environment(\.isEnabled) private var isEnabled
    var body: some View {
        Button { withAnimation(.snappy(duration: 0.35)) { isOpen = true } } label: {
            HStack {
                TitleAndDetails(label: label)
                Spacer()
                if let current { current.foregroundStyle(Color.secondary) } else { ChosenView(choice: choice, content: content).lineLimit(1).foregroundStyle(Color.secondary) }
                Image(systemName: "chevron.right").font(.system(size: 14, weight: .semibold)).foregroundStyle(Color.tertiary)
            }
        }.buttonStyle(.plain).navigationDestination(isPresented: $isOpen) {
            List {
                InlineChoices(choice: PickerChoice(selected: choice.selected) { tag in
                    choice.select(tag)
                    withAnimation(.snappy(duration: 0.35)) { isOpen = false }
                }, content: content)
            }.navigationTitle(name).navigationBarTitleDisplayMode(.inline)
        }
    }
}

// MARK: Styles

public enum _PickerKind: Sendable { case automatic, menu, segmented, inline, wheel, link, palette }
public protocol PickerStyle: Sendable { var _kind: _PickerKind { get } }
public struct DefaultPickerStyle: PickerStyle { nonisolated public init() {}; public var _kind: _PickerKind { .automatic } }
public struct MenuPickerStyle: PickerStyle { nonisolated public init() {}; public var _kind: _PickerKind { .menu } }
public struct SegmentedPickerStyle: PickerStyle { nonisolated public init() {}; public var _kind: _PickerKind { .segmented } }
/// Rows of the list that it is in; a wheel where it is in none.
public struct InlinePickerStyle: PickerStyle { nonisolated public init() {}; public var _kind: _PickerKind { .inline } }
public struct WheelPickerStyle: PickerStyle { nonisolated public init() {}; public var _kind: _PickerKind { .wheel } }
public struct NavigationLinkPickerStyle: PickerStyle { nonisolated public init() {}; public var _kind: _PickerKind { .link } }
/// One row of a menu; segments where it is in none.
public struct PalettePickerStyle: PickerStyle { nonisolated public init() {}; public var _kind: _PickerKind { .palette } }
extension PickerStyle where Self == DefaultPickerStyle { nonisolated public static var automatic: DefaultPickerStyle { DefaultPickerStyle() } }
extension PickerStyle where Self == MenuPickerStyle { nonisolated public static var menu: MenuPickerStyle { MenuPickerStyle() } }
extension PickerStyle where Self == SegmentedPickerStyle { nonisolated public static var segmented: SegmentedPickerStyle { SegmentedPickerStyle() } }
extension PickerStyle where Self == InlinePickerStyle { nonisolated public static var inline: InlinePickerStyle { InlinePickerStyle() } }
extension PickerStyle where Self == WheelPickerStyle { nonisolated public static var wheel: WheelPickerStyle { WheelPickerStyle() } }
extension PickerStyle where Self == NavigationLinkPickerStyle { nonisolated public static var navigationLink: NavigationLinkPickerStyle { NavigationLinkPickerStyle() } }
extension PickerStyle where Self == PalettePickerStyle { nonisolated public static var palette: PalettePickerStyle { PalettePickerStyle() } }
private enum PickerStyleKey: EnvironmentKey { static var defaultValue: any PickerStyle { DefaultPickerStyle() } }
extension EnvironmentValues { fileprivate var pickerStyle: any PickerStyle { get { self[PickerStyleKey.self] } set { self[PickerStyleKey.self] = newValue } } }
extension View { nonisolated public func pickerStyle<S: PickerStyle>(_ style: S) -> some View { environment(\.pickerStyle, style) } }
