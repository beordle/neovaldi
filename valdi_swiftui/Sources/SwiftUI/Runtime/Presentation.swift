import Foundation

/// Something shown over the whole window on behalf of a view.
struct Presentation {
    enum Kind {
        /// Comes from the bottom.
        case sheet
        /// Over all of the window.
        case cover
        /// In the middle, and stays until one of its buttons is used.
        case alert
        /// Beside a place in the window.
        case menu(CGRect)
    }
    let kind: Kind
    let view: any View
    let dismiss: () -> Void
}

/// A view and what it presents, while it does.
struct PresentingView<Content: View>: View {
    let content: Content
    let presentation: Presentation?
    var body: Never { fatalError() }
    static func _makeNode(_ view: Self, _ context: _NodeContext) -> _TypedNode<Self> { PresentingNode(view, context) }
}

private final class PresentingNode<Content: View>: _TypedNode<PresentingView<Content>> {
    private var content: _TypedNode<Content>!
    private var presented: PresentedItem?

    override init(_ view: PresentingView<Content>, _ context: _NodeContext) {
        super.init(view, context)
        graph.evaluate(self)
    }
    override var items: [LayoutItem] { content.items }
    override var children: [_ViewNode] { [content] + (presented.map { [$0.node] } ?? []) }

    override func evaluate() {
        if let content { content.update(view.content, environment) } else {
            content = Content._makeNode(view.content, _NodeContext(graph: graph, parent: self, environment: environment))
        }
        guard let presentation = view.presentation else {
            close()
            return
        }
        let inside = Self.environment(environment, presentation)
        if let presented, presented.node.update(any: presentation.view, inside) {
            presented.presentation = presentation
            presented.environment = inside
        } else {
            close()
            let node = makeNode(presentation.view, _NodeContext(graph: graph, parent: self, environment: inside))
            let item = PresentedItem(node, presentation, inside)
            presented = item
            graph.presented.append(item)
            if graph.animation == nil { graph.animation = .snappy(duration: 0.35) }
        }
    }
    private func close() {
        guard let presented else { return }
        presented.node.unmount()
        graph.presented.removeAll { $0 === presented }
        self.presented = nil
    }
    override func unmount() {
        super.unmount()
        close()
    }

    /// What is presented is no part of the text, form or control that presents it.
    private static func environment(_ outer: EnvironmentValues, _ presentation: Presentation) -> EnvironmentValues {
        var values = outer
        (values.font, values.fontWeight, values.foreground, values.lineLimit) = (nil, nil, nil, nil)
        (values.isTintDimmed, values.fontDesign) = (false, nil)
        (values.isInForm, values.isInMenu, values.isEnabled) = (false, false, true)
        values.multilineTextAlignment = .leading
        values.buttonStyle = DefaultButtonStyle()
        values.afterButton = {}
        values.dismiss = DismissAction(action: presentation.dismiss)
        if case .sheet = presentation.kind { values.isInSheet = true } else { values.isInSheet = false }
        return values
    }
}

private enum IsInSheetKey: EnvironmentKey { static let defaultValue = false }
extension EnvironmentValues { var isInSheet: Bool { get { self[IsInSheetKey.self] } set { self[IsInSheetKey.self] = newValue } } }

/// How a presentation is laid out in the window, over what was there before it.
@MainActor final class PresentedItem: LayoutItem {
    let node: _ViewNode
    var presentation: Presentation
    var environment: EnvironmentValues
    private lazy var content = OverlapItem(graph, .top) { [node] in node.items }
    /// Which of its detents a sheet stands at.
    private var detent = 0

    init(_ node: _ViewNode, _ presentation: Presentation, _ environment: EnvironmentValues) {
        self.node = node
        self.presentation = presentation
        self.environment = environment
        super.init(node.graph)
    }

    func render(in window: CGRect, _ safeArea: EdgeInsets, _ pass: inout RenderPass) {
        let area = CGRect(x: window.minX + safeArea.leading, y: window.minY + safeArea.top,
                          width: max(0, window.width - safeArea.leading - safeArea.trailing), height: max(0, window.height - safeArea.top - safeArea.bottom))
        let dismiss = presentation.dismiss, stays = content.presentationTraits.stays ?? false
        var isMenu = false, isAlert = false
        if case .menu = presentation.kind { isMenu = true }
        if case .alert = presentation.kind { isAlert = true }
        // Always hears the tap, so that nothing behind it does.
        pass.add(elementID("scrim"), "view", window, ["background": .string(Color(white: 0, opacity: isMenu ? 0 : environment.colorScheme == .dark ? 0.48 : 0.2).resolved(in: environment).css)],
                 handlers: ["onTap": { _ in if !isAlert, !stays { dismiss() } }], entering: ["opacity": .number(0)])

        switch presentation.kind {
        case .cover:
            let offered = ProposedViewSize(area.size), size = content.measure(offered)
            pass.add(elementID("cover"), "view", window, ["background": .string(Color.background.resolved(in: environment).css), "accessibilityCategory": .string("dialog")], handlers: ["onTap": { _ in }],
                     entering: ["translationY": .number(Double(window.height))]) { cover in
                cover.safeArea = SafeArea(inner: area.offsetBy(dx: -window.minX, dy: -window.minY), outer: CGRect(origin: .zero, size: window.size))
                content.render(CGRect(x: area.midX - window.minX - size.width / 2, y: area.midY - window.minY - size.height / 2, width: size.width, height: size.height), offered, &cover)
            }
        case .alert:
            let offered = ProposedViewSize(width: min(270, area.width), height: area.height), size = content.measure(offered)
            card(CGRect(x: area.midX - size.width / 2, y: area.midY - size.height / 2, width: size.width, height: size.height), offered, .card, 26, &pass,
                 entering: ["scaleX": .number(1.1), "scaleY": .number(1.1), "opacity": .number(0)])
        case .menu(let anchor):
            let margin: CGFloat = 8, width = min(250, area.width - 2 * margin)
            let below = area.maxY - anchor.maxY - 2 * margin, above = anchor.minY - area.minY - 2 * margin
            let ideal = content.measure(ProposedViewSize(width: width, height: nil)).height
            let isBelow = ideal <= below || below >= above
            let height = min(ideal, max(isBelow ? below : above, 44))
            let x = min(max(anchor.midX - width / 2, area.minX + margin), area.maxX - margin - width)
            let y = isBelow ? anchor.maxY + margin : anchor.minY - margin - height
            card(CGRect(x: x, y: y, width: width, height: height), ProposedViewSize(width: width, height: height), .card, 16, &pass,
                 entering: ["scaleX": .number(0.8), "scaleY": .number(0.8), "opacity": .number(0)])
        case .sheet:
            let detents = (content.presentationTraits.detents ?? [.large]).map { $0.height(area.height, window.height - safeArea.bottom) }.sorted()
            detent = min(detent, detents.count - 1)
            let width = min(area.width, 560), height = detents[detent] + safeArea.bottom
            // One that leaves the window behind it in sight floats, a pane of glass. The largest fills it, and its lower corners lie below it.
            let floats = detents[detent] < PresentationDetent.large.height(area.height, window.height), corner: CGFloat = 38, beside: CGFloat = floats ? 8 : 0
            let frame = CGRect(x: area.midX - width / 2 + beside, y: window.maxY - height, width: width - 2 * beside, height: height + (floats ? -beside : corner))
            let offered = ProposedViewSize(width: frame.width, height: min(detents[detent], frame.height))
            card(frame, offered, floats ? .sheet : .card, corner, glass: floats ? 0.82 : 1, &pass,
                 entering: ["translationY": .number(Double(height))],
                 // The sheet itself is dragged, so that nothing lies over the controls at its top.
                 handlers: ["onDrag": { [unowned self] event in
                     guard event.state == 2 else { return }
                     let moved = event.number("deltaY")
                     if moved > 60 { if detent > 0 { move(to: detent - 1) } else if !stays { dismiss() } }
                     if moved < -40, detent < detents.count - 1 { move(to: detent + 1) }
                 }]) { [unowned self] card in
                guard self.content.presentationTraits.showsIndicator ?? (detents.count > 1) else { return }
                card.add(self.elementID("grabber"), "view", CGRect(x: frame.width / 2 - 18, y: 5, width: 36, height: 5), [
                    "background": .string(Color.tertiary.resolved(in: self.environment).css), "borderRadius": .number(2.5), "squircleN": .number(2), "touchEnabled": .bool(false),
                ])
            }
        }
    }

    private func move(to detent: Int) {
        self.detent = detent
        graph.animation = .snappy(duration: 0.35)
        graph.invalidateLayout()
        graph.backend.requestUpdate()
    }

    private func card(_ frame: CGRect, _ offered: ProposedViewSize, _ background: Color, _ corner: CGFloat, glass: Double? = nil, _ pass: inout RenderPass,
                      entering: [String: AttributeValue], handlers: [String: Element.Handler] = [:], over: @escaping (inout RenderPass) -> Void = { _ in }) {
        let size = content.measure(offered)
        var look: [String: AttributeValue] = ["background": .string(background.resolved(in: environment).css)]
        if let opacity = glass { look = GlassPaint(tint: background.opacity(opacity).resolved(in: environment), blur: 4, bevel: opacity < 1 ? 10 : 0, refraction: opacity < 1 ? 10 : 0, rim: opacity < 1 ? 0.6 : 0).attributes }
        switch presentation.kind {
        case .alert: look["accessibilityCategory"] = .string("alert")
        case .sheet, .cover: look["accessibilityCategory"] = .string("dialog")
        case .menu: look["accessibilityNavigation"] = .string("group")
        }
        look.merge(["borderRadius": .number(Double(corner)), "slowClipping": .bool(true)]) { _, own in own }
        pass.add(elementID("card"), glass != nil ? "LiquidGlassView" : "view", frame, look, handlers: handlers.merging(["onTap": { _ in }]) { given, _ in given }, entering: entering) { card in
            let width = offered.width ?? size.width
            card.safeArea = SafeArea(inner: CGRect(x: 0, y: 0, width: width, height: offered.height ?? size.height), outer: CGRect(origin: .zero, size: frame.size))
            content.render(CGRect(x: (width - size.width) / 2, y: 0, width: size.width, height: size.height), offered, &card)
            over(&card)
        }
    }
}

/// What the content of a sheet says about the sheet.
struct PresentationTraits {
    var detents: Set<PresentationDetent>?
    var showsIndicator: Bool?
    /// Whether only the app can close it.
    var stays: Bool?
    /// What the window, or the sheet, is to look like.
    var colorScheme: ColorScheme?
}
public struct PresentationDetent: Hashable, Sendable {
    enum Kind: Hashable, Sendable { case medium, large, height(CGFloat), fraction(CGFloat) }
    let kind: Kind
    public static let medium = PresentationDetent(kind: .medium), large = PresentationDetent(kind: .large)
    public static func height(_ height: CGFloat) -> PresentationDetent { PresentationDetent(kind: .height(height)) }
    public static func fraction(_ fraction: CGFloat) -> PresentationDetent { PresentationDetent(kind: .fraction(fraction)) }
    /// Above the safe area of a window that is `window` high down to there.
    func height(_ room: CGFloat, _ window: CGFloat) -> CGFloat {
        let most = max(room - 10, 0)
        return switch kind {
        case .medium: min((window * 0.505).rounded(), most)
        case .large: most
        case .height(let height): min(max(height, 0), most)
        case .fraction(let fraction): min(max(room * fraction, 0), most)
        }
    }
}
struct PresentationTraitsModifier: PrimitiveModifier {
    let traits: PresentationTraits
    func makeItem(_ inner: LayoutItem, _ node: _ViewNode) -> LayoutItem { PresentationTraitsItem(self, inner, node) }
}
@MainActor private final class PresentationTraitsItem: ModifierItem<PresentationTraitsModifier> {
    override var presentationTraits: PresentationTraits {
        let inside = inner.presentationTraits
        return PresentationTraits(detents: modifier.traits.detents ?? inside.detents, showsIndicator: modifier.traits.showsIndicator ?? inside.showsIndicator,
                                  stays: modifier.traits.stays ?? inside.stays, colorScheme: modifier.traits.colorScheme ?? inside.colorScheme)
    }
}
