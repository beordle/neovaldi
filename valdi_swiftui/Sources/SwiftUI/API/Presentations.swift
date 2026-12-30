import Foundation

public enum Visibility: Hashable, CaseIterable, Sendable { case automatic, visible, hidden }

/// Closes what the view is presented in.
@MainActor @preconcurrency public struct DismissAction {
    let action: () -> Void
    public func callAsFunction() { action() }
}
private enum DismissKey: EnvironmentKey { static var defaultValue: DismissAction { MainActor.assumeIsolated { UncheckedBox(DismissAction {}) }.value } }
private enum AfterButtonKey: EnvironmentKey { static var defaultValue: () -> Void { {} } }
private enum IsInMenuKey: EnvironmentKey { static let defaultValue = false }
extension EnvironmentValues {
    public internal(set) var dismiss: DismissAction { get { self[DismissKey.self] } set { self[DismissKey.self] = newValue } }
    /// Called when a button has done its action: a menu and an alert close then.
    var afterButton: () -> Void { get { self[AfterButtonKey.self] } set { self[AfterButtonKey.self] = newValue } }
    var isInMenu: Bool { get { self[IsInMenuKey.self] } set { self[IsInMenuKey.self] = newValue } }
}

/// Where on the view a popover comes out.
public enum PopoverAttachmentAnchor {
    case rect(Anchor<CGRect>.Source), point(UnitPoint)
    /// For where the view lies in the window.
    func place(on view: CGRect) -> CGRect {
        switch self {
        case .rect(let source): source.make(WindowFrame(frame: view))(WindowFrame())
        case .point(let point): CGRect(x: view.minX + point.x * view.width, y: view.minY + point.y * view.height, width: 0, height: 0)
        }
    }
}

/// What it is that a `containerBackground` lies in.
public struct ContainerBackgroundPlacement: Hashable, Sendable {
    public static let navigation = ContainerBackgroundPlacement()
}
extension View {
    nonisolated public func sheet<Content: View>(isPresented: Binding<Bool>, onDismiss: (() -> Void)? = nil, @ViewBuilder content: @escaping () -> Content) -> some View {
        modifier(PresentationModifier(isPresented: isPresented, onDismiss: onDismiss, kind: .sheet, view: content))
    }
    nonisolated public func sheet<Item: Identifiable, Content: View>(item: Binding<Item?>, onDismiss: (() -> Void)? = nil, @ViewBuilder content: @escaping (Item) -> Content) -> some View {
        presented(item, onDismiss, .sheet, content)
    }
    nonisolated public func fullScreenCover<Content: View>(isPresented: Binding<Bool>, onDismiss: (() -> Void)? = nil, @ViewBuilder content: @escaping () -> Content) -> some View {
        modifier(PresentationModifier(isPresented: isPresented, onDismiss: onDismiss, kind: .cover, view: content))
    }
    nonisolated public func fullScreenCover<Item: Identifiable, Content: View>(item: Binding<Item?>, onDismiss: (() -> Void)? = nil, @ViewBuilder content: @escaping (Item) -> Content) -> some View {
        presented(item, onDismiss, .cover, content)
    }
    /// A pane beside the view; in a narrow window a sheet, unless its content says otherwise.
    nonisolated public func popover<Content: View>(isPresented: Binding<Bool>, attachmentAnchor: PopoverAttachmentAnchor = .rect(.bounds), arrowEdge: Edge? = nil,
                                                   @ViewBuilder content: @escaping () -> Content) -> some View {
        modifier(PresentationModifier(isPresented: isPresented, onDismiss: nil, kind: .popover(attachmentAnchor, arrowEdge), view: content))
    }
    nonisolated public func popover<Item: Identifiable, Content: View>(item: Binding<Item?>, attachmentAnchor: PopoverAttachmentAnchor = .rect(.bounds), arrowEdge: Edge? = nil,
                                                                       @ViewBuilder content: @escaping (Item) -> Content) -> some View {
        presented(item, nil, .popover(attachmentAnchor, arrowEdge), content)
    }
    nonisolated private func presented<Item: Identifiable, Content: View>(_ item: Binding<Item?>, _ onDismiss: (() -> Void)?, _ kind: Presentation.Kind, _ content: @escaping (Item) -> Content) -> some View {
        modifier(PresentationModifier(isPresented: item.isThere, onDismiss: onDismiss, kind: kind) {
            // Another item is another sheet.
            if let item = item.wrappedValue { content(item).id(item.id) }
        })
    }
    /// A column at the end of a wide window, a sheet in a narrow one.
    nonisolated public func inspector<V: View>(isPresented: Binding<Bool>, @ViewBuilder content: () -> V) -> some View { modifier(InspectorModifier(isPresented: isPresented, view: content())) }
    nonisolated public func inspectorColumnWidth(_ width: CGFloat) -> some View { navigationSplitViewColumnWidth(width) }
    nonisolated public func inspectorColumnWidth(min: CGFloat? = nil, ideal: CGFloat, max: CGFloat? = nil) -> some View { navigationSplitViewColumnWidth(min: min, ideal: ideal, max: max) }

    // MARK: What the content says about it

    nonisolated private func presentation(_ traits: PresentationTraits) -> some View { modifier(PresentationTraitsModifier(traits: traits)) }
    nonisolated public func presentationDetents(_ detents: Set<PresentationDetent>) -> some View { presentation(PresentationTraits(detents: detents)) }
    /// The one that it stands at is told, and can be chosen.
    nonisolated public func presentationDetents(_ detents: Set<PresentationDetent>, selection: Binding<PresentationDetent>) -> some View { presentation(PresentationTraits(detents: detents, chosen: selection.wrappedValue, selection: selection)) }
    nonisolated public func presentationDragIndicator(_ visibility: Visibility) -> some View { presentation(PresentationTraits(showsIndicator: visibility == .automatic ? nil : visibility == .visible)) }
    nonisolated public func interactiveDismissDisabled(_ isDisabled: Bool = true) -> some View { presentation(PresentationTraits(stays: isDisabled)) }
    nonisolated public func presentationBackground<S: ShapeStyle>(_ style: S) -> some View { presentation(PresentationTraits(background: (Rectangle().fill(style), nil))) }
    nonisolated public func presentationBackground<V: View>(alignment: Alignment = .center, @ViewBuilder content: () -> V) -> some View {
        let content = content()
        return presentation(PresentationTraits(background: (filling(alignment, content), nil)))
    }
    nonisolated private func filling(_ alignment: Alignment, _ content: some View) -> some View {
        ZStack(alignment: alignment) { content }.frame(maxWidth: .infinity, maxHeight: .infinity, alignment: alignment)
    }
    /// What the page of a navigation stack that the view is on stands on, to the edges of the window. A list on it has a ground
    /// of its own, unless `scrollContentBackground` hides that.
    nonisolated public func containerBackground<S: ShapeStyle>(_ style: S, for container: ContainerBackgroundPlacement) -> some View { modifier(BarModifier(ground: Rectangle().fill(style))) }
    nonisolated public func containerBackground<V: View>(for container: ContainerBackgroundPlacement, alignment: Alignment = .center, @ViewBuilder content: () -> V) -> some View {
        modifier(BarModifier(ground: filling(alignment, content())))
    }
    nonisolated public func presentationCornerRadius(_ cornerRadius: CGFloat?) -> some View { presentation(PresentationTraits(corner: cornerRadius)) }
    nonisolated public func presentationBackgroundInteraction(_ interaction: PresentationBackgroundInteraction) -> some View { presentation(PresentationTraits(interaction: interaction)) }
    nonisolated public func presentationContentInteraction(_ behavior: PresentationContentInteraction) -> some View { presentation(PresentationTraits(scrollsFirst: behavior.scrollsFirst)) }
    nonisolated public func presentationCompactAdaptation(_ adaptation: PresentationAdaptation) -> some View { presentationCompactAdaptation(horizontal: adaptation, vertical: adaptation) }
    nonisolated public func presentationCompactAdaptation(horizontal horizontalAdaptation: PresentationAdaptation, vertical verticalAdaptation: PresentationAdaptation) -> some View {
        presentation(PresentationTraits(adaptation: (horizontalAdaptation, verticalAdaptation)))
    }
    nonisolated public func presentationSizing(_ sizing: some PresentationSizing) -> some View { presentation(PresentationTraits(sizing: sizing)) }
}

public struct PresentationBackgroundInteraction: Sendable {
    enum Kind { case automatic, disabled, enabled, upThrough(PresentationDetent) }
    let kind: Kind
    public static var automatic: Self { Self(kind: .automatic) }
    public static var enabled: Self { Self(kind: .enabled) }
    public static var disabled: Self { Self(kind: .disabled) }
    public static func enabled(upThrough detent: PresentationDetent) -> Self { Self(kind: .upThrough(detent)) }
}
public struct PresentationContentInteraction: Equatable, Sendable {
    let scrollsFirst: Bool?
    public static var automatic: Self { Self(scrollsFirst: nil) }
    public static var resizes: Self { Self(scrollsFirst: false) }
    public static var scrolls: Self { Self(scrollsFirst: true) }
}
public struct PresentationAdaptation: Sendable {
    enum Kind { case automatic, none, popover, sheet, cover }
    let kind: Kind
    public static var automatic: Self { Self(kind: .automatic) }
    public static var none: Self { Self(kind: .none) }
    public static var popover: Self { Self(kind: .popover) }
    public static var sheet: Self { Self(kind: .sheet) }
    public static var fullScreenCover: Self { Self(kind: .cover) }
}

// MARK: Sizes

public struct PresentationSizingRoot {
    nonisolated(unsafe) let measure: @MainActor (ProposedViewSize) -> CGSize
    public func sizeThatFits(_ proposal: ProposedViewSize) -> CGSize { MainActor.assumeIsolated { measure(proposal) } }
}
public struct PresentationSizingContext {}
/// How large a sheet is in a window that has room for more than it.
public protocol PresentationSizing {
    func proposedSize(for root: PresentationSizingRoot, context: PresentationSizingContext) -> ProposedViewSize
    /// Along these it only grows.
    var _sticky: (horizontal: Bool, vertical: Bool) { get }
}
extension PresentationSizing {
    public var _sticky: (horizontal: Bool, vertical: Bool) { (false, false) }
    /// As large as its content along these.
    public func fitted(horizontal: Bool, vertical: Bool) -> some PresentationSizing { FittedSizing(base: self, horizontal: horizontal, vertical: vertical) }
    public func sticky(horizontal: Bool = false, vertical: Bool = false) -> some PresentationSizing { StickySizing(base: self, _sticky: (horizontal, vertical)) }
}
private struct FittedSizing<Base: PresentationSizing>: PresentationSizing {
    let base: Base
    let horizontal, vertical: Bool
    var _sticky: (horizontal: Bool, vertical: Bool) { base._sticky }
    func proposedSize(for root: PresentationSizingRoot, context: PresentationSizingContext) -> ProposedViewSize {
        let size = base.proposedSize(for: root, context: context), ideal = root.sizeThatFits(ProposedViewSize(width: horizontal ? nil : size.width, height: vertical ? nil : size.height))
        return ProposedViewSize(width: horizontal ? ideal.width : size.width, height: vertical ? ideal.height : size.height)
    }
}
private struct StickySizing<Base: PresentationSizing>: PresentationSizing {
    let base: Base
    let _sticky: (horizontal: Bool, vertical: Bool)
    func proposedSize(for root: PresentationSizingRoot, context: PresentationSizingContext) -> ProposedViewSize { base.proposedSize(for: root, context: context) }
}
public struct AutomaticPresentationSizing: PresentationSizing {
    public func proposedSize(for root: PresentationSizingRoot, context: PresentationSizingContext) -> ProposedViewSize { FormPresentationSizing().proposedSize(for: root, context: context) }
}
public struct FittedPresentationSizing: PresentationSizing {
    public func proposedSize(for root: PresentationSizingRoot, context: PresentationSizingContext) -> ProposedViewSize { ProposedViewSize(root.sizeThatFits(.unspecified)) }
}
public struct FormPresentationSizing: PresentationSizing {
    public func proposedSize(for root: PresentationSizingRoot, context: PresentationSizingContext) -> ProposedViewSize { ProposedViewSize(width: 580, height: 640) }
}
/// Like a page of paper.
public struct PagePresentationSizing: PresentationSizing {
    public func proposedSize(for root: PresentationSizingRoot, context: PresentationSizingContext) -> ProposedViewSize { ProposedViewSize(width: 800, height: 1040) }
}
extension PresentationSizing where Self == AutomaticPresentationSizing { public static var automatic: AutomaticPresentationSizing { AutomaticPresentationSizing() } }
extension PresentationSizing where Self == FittedPresentationSizing { public static var fitted: FittedPresentationSizing { FittedPresentationSizing() } }
extension PresentationSizing where Self == FormPresentationSizing { public static var form: FormPresentationSizing { FormPresentationSizing() } }
extension PresentationSizing where Self == PagePresentationSizing { public static var page: PagePresentationSizing { PagePresentationSizing() } }

// MARK: Presenting

private struct PresentationModifier<Presented: View>: ViewModifier {
    let isPresented: Binding<Bool>
    nonisolated(unsafe) let onDismiss: (() -> Void)?
    nonisolated(unsafe) let kind: Presentation.Kind
    nonisolated(unsafe) let view: () -> Presented
    nonisolated init(isPresented: Binding<Bool>, onDismiss: (() -> Void)?, kind: Presentation.Kind, @ViewBuilder view: @escaping () -> Presented) {
        (self.isPresented, self.onDismiss, self.kind, self.view) = (isPresented, onDismiss, kind, view)
    }
    func body(content: Content) -> some View {
        let shows = isPresented.wrappedValue
        PresentingView(content: content, presentation: shows ? Presentation(kind: kind, view: view()) { isPresented.wrappedValue = false } : nil)
            .onChange(of: shows) { _, shows in if !shows { onDismiss?() } }
    }
}
private struct InspectorModifier<Inspector: View>: ViewModifier {
    let isPresented: Binding<Bool>
    nonisolated(unsafe) let view: Inspector
    @Environment(\.horizontalSizeClass) private var width
    nonisolated init(isPresented: Binding<Bool>, view: Inspector) { (self.isPresented, self.view) = (isPresented, view) }
    func body(content: Content) -> some View {
        let isWide = width == .regular, isPresented = isPresented
        HStack(spacing: 0) {
            content.frame(maxWidth: isWide ? .infinity : nil, maxHeight: isWide ? .infinity : nil)
            if isWide, isPresented.wrappedValue {
                Color.separator.frame(width: 0.5).ignoresSafeArea()
                SplitColumn(width: 280, isGlass: false, isBesidePane: false) { view }
            }
        }
        .sheet(isPresented: Binding(get: { !isWide && isPresented.wrappedValue }, set: { isPresented.wrappedValue = $0 })) { view }
    }
}
