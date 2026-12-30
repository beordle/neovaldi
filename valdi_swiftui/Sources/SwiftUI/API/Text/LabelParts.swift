import Foundation

private enum LabelSpacingKey: EnvironmentKey { static let defaultValue: CGFloat? = nil }
private enum LabelIconWidthKey: EnvironmentKey { static let defaultValue: CGFloat? = nil }
extension EnvironmentValues {
    /// From the icon of a label to its title, and how wide the room for the icon is: nil where the label decides.
    public internal(set) var labelIconToTitleSpacing: CGFloat? { get { self[LabelSpacingKey.self] } set { self[LabelSpacingKey.self] = newValue } }
    public internal(set) var labelReservedIconWidth: CGFloat? { get { self[LabelIconWidthKey.self] } set { self[LabelIconWidthKey.self] = newValue } }
}
extension View {
    nonisolated public func labelIconToTitleSpacing(_ value: CGFloat) -> some View { modifier(EnvironmentModifier(value: value) { $0.labelIconToTitleSpacing = $1 }) }
    /// Titles below each other begin at one place, however wide their icons are.
    nonisolated public func labelReservedIconWidth(_ value: CGFloat) -> some View { modifier(EnvironmentModifier(value: value) { $0.labelReservedIconWidth = $1 }) }
}

/// A label with its icon beside its title.
struct IconAndTitle: View {
    let configuration: LabelStyleConfiguration
    @Environment(\.labelIconToTitleSpacing) private var spacing
    @Environment(\.labelReservedIconWidth) private var width
    @Environment(\.isInForm) private var isInForm
    @Environment(\.isInMenu) private var isInMenu
    @Environment(\.listLook) private var look
    var body: some View {
        let isInList = isInForm && !isInMenu
        if isInList {
            // The title counts as the text of a label for the line below the row, also where the icon is one. The first text of the row decides, and
            // the app over that.
            parts(isInList).alignmentGuide(HorizontalAlignment(LeadingTextID.self)) { $0[HorizontalAlignment(TitleID.self)] }
        } else {
            parts(isInList)
        }
    }
    private func parts(_ isInList: Bool) -> some View {
        HStack(alignment: .firstTextBaseline, spacing: spacing ?? (isInList ? look.iconGap : 8)) {
            if isInList {
                // Titles below each other begin at one place. A tile goes a little into the room around the row, and does not make it higher.
                IconRoom(side: (width ?? 24) + 4, spare: (spacing ?? look.iconGap) - 8 - 2) { configuration.icon.modifier(ListIcon()).modifier(EnvironmentModifier(value: look.hasLargeIcons) { if $1 { $0.imageScale = .large } }) }.padding(.vertical, -4).padding(.horizontal, -2).frame(minWidth: width ?? 24)
                    .alignmentGuide(.firstTextBaseline) { $0[VerticalAlignment.center] + 6 }
                configuration.title.alignmentGuide(HorizontalAlignment(TitleID.self)) { $0[.leading] }
            } else {
                configuration.icon.modifier(ListIcon()).frame(minWidth: width)
                configuration.title
            }
        }
    }
}
private enum TitleID: AlignmentID { static func defaultValue(in d: ViewDimensions) -> CGFloat { 0 } }
/// Offers the icon of a row the room that there is for one, whatever the row has left: a picture that takes any size takes that.
/// A wide one lies over both ends of its room and does not move the title, as long as they stay 8 apart.
private struct IconRoom: Layout {
    let side: CGFloat, spare: CGFloat
    private var offered: ProposedViewSize { ProposedViewSize(width: side, height: side) }
    func sizeThatFits(proposal: ProposedViewSize, subviews: Subviews, cache: inout ()) -> CGSize {
        let size = subviews.reduce(CGSize.zero) { let size = $1.sizeThatFits(offered); return CGSize(width: max($0.width, size.width), height: max($0.height, size.height)) }
        return CGSize(width: max(min(size.width, side), size.width - 2 * max(spare, 0)), height: size.height)
    }
    func placeSubviews(in bounds: CGRect, proposal: ProposedViewSize, subviews: Subviews, cache: inout ()) {
        for view in subviews { view.place(at: CGPoint(x: bounds.midX, y: bounds.midY), anchor: .center, proposal: offered) }
    }
}
public struct TitleAndIconLabelStyle: LabelStyle {
    nonisolated public init() {}
    public func makeBody(configuration: Configuration) -> some View { IconAndTitle(configuration: configuration) }
}
extension LabelStyle where Self == TitleAndIconLabelStyle { nonisolated public static var titleAndIcon: TitleAndIconLabelStyle { TitleAndIconLabelStyle() } }

extension Label where Title == Text, Icon == Image {
    @_disfavoredOverload
    nonisolated public init(_ titleResource: LocalizedStringResource, systemImage name: String) { self.init { Text(titleResource) } icon: { Image(systemName: name) } }
}
extension Label where Title == LabelStyleConfiguration.Title, Icon == LabelStyleConfiguration.Icon {
    /// The label that a style was given, for another style to show.
    nonisolated public init(_ configuration: LabelStyleConfiguration) { self.init { configuration.title } icon: { configuration.icon } }
}
