import Foundation

/// The symbol of a label in a row has the color of the app, unless the label has one.
struct ListIcon: ViewModifier {
    func body(content: Content) -> some View {
        content.modifier(EnvironmentModifier(value: true) { values, _ in
            if values.isInForm, !values.isInMenu, values.foreground == nil { values.foreground = values.listItemTint.map { AnyShapeStyle($0) } ?? AnyShapeStyle(TintShapeStyle()) }
        })
    }
}

/// How a style lays out a list.
struct ListLook: Equatable, Sendable {
    /// Rows on cards, on a gray ground.
    var hasCards = true
    private var margin: CGFloat = 16
    var corner: CGFloat = 26
    /// Beside the rows. Cards keep off the edges as a page does: a little farther where that is wide.
    func margin(_ width: CGFloat) -> CGFloat { hasCards && margin > 0 && width >= 414 ? 20 : margin }
    /// Before the first section, and between two others; above a header; and below a footer, where no header comes next.
    var gap: CGFloat = 20, headlessGap: CGFloat = 35, headerGap: CGFloat = 28, footerGap: CGFloat = 24
    /// Above a header that is the first of all, where that is less. And from any header to its rows.
    var firstHeaderGap: CGFloat?, headerEnd: CGFloat = 6
    /// From the edge of a row to what it shows. Lines between rows end as far from the other edge.
    var inset: CGFloat = 20
    /// Above and below what a row shows.
    var rowInset: CGFloat = 15
    /// How round the box is that the chosen row stands on, where it does not fill its card.
    var chosenCorner: CGFloat = 0
    /// From the symbol of a row to its title. In a sidebar the symbols are larger, and in one beside the page nearer to it.
    var iconGap: CGFloat = 16
    var hasLargeIcons = false
    var foldsSections = false
    /// In a column of glass, which is its ground.
    var isOnGlass = false
    /// Rows without lines between them, of which the chosen one stands on a rounded box.
    var isOpenRows = false
    var onGlass: ListLook { var look = self; look.isOnGlass = true; return look }
    var background: Color { isOnGlass ? .clear : hasCards ? .groupedBackground : .background }
    static let insetGrouped = ListLook(), grouped = ListLook(margin: 0, corner: 0), plain = ListLook(hasCards: false, margin: 0, corner: 0, gap: 8, headlessGap: 8, headerGap: 8, footerGap: 8, inset: 16), inset = ListLook(hasCards: false, margin: 16, corner: 0, gap: 8, headlessGap: 8, headerGap: 8, footerGap: 8, inset: 16)
    static let sidebar = ListLook(inset: 16, hasLargeIcons: true, foldsSections: true)
    static let glassSidebar = ListLook(hasCards: false, margin: 16, corner: 0, gap: 0, headlessGap: 12, headerGap: 22, firstHeaderGap: 12, headerEnd: 12, inset: 16, chosenCorner: 26, iconGap: 10, hasLargeIcons: true, foldsSections: true, isOnGlass: true, isOpenRows: true)
    /// In the column after the sidebar.
    static let column = ListLook(hasCards: false, margin: 16, corner: 0, gap: 10, headlessGap: 10, headerGap: 40, firstHeaderGap: 10, headerEnd: 18, inset: 8, rowInset: 11, chosenCorner: 26)
}
public protocol ListStyle { var _look: _ListLook { get } }
/// Nil is that of the place where the list stands.
public struct _ListLook { let look: ListLook? }
public struct DefaultListStyle: ListStyle { nonisolated public init() {}; public var _look: _ListLook { _ListLook(look: nil) } }
public struct InsetGroupedListStyle: ListStyle { nonisolated public init() {}; public var _look: _ListLook { _ListLook(look: .insetGrouped) } }
public struct GroupedListStyle: ListStyle { nonisolated public init() {}; public var _look: _ListLook { _ListLook(look: .grouped) } }
public struct PlainListStyle: ListStyle { nonisolated public init() {}; public var _look: _ListLook { _ListLook(look: .plain) } }
public struct InsetListStyle: ListStyle { nonisolated public init() {}; public var _look: _ListLook { _ListLook(look: .inset) } }
public struct SidebarListStyle: ListStyle { nonisolated public init() {}; public var _look: _ListLook { _ListLook(look: .sidebar) } }
extension ListStyle where Self == DefaultListStyle { nonisolated public static var automatic: DefaultListStyle { DefaultListStyle() } }
extension ListStyle where Self == InsetGroupedListStyle { nonisolated public static var insetGrouped: InsetGroupedListStyle { InsetGroupedListStyle() } }
extension ListStyle where Self == GroupedListStyle { nonisolated public static var grouped: GroupedListStyle { GroupedListStyle() } }
extension ListStyle where Self == PlainListStyle { nonisolated public static var plain: PlainListStyle { PlainListStyle() } }
extension ListStyle where Self == InsetListStyle { nonisolated public static var inset: InsetListStyle { InsetListStyle() } }
extension ListStyle where Self == SidebarListStyle { nonisolated public static var sidebar: SidebarListStyle { SidebarListStyle() } }

public struct ListSectionSpacing: Sendable {
    let length: CGFloat?
    public static let `default` = ListSectionSpacing(length: nil), compact = ListSectionSpacing(length: 10)
    public static func custom(_ spacing: CGFloat) -> ListSectionSpacing { ListSectionSpacing(length: spacing) }
}
public enum Prominence: Hashable, Sendable { case standard, increased }
public struct ListItemTint: Sendable {
    let color: Color
    public static func fixed(_ tint: Color) -> ListItemTint { ListItemTint(color: tint) }
    public static func preferred(_ tint: Color) -> ListItemTint { ListItemTint(color: tint) }
    public static let monochrome = ListItemTint(color: .primary)
}
struct SectionLines {
    var top, bottom: Visibility?
    var topTint, bottomTint: Color?
    mutating func set(_ visibility: Visibility?, _ tint: Color?, _ edges: VerticalEdge.Set) {
        if edges.contains(.top) { (top, topTint) = (visibility ?? top, tint ?? topTint) }
        if edges.contains(.bottom) { (bottom, bottomTint) = (visibility ?? bottom, tint ?? bottomTint) }
    }
}

private enum LookKey: EnvironmentKey { static let defaultValue: ListLook? = nil }
private enum IsOnGlassKey: EnvironmentKey { static let defaultValue = false }
private enum IsInListColumnKey: EnvironmentKey { static let defaultValue = false }
private enum RowSpacingKey: EnvironmentKey { static let defaultValue: CGFloat? = nil }
private enum SectionSpacingKey: EnvironmentKey { static let defaultValue: CGFloat? = nil }
private enum SectionMarginsKey: EnvironmentKey { static let defaultValue = RowTraits.Insets() }
private enum LeastRowKey: EnvironmentKey { static let defaultValue: CGFloat = 52 }
private enum LeastHeaderKey: EnvironmentKey { static let defaultValue: CGFloat? = nil }
private enum HeaderProminenceKey: EnvironmentKey { static let defaultValue = Prominence.standard }
private enum SectionLinesKey: EnvironmentKey { static let defaultValue = SectionLines() }
private enum ItemTintKey: EnvironmentKey { static var defaultValue: Color? { nil } }
private enum IndexLabelKey: EnvironmentKey { static var defaultValue: Text? { nil } }
private enum IndexVisibilityKey: EnvironmentKey { static let defaultValue = Visibility.automatic }
private enum BadgeProminenceKey: EnvironmentKey { static let defaultValue = BadgeProminence.standard }
extension EnvironmentValues {
    /// A style that the app chose holds in a column of glass as well, only that the glass stays its ground.
    var listLook: ListLook {
        guard isInGlassColumn else {
            if isInListColumn, ownListLook ?? .sidebar == .sidebar { return .column }
            // On a phone the sidebar of a split view is a page.
            return ownListLook ?? (columnLink?.isSidebar == true ? .sidebar : .insetGrouped)
        }
        guard let ownListLook, ownListLook != .sidebar else { return .glassSidebar }
        return ownListLook.onGlass
    }
    fileprivate var ownListLook: ListLook? { get { self[LookKey.self] } set { self[LookKey.self] = newValue } }
    /// The one between the sidebar and the page.
    var isInListColumn: Bool { get { self[IsInListColumnKey.self] } set { self[IsInListColumnKey.self] = newValue } }
    var isInGlassColumn: Bool { get { self[IsOnGlassKey.self] } set { self[IsOnGlassKey.self] = newValue } }
    var listRowSpacing: CGFloat? { get { self[RowSpacingKey.self] } set { self[RowSpacingKey.self] = newValue } }
    var listSectionSpacing: CGFloat? { get { self[SectionSpacingKey.self] } set { self[SectionSpacingKey.self] = newValue } }
    var listSectionMargins: RowTraits.Insets { get { self[SectionMarginsKey.self] } set { self[SectionMarginsKey.self] = newValue } }
    var sectionLines: SectionLines { get { self[SectionLinesKey.self] } set { self[SectionLinesKey.self] = newValue } }
    var sectionIndexLabel: Text? { get { self[IndexLabelKey.self] } set { self[IndexLabelKey.self] = newValue } }
    var sectionIndexVisibility: Visibility { get { self[IndexVisibilityKey.self] } set { self[IndexVisibilityKey.self] = newValue } }
    /// The color of the symbols in the rows of a list.
    var listItemTint: Color? { get { self[ItemTintKey.self] } set { self[ItemTintKey.self] = newValue } }
    public var defaultMinListRowHeight: CGFloat { get { self[LeastRowKey.self] } set { self[LeastRowKey.self] = newValue } }
    public var defaultMinListHeaderHeight: CGFloat? { get { self[LeastHeaderKey.self] } set { self[LeastHeaderKey.self] = newValue } }
    public var headerProminence: Prominence { get { self[HeaderProminenceKey.self] } set { self[HeaderProminenceKey.self] = newValue } }
    public var badgeProminence: BadgeProminence { get { self[BadgeProminenceKey.self] } set { self[BadgeProminenceKey.self] = newValue } }
}
extension View {
    nonisolated public func listStyle<S: ListStyle>(_ style: S) -> some View { environment(\.ownListLook, style._look.look) }
    /// Every row stands on a card of its own, this far from the next.
    nonisolated public func listRowSpacing(_ spacing: CGFloat?) -> some View { environment(\.listRowSpacing, spacing) }
    /// The room between sections: of a whole list, or above and below one of them.
    nonisolated public func listSectionSpacing(_ spacing: ListSectionSpacing) -> some View { environment(\.listSectionSpacing, spacing.length) }
    nonisolated public func listSectionSpacing(_ spacing: CGFloat) -> some View { environment(\.listSectionSpacing, spacing) }
    nonisolated public func listSectionMargins(_ edges: Edge.Set = .all, _ length: CGFloat?) -> some View {
        modifier(EnvironmentModifier(value: length) { values, length in
            if edges.contains(.top) { values.listSectionMargins.top = length }
            if edges.contains(.bottom) { values.listSectionMargins.bottom = length }
            if edges.contains(.leading) { values.listSectionMargins.leading = length }
            if edges.contains(.trailing) { values.listSectionMargins.trailing = length }
        })
    }
    nonisolated public func headerProminence(_ prominence: Prominence) -> some View { environment(\.headerProminence, prominence) }
    /// What stands for the section at the edge of the list, for a finger to go there.
    nonisolated public func sectionIndexLabel(_ label: Text?) -> some View { environment(\.sectionIndexLabel, label) }
    @_disfavoredOverload
    nonisolated public func sectionIndexLabel<S: StringProtocol>(_ label: S?) -> some View { environment(\.sectionIndexLabel, label.map { Text($0) }) }
    nonisolated public func listSectionIndexVisibility(_ visibility: Visibility) -> some View { environment(\.sectionIndexVisibility, visibility) }
    nonisolated public func listItemTint(_ tint: ListItemTint?) -> some View { environment(\.listItemTint, tint?.color) }
    nonisolated public func listItemTint(_ tint: Color?) -> some View { environment(\.listItemTint, tint) }
}

// MARK: Badges

public struct BadgeProminence: Hashable, Sendable {
    let order: Int
    public static let decreased = BadgeProminence(order: 0), standard = BadgeProminence(order: 1), increased = BadgeProminence(order: 2)
}
extension View {
    /// How many there are, at the end of a row or on a tab. None for 0.
    nonisolated public func badge(_ count: Int) -> some View { modifier(BadgeModifier(text: count == 0 ? nil : "\(count)")) }
    nonisolated public func badge(_ label: Text?) -> some View { modifier(BadgeModifier(text: label?.text)) }
    nonisolated public func badge(_ key: LocalizedStringKey?) -> some View { modifier(BadgeModifier(text: key.map { Text($0).text })) }
    @_disfavoredOverload
    nonisolated public func badge<S: StringProtocol>(_ label: S?) -> some View { modifier(BadgeModifier(text: label.map { String($0) })) }
    nonisolated public func badgeProminence(_ prominence: BadgeProminence) -> some View { environment(\.badgeProminence, prominence) }
}
private struct BadgeModifier: ViewModifier {
    let text: String?
    @Environment(\.isInForm) private var isInForm
    @Environment(\.isInBar) private var isInBar
    @Environment(\.badgeProminence) private var prominence
    func body(content: Content) -> some View {
        if isInForm {
            content.modifier(RowModifier(part: .badge(Group {
                if let text {
                    if prominence == .increased {
                        Text(verbatim: text).foregroundStyle(.white).padding(.horizontal, 7).frame(minWidth: 24, minHeight: 24).background(Color.red, in: Capsule())
                    } else { Text(verbatim: text).foregroundStyle(prominence == .decreased ? Color.tertiary : .secondary) }
                }
            })))
        } else if isInBar { content.modifier(BarBadge(text: text)) } else { content.modifier(TabBadgeModifier(text: text)) }
    }
}
/// How many there are, over the upper end of an item of a bar.
private struct BarBadge: ViewModifier {
    let text: String?
    func body(content: Content) -> some View {
        content.accessibilityValue(text ?? "", isEnabled: text != nil).overlay {
            if let text {
                Text(verbatim: text).font(.system(size: 13)).foregroundStyle(.white).lineLimit(1).fixedSize().padding(.horizontal, 4).frame(minWidth: 18, minHeight: 18, maxHeight: 18).background(Color.red, in: Capsule())
                    .accessibilityHidden(true).allowsHitTesting(false).offset(x: 16, y: -17)
            }
        }
    }
}
