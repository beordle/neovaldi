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
        /// Out of something in the window.
        case menu(CGRect, MenuPlace)
    }
    enum MenuPlace { case overControl, besideContent, inMenu }
    let kind: Kind
    let view: any View
    /// Told which way a menu opened.
    var direction: MenuDirection?
    let dismiss: () -> Void
}
/// Whether a menu stands above what it came out of, and whether that is something that scrolls.
@MainActor final class MenuDirection {
    var isAbove = false, isInScroll = false
    nonisolated init() {}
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
    override var pieces: [Piece] { own(content.pieces) }
    override var children: [_ViewNode] { [content] + (presented.map { [$0.node] } ?? []) }
    /// What is presented says nothing to those around the view that presents it.
    override func gather<K: PreferenceKey>(_ key: K.Type, _ value: inout K.Value?) { content.gather(key, &value) }

    override func evaluate() {
        if let content { content.update(view.content, environment) } else {
            content = Content._makeNode(view.content, _NodeContext(graph: graph, parent: self, environment: environment))
        }
        guard let presentation = view.presentation, !environment.isOnlyRead else {
            close()
            return
        }
        let inside = Self.environment(environment, presentation)
        if let presented, presented.node.takes(presentation.view, inside) {
            presented.presentation = presentation
            presented.environment = inside
        } else {
            close()
            let node = PresentedNode(AnyView(presentation.view), _NodeContext(graph: graph, parent: self, environment: inside))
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

/// The view that is presented.
@MainActor final class PresentedNode: _TypedNode<AnyView> {
    private var content: _ViewNode!
    override init(_ view: AnyView, _ context: _NodeContext) {
        super.init(view, context)
        content = makeNode(view.view, _NodeContext(graph: graph, parent: self, environment: environment))
    }
    /// Returns false for a view of another type, which is another presentation.
    func takes(_ view: any View, _ environment: EnvironmentValues) -> Bool {
        self.environment = environment
        return content.update(any: view, environment)
    }
    override var items: [LayoutItem] { content.items }
    override var children: [_ViewNode] { [content] }
    override var isPresented: Bool { true }
}

/// How a presentation is laid out in the window, over what was there before it.
@MainActor final class PresentedItem: LayoutItem {
    let node: PresentedNode
    var presentation: Presentation
    var environment: EnvironmentValues
    private lazy var content = OverlapItem(graph, .top) { [node] in node.items }
    /// Which of its detents a sheet stands at.
    private var detent = 0

    init(_ node: PresentedNode, _ presentation: Presentation, _ environment: EnvironmentValues) {
        self.node = node
        self.presentation = presentation
        self.environment = environment
        super.init(node.graph)
        node.container = container
    }
    private lazy var container = LayoutContainer(graph)
    private var hasCome = false
    /// Whether it shows. It comes with the view that presents it, which something around that may leave out, and then stays also when that goes out of sight.
    func comes() -> Bool {
        hasCome = hasCome || node.parent?.isShown != false
        node.isLeftOut = !hasCome
        return hasCome
    }
    private var isRightToLeft: Bool { environment.layoutDirection == .rightToLeft }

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
            pass.add(elementID("cover"), "view", window, ["background": .string(Color.background.resolved(in: environment).css), "accessibilityCategory": .string("dialog")], isRightToLeft: isRightToLeft, handlers: ["onTap": { _ in }],
                     entering: ["translationY": .number(Double(window.height))]) { [isMirrored = pass.window.isMirrored] cover in
                // The coordinates of the window, or those from its other side.
                let area = cover.window.isMirrored == isMirrored ? area : CGRect(x: window.maxX + window.minX - area.maxX, y: area.minY, width: area.width, height: area.height)
                container.size = offered.replacingUnspecifiedDimensions(by: size)
                cover.safeArea = SafeArea(inner: area.offsetBy(dx: -window.minX, dy: -window.minY), outer: CGRect(origin: .zero, size: window.size))
                content.render(CGRect(x: area.midX - window.minX - size.width / 2, y: area.midY - window.minY - size.height / 2, width: size.width, height: size.height), offered, &cover)
            }
        case .alert:
            let offered = ProposedViewSize(width: min(300, area.width), height: area.height), size = content.measure(offered)
            card(CGRect(x: area.midX - size.width / 2, y: area.midY - size.height / 2, width: size.width, height: size.height), offered, pane(), 34, &pass,
                 entering: ["scaleX": .number(1.1), "scaleY": .number(1.1), "opacity": .number(0)])
        case .menu(let touched, let kind):
            // The engine says where that is from the left, and shifts to the right.
            let anchor = pass.window.inside(touched), side: Double = pass.window.isMirrored ? -1 : 1
            // Its corner lies just outside of that of what it covers.
            let margin: CGFloat = 8, beside: CGFloat = 27, width = min(content.presentationTraits.width ?? 250, area.width - (content.presentationTraits.width == nil ? 2 * beside : 2 * margin))
            let (top, bottom) = switch kind {
            case .overControl: (anchor.minY - 3, anchor.maxY + 3)
            case .besideContent: (anchor.maxY + margin, anchor.minY - margin)
            // Its title lies over the row that it came out of, a little higher.
            case .inMenu: (anchor.minY - 19, anchor.maxY + 19)
            }
            let below = area.maxY - margin - top, above = bottom - area.minY - margin
            let ideal = content.measure(ProposedViewSize(width: width, height: nil)).height
            let isBelow = ideal <= below || below >= above
            presentation.direction?.isAbove = !isBelow
            let height = min(ideal, max(isBelow ? below : above, 44))
            let apart = min(beside, (area.width - width) / 2), x = min(max(anchor.midX - width / 2, area.minX + apart), area.maxX - apart - width)
            let y = isBelow ? top : bottom - height
            // As large as what it comes out of. The same both ways: a pane of glass keeps its shape.
            let least = Double(kind == .inMenu ? 0.9 : min(max(anchor.width / width, anchor.height / height), 0.9))
            let from: [String: AttributeValue] = [
                "scaleX": .number(least), "scaleY": .number(least),
                "translationX": .number(kind == .inMenu ? 0 : side * Double(anchor.midX - x - width / 2)), "translationY": .number(Double(anchor.midY - y - height / 2) * (kind == .inMenu ? 0.1 : 1)),
            ]
            card(CGRect(x: x, y: y, width: width, height: height), ProposedViewSize(width: width, height: height), pane(), 34, goesBackTo: hasMenuOverIt ? (anchor.midX < x + width / 2 ? .topLeading : .topTrailing) : nil, &pass,
                 entering: from.merging(["opacity": .number(0)]) { $1 })
        case .sheet:
            let detents = (content.presentationTraits.detents ?? [.large]).map { $0.height(area.height, window.height - safeArea.bottom) }.sorted()
            detent = min(detent, detents.count - 1)
            let width = min(area.width, 560), height = detents[detent] + safeArea.bottom
            // One that leaves the window behind it in sight floats, a pane of glass. The largest fills it, and its lower corners lie below it.
            let floats = detents[detent] < PresentationDetent.large.height(area.height, window.height), corner: CGFloat = floats ? 35.5 : 38, beside: CGFloat = floats ? 8 : 0
            let frame = CGRect(x: area.midX - width / 2 + beside, y: window.maxY - height, width: width - 2 * beside, height: height + (floats ? -beside : corner))
            // What is on one that floats is laid out as wide as the window, and is as much smaller as the sheet is.
            let scale = width > 0 ? frame.width / width : 1
            let offered = ProposedViewSize(width: width, height: min(detents[detent], frame.height) / scale)
            card(frame, offered, floats ? pane(casting: false) : GlassPaint(tint: Color.card.resolved(in: environment), blur: 4), corner, lowCorner: floats ? 50.5 : corner, scale: scale, &pass,
                 entering: ["translationY": .number(Double(height))],
                 // The sheet itself is dragged, so that nothing lies over the controls at its top.
                 handlers: ["onDrag": { [unowned self] event in
                     guard event.state == 2 else { return }
                     let moved = event.number("deltaY")
                     if moved > 60 { if detent > 0 { move(to: detent - 1) } else if !stays { dismiss() } }
                     if moved < -40, detent < detents.count - 1 { move(to: detent + 1) }
                 }]) { [unowned self] card in
                guard self.content.presentationTraits.showsIndicator ?? (detents.count > 1) else { return }
                card.add(self.elementID("grabber"), "view", CGRect(x: frame.width / 2 - 28.5, y: 6, width: 57, height: 4), [
                    "background": .string(Color.tertiary.resolved(in: self.environment).css), "borderRadius": .number(2), "squircleN": .number(2), "touchEnabled": .bool(false),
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

    /// Whether a menu has opened out of a row of this one.
    private var hasMenuOverIt: Bool {
        guard let index = graph.presented.firstIndex(where: { $0 === self }), index + 1 < graph.presented.count else { return false }
        if case .menu(_, .inMenu) = graph.presented[index + 1].presentation.kind { return true }
        return false
    }
    /// The glass of a menu, an alert and a sheet that floats. Nothing behind it can be read, only its light is seen.
    private func pane(casting castsShadow: Bool = true) -> GlassPaint {
        let tint = environment.colorScheme == .dark ? Color(red: 96 / 255, green: 97 / 255, blue: 103 / 255, opacity: 0.36) : Color(white: 1, opacity: 0.6)
        return GlassPaint(tint: tint.resolved(in: environment), blur: GlassPaint.blur(ofPoints: 12, environment), bevel: 20, refraction: 22, rim: 1,
                          // In the dark there is none to be seen.
                          hasShadow: castsShadow && environment.colorScheme != .dark)
    }
    private func card(_ frame: CGRect, _ offered: ProposedViewSize, _ glass: GlassPaint, _ corner: CGFloat, lowCorner: CGFloat? = nil, scale: CGFloat? = nil, goesBackTo back: UnitPoint? = nil, _ pass: inout RenderPass,
                      entering: [String: AttributeValue], handlers: [String: Element.Handler] = [:], over: @escaping (inout RenderPass) -> Void = { _ in }) {
        let size = content.measure(offered)
        var look = glass.attributes
        switch presentation.kind {
        case .alert: look["accessibilityCategory"] = .string("alert")
        case .sheet, .cover: look["accessibilityCategory"] = .string("dialog")
        case .menu: look["accessibilityNavigation"] = .string("group")
        }
        // A little smaller behind the menu that came out of it, with one corner where it was.
        if let back {
            let side: Double = pass.window.isMirrored ? -1 : 1
            let less = 0.03
            look.merge(["scaleX": .number(1 - less), "scaleY": .number(1 - less), "translationX": .number(side * Double(frame.width * (back.x - 0.5)) * less),
                        "translationY": .number(Double(frame.height * (back.y - 0.5)) * less)]) { $1 }
        }
        look.merge(["borderRadius": lowCorner.map { .string("\(corner) \(corner) \($0) \($0)") } ?? .number(Double(corner)), "slowClipping": .bool(true)]) { _, own in own }
        pass.add(elementID("card"), "LiquidGlassView", frame, look, isRightToLeft: isRightToLeft, handlers: handlers.merging(["onTap": { _ in }]) { given, _ in given }, entering: entering) { card in
            let width = offered.width ?? size.width
            self.container.size = offered.replacingUnspecifiedDimensions(by: size)
            card.container = ContainerShape(shape: UnevenRoundedRectangle(topLeadingRadius: corner, bottomLeadingRadius: lowCorner ?? corner, bottomTrailingRadius: lowCorner ?? corner, topTrailingRadius: corner),
                                            frame: CGRect(origin: .zero, size: frame.size))
            card.safeArea = SafeArea(inner: CGRect(x: 0, y: 0, width: width, height: offered.height ?? size.height), outer: CGRect(origin: .zero, size: CGSize(width: frame.width / (scale ?? 1), height: frame.height / (scale ?? 1))))
            let place = CGRect(x: (width - size.width) / 2, y: 0, width: size.width, height: size.height)
            if case .menu = self.presentation.kind {
                card.add(self.elementID("rows"), "view", place, ["opacity": .number(back == nil ? 1 : 0.5)]) { rows in self.content.render(CGRect(origin: .zero, size: place.size), offered, &rows) }
            } else if let scale {
                let whole = card.safeArea!.outer
                // The engine scales about the middle, and shifts to the right.
                let side: Double = card.window.isMirrored ? -1 : 1
                card.add(self.elementID("content"), "view", whole, [
                    "scaleX": .number(Double(scale)), "scaleY": .number(Double(scale)),
                    "translationX": .number(side * Double((frame.width - whole.width) / 2)), "translationY": .number(Double((frame.height - whole.height) / 2)),
                ]) { self.content.render(place, offered, &$0) }
            } else { content.render(place, offered, &card) }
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
    /// Of a card that opens beside a control, where it holds something else than rows.
    var width: CGFloat?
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
                                  stays: modifier.traits.stays ?? inside.stays, colorScheme: modifier.traits.colorScheme ?? inside.colorScheme, width: modifier.traits.width ?? inside.width)
    }
}
