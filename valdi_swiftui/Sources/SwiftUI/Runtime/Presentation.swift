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
        /// Buttons that come out of the view.
        case dialog
        /// A pane beside the view, unless the window is too narrow for it.
        case popover(PopoverAttachmentAnchor, Edge?)

        /// Whether it needs to know where the view is.
        var isAnchored: Bool {
            switch self {
            case .dialog, .popover: true
            default: false
            }
        }
    }
    enum MenuPlace {
        case overControl, overBarItem, besideContent, inMenu
        /// Whether its glass is that of the control.
        var coversControl: Bool { self == .overControl || self == .overBarItem }
    }
    let kind: Kind
    let view: any View
    /// Told which way a menu opened.
    var direction: MenuDirection?
    let dismiss: () -> Void
    /// What a touch beside it does, where that is not the same.
    var cancel: (() -> Void)?
    /// What stands over a menu.
    var preview: (any View)?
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
    private let sheet = SheetState()

    override init(_ view: PresentingView<Content>, _ context: _NodeContext) {
        super.init(view, context)
        graph.evaluate(self)
    }
    private var anchored: AnchorItem?
    /// The first of its views, around which it is known where that is, as long as something comes out of it.
    private func anchor(_ item: LayoutItem) -> LayoutItem {
        guard let presented, presented.presentation.kind.isAnchored else { return item }
        if anchored?.inner !== item { anchored = AnchorItem(item) }
        presented.anchor = anchored!.elementID("anchor")
        return anchored!
    }
    override var items: [LayoutItem] {
        let items = content.items
        return items.prefix(1).map(anchor) + items.dropFirst()
    }
    override var pieces: [Piece] {
        var pieces = content.pieces
        if case .item(let item, let node)? = pieces.first { pieces[0] = .item(anchor(item), node) }
        return own(pieces)
    }
    override var children: [_ViewNode] { [content, presented?.node].compactMap { $0 } }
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
        var inside = Self.environment(environment, presentation)
        inside.sheet = sheet
        if let presented, presented.node.takes(Self.scoped(presentation.view), inside) {
            presented.presentation = presentation
            presented.environment = inside
        } else {
            close()
            let node = PresentedNode(AnyView(anyView: Self.scoped(presentation.view)), _NodeContext(graph: graph, parent: self, environment: inside, isApart: true))
            let item = PresentedItem(node, presentation, inside, sheet)
            presented = item
            graph.presented.append(item)
            graph.animateUnlessSet(.snappy(duration: 0.35))
        }
    }
    private static func scoped(_ view: any View) -> any View {
        func open(_ view: some View) -> any View { view.modifier(PageScope()) }
        return open(view)
    }
    private func close() {
        guard let presented else { return }
        presented.node.unmount()
        graph.zooms.open([], by: presented)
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
        if let outside = values.outsideBar { (values.labelStyle, values.colorScheme, values.dynamicTypeSize, values.isInBar, values.isInMiddleOfBar, values.outsideBar) = (outside.labelStyle, outside.colorScheme, outside.dynamicTypeSize, false, false, nil) }
        values.afterButton = {}
        values.dismiss = DismissAction(action: presentation.dismiss)
        (values.searchSlot, values.isChosenPage) = (nil, true)
        (values.tabBar, values.isInTabs, values.searchLead, values.isInGlassColumn, values.isInListColumn) = (nil, false, 0, false, false)
        (values.listSelection, values.selectionMenu, values.editMode, values.scroll, values.refresh) = (nil, nil, nil, ScrollSettings(), nil)
        // A menu is one of the controls of its page: a link in it opens where one beside it would.
        if case .menu = presentation.kind {} else { (values.stack, values.columnLink) = (nil, nil) }
        (values.outerBack, values.moreLink, values.sidebarToggle, values.isPresented) = (nil, nil, nil, true)
        switch presentation.kind {
        // It has the room of a phone, however wide the window is.
        case .sheet, .popover: (values.isInSheet, values.horizontalSizeClass) = (true, .compact)
        default: values.isInSheet = false
        }
        return values
    }
}

/// Tells where a view is that something comes out of.
@MainActor private final class AnchorItem: WrapperItem {
    override func render(_ frame: CGRect, _ proposal: ProposedViewSize, _ pass: inout RenderPass) {
        pass.add(elementID("anchor"), "view", frame, ["touchEnabled": .bool(false)])
        super.render(frame, proposal, &pass)
    }
}
extension Array where Element == SwiftUI.Element {
    /// Where an element is in the window, and how far from there the user has scrolled it. That is not known here, but what was touched last tells it for all that scrolls with it.
    /// Counted as these elements are: with `isMirrored` from the right.
    @MainActor func place(of id: UInt32, touched: (element: UInt32, place: CGRect)?, isMirrored: Bool = false) -> (place: CGRect, scrolled: CGSize)? {
        func path(_ id: UInt32, in elements: [Element]) -> [Element]? {
            for element in elements {
                if element.id == id { return [element] }
                if let inside = path(id, in: element.children) { return [element] + inside }
            }
            return nil
        }
        guard let way = path(id, in: self) else { return nil }
        func place(_ way: [Element]) -> CGRect {
            var coordinates = Coordinates(), place = CGRect.zero
            for element in way {
                func number(_ name: String) -> CGFloat { if case .number(let number) = element.attributes[name] { number } else { 0 } }
                let isFromRight = coordinates.isMirrored != isMirrored
                let frame = CGRect(x: number("left") + number("translationX") * (isFromRight ? -1 : 1), y: number("top") + number("translationY"), width: number("width"), height: number("height"))
                place = coordinates.outside(frame)
                let turns = if case .string(let direction) = element.attributes["direction"] { (direction == "rtl") != isFromRight } else { false }
                coordinates = coordinates.with(Coordinates(origin: CGPoint(x: turns ? frame.maxX : frame.minX, y: frame.minY), isMirrored: turns))
            }
            return place
        }
        let own = place(way)
        guard let scroll = way.last(where: { $0.elementClass == "scroll" }) else { return (own, .zero) }
        if let touched, let other = path(touched.element, in: self), other.contains(where: { $0.id == scroll.id }) {
            let there = place(other)
            return (own, CGSize(width: touched.place.minX - there.minX, height: touched.place.minY - there.minY))
        }
        return (own, way.reduce(CGSize.zero) { moved, element in
            var moved = moved
            if case .number(let x) = element.attributes["contentOffsetX"] { moved.width -= x }
            if case .number(let y) = element.attributes["contentOffsetY"] { moved.height -= y }
            return moved
        })
    }
}

private enum IsInSheetKey: EnvironmentKey { static let defaultValue = false }
private enum NarrowWindowKey: EnvironmentKey { static let defaultValue = false }
/// Whether the window has only the width of a phone. That decides what something presented looks like, wherever it is asked for.
extension EnvironmentValues { var isWindowNarrow: Bool { get { self[NarrowWindowKey.self] } set { self[NarrowWindowKey.self] = newValue } } }
extension EnvironmentValues { var isInSheet: Bool { get { self[IsInSheetKey.self] } set { self[IsInSheetKey.self] = newValue } } }

/// Whether a sheet is still to grow before what is in it scrolls.
@MainActor final class SheetState { fileprivate(set) var growsFirst = false; nonisolated init() {} }
private enum SheetKey: EnvironmentKey { static var defaultValue: SheetState? { nil } }
extension EnvironmentValues { var sheet: SheetState? { get { self[SheetKey.self] } set { self[SheetKey.self] = newValue } } }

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
    override var children: [_ViewNode] { [content].compactMap { $0 } }
    override var isPresented: Bool { true }
}

/// How a presentation is laid out in the window, over what was there before it.
@MainActor final class PresentedItem: LayoutItem {
    let node: PresentedNode
    var presentation: Presentation
    var environment: EnvironmentValues
    let sheet: SheetState
    /// The element that says where it comes out, how far that was scrolled when it came, and where it is now.
    fileprivate(set) var anchor: UInt32?
    private var scrolled: CGSize?, origin: CGRect?
    private lazy var content = OverlapItem(graph, .top) { [node] in node.items }
    private let ground = SideView()
    /// Which of its detents a sheet stands at, how far a finger pulls it down from there, and the largest size that it had.
    private var detent: PresentationDetent?
    private var pull: CGFloat = 0
    private var largest = CGSize.zero
    /// What its content said about it for the last layout.
    private var traits = PresentationTraits()

    init(_ node: PresentedNode, _ presentation: Presentation, _ environment: EnvironmentValues, _ sheet: SheetState) {
        self.node = node
        self.presentation = presentation
        self.environment = environment
        self.sheet = sheet
        super.init(node.graph)
        node.container = container
    }
    private lazy var container = LayoutContainer(graph)
    private var hasCome = false
    /// Whether it shows. It comes with the view that presents it, which something around that may leave out, and then stays also when that goes out of sight.
    func comes() -> Bool {
        hasCome = hasCome || node.parent?.isInPlace != false
        node.isLeftOut = !hasCome
        return hasCome
    }
    private var isRightToLeft: Bool { environment.layoutDirection == .rightToLeft }
    override func unmount() {
        ground.unmount()
        graph.zooms.open([], by: self)
    }
    /// How far a finger has pulled away what grew out of a view and fills the window.
    private var zoomPull: ZoomPull?
    private var zoomDrag = PageDrag()
    /// What a sheet or something over all of the window grows out of, or whether it only fades.
    private var arrival: _NavigationTransitionKind.Kind {
        switch kind {
        case .sheet, .cover: traits.transition?.kind(in: environment) ?? .automatic
        default: .automatic
        }
    }

    /// What it is in this window: in a narrow one its content may say that it is something else.
    private var kind: Presentation.Kind {
        let adaptation = traits.adaptation.map { environment.verticalSizeClass == .compact ? $0.vertical.kind : environment.isWindowNarrow ? $0.horizontal.kind : .automatic } ?? .automatic
        switch (presentation.kind, adaptation) {
        case (.popover, .automatic): return environment.isWindowNarrow ? .sheet : presentation.kind
        case (.popover, .sheet): return .sheet
        case (.popover, .cover), (.sheet, .cover): return .cover
        case (.sheet, .popover): return .sheet
        default: return presentation.kind
        }
    }
    private var zoomKey: MatchKey? { if case .zoom(let key) = arrival { key } else { nil } }
    private func detents(_ area: CGRect, _ window: CGFloat) -> [(detent: PresentationDetent, height: CGFloat)] {
        let heights = (traits.detents ?? []).compactMap { detent in detent.height(area.height, window, environment).map { (detent, $0) } }
        // One that is given no height that it can have here is as high as any sheet.
        return heights.isEmpty ? [(.large, PresentationDetent.most(area.height, below: window - area.height))] : heights.sorted { $0.1 < $1.1 }
    }
    /// Whether what is behind it can still be used.
    private(set) var letsThrough = false
    /// Whether the window behind it lies in its shade. What only comes out beside something leaves the window as it is.
    var shades: Bool { switch kind { case .menu, .dialog, .popover: false; default: !letsThrough } }
    private func updateLetsThrough(_ area: CGRect, _ window: CGFloat) {
        letsThrough = false
        guard case .sheet = kind, let interaction = traits.interaction else { return }
        switch interaction.kind {
        case .enabled: letsThrough = true
        case .upThrough(let highest):
            let all = detents(area, window), now = all.first { $0.detent == (traits.chosen ?? detent) } ?? all[0]
            letsThrough = now.height <= (highest.height(area.height, window, environment) ?? 0) + 0.5
        case .automatic, .disabled: break
        }
    }
    /// The user wants it to go; it may ask first, or stay.
    private func leave() {
        if let asks = traits.asks { return asks() }
        if traits.stays != true { (presentation.cancel ?? presentation.dismiss)() }
    }

    func render(in window: CGRect, _ safeArea: EdgeInsets, _ pass: inout RenderPass) {
        let area = CGRect(x: window.minX + safeArea.leading, y: window.minY + safeArea.top,
                          width: max(0, window.width - safeArea.leading - safeArea.trailing), height: max(0, window.height - safeArea.top - safeArea.bottom))
        traits = content.presentationTraits
        let kind = kind
        updateLetsThrough(area, window.height - safeArea.bottom)
        // The view is drawn already, and has to go out of sight.
        if graph.zooms.open(zoomKey.map { [$0] } ?? [], by: self) { graph.layOutAgain() }
        origin = anchor.flatMap { pass.elements.place(of: $0, touched: graph.lastTouch.map { ($0.element, pass.window.inside($0.place)) }, isMirrored: pass.window.isMirrored) }.map { found in
            let moved = scrolled ?? found.scrolled
            scrolled = moved
            return found.place.offsetBy(dx: moved.width, dy: moved.height)
        }
        // A screen reader, and a test, only gets at what a finger gets at: nothing that is behind.
        if !letsThrough { for index in pass.elements.indices { (pass.elements[index].attributes["accessibilityNavigation"], pass.elements[index].isBehind) = (.string("ignored"), true) } }
        let isAlert = if case .alert = kind { true } else { false }
        // Always hears the tap, so that nothing behind it does.
        if !letsThrough {
            pass.add(elementID("scrim"), "view", window, ["background": .string(Color(white: 0, opacity: !shades ? 0 : environment.colorScheme == .dark ? 0.48 : 0.2).resolved(in: environment).css)],
                     handlers: ["onTap": { [unowned self] _ in if !isAlert { leave() } }], entering: ["opacity": .number(0)], leaving: going(["opacity": .number(0)]))
        }

        switch kind {
        case .cover:
            let offered = ProposedViewSize(area.size), size = content.measure(offered)
            let look: [String: AttributeValue] = ["background": .string((traits.background == nil ? Color.background : .clear).resolved(in: environment).css), "accessibilityCategory": .string("dialog")]
            func show(_ pass: inout RenderPass, _ frame: CGRect, handlers: [String: Element.Handler], away: [String: AttributeValue]?) {
                pass.add(elementID("cover"), "view", frame, look, isRightToLeft: isRightToLeft, handlers: handlers, entering: away ?? [:], leaving: away.map(going)) { [isMirrored = pass.window.isMirrored] cover in
                    // The coordinates of the window, or those from its other side.
                    let area = cover.window.isMirrored == isMirrored ? area : CGRect(x: window.maxX + window.minX - area.maxX, y: area.minY, width: area.width, height: area.height)
                    container.size = offered.replacingUnspecifiedDimensions(by: size)
                    drawGround(window.size, &cover)
                    cover.safeArea = SafeArea(inner: area.offsetBy(dx: -window.minX, dy: -window.minY), outer: CGRect(origin: .zero, size: window.size))
                    content.render(CGRect(x: area.midX - window.minX - size.width / 2, y: area.midY - window.minY - size.height / 2, width: size.width, height: size.height), offered, &cover)
                }
            }
            switch arrival {
            case .zoom(let key):
                let size = window.size, isMirrored = pass.window.isMirrored
                pass.addZoomed(self, window, key, zoomPull, handlers: ["onTap": { _ in }, "onDrag": { [unowned self] event in
                    let (next, ends, goes) = ZoomPull.after(event, zoomPull, &zoomDrag, size, isMirrored: isMirrored)
                    guard next != zoomPull else { return }
                    zoomPull = next
                    // Back again, unless it goes: it may ask first.
                    if ends { graph.moveLayout(ZoomFlight.animation) } else { graph.invalidatePlaces() }
                    if goes { withAnimation(ZoomFlight.animation) { leave() } }
                }], owner: self) { show(&$0, CGRect(origin: .zero, size: size), handlers: [:], away: nil) }
            case .crossFade: show(&pass, window, handlers: ["onTap": { _ in }], away: ["opacity": .number(0)])
            case .automatic: show(&pass, window, handlers: ["onTap": { _ in }], away: ["translationY": .number(Double(window.height))])
            }
        case .alert:
            let offered = ProposedViewSize(width: min(300, area.width), height: area.height), size = content.measure(offered)
            card(CGRect(x: area.midX - size.width / 2, y: area.midY - size.height / 2, width: size.width, height: size.height), offered, pane(), 34, &pass,
                 entering: ["scaleX": .number(1.1), "scaleY": .number(1.1), "opacity": .number(0)])
        case .menu(let touched, let kind):
            // The engine says where that is from the left.
            var anchor = pass.window.inside(touched)
            if var preview = presentation.preview {
                // A card, unless the view says what shape it has.
                var card: [String: AttributeValue] = ["background": .string(Color.card.resolved(in: environment).css), "borderRadius": .number(26), "slowClipping": .bool(true), "boxShadow": .string("0 8 30 rgba(0, 0, 0, 0.25)")]
                if let shape = node.parent?.items.first?.contentShape(.contextMenuPreview) { (preview, card) = (AnyView(preview).background(Color.card).clipShape(AnyShape(shape)).shadow(color: .black.opacity(0.25), radius: 15, y: 8), [:]) }
                // The menu comes out of the preview as it would of the view.
                let room = CGSize(width: area.width - 2 * 27, height: area.height * 0.5), item = ground.item(preview, .center, node, token: node.parent?.evaluations), offered = ProposedViewSize(room), size = item.measure(offered)
                let low = min(max(anchor.midY - size.height / 2, area.minY + 8), max(area.maxY - size.height - min(content.measure(ProposedViewSize(width: menuWidth, height: nil)).height, area.height * 0.4) - 16, area.minY + 8))
                let place = CGRect(x: min(max(anchor.midX - size.width / 2, area.minX + 27), area.maxX - 27 - size.width), y: low, width: size.width, height: size.height)
                pass.add(elementID("preview"), "view", place, card,
                         handlers: ["onTap": { _ in }], entering: ["scaleX": .number(0.8), "scaleY": .number(0.8), "opacity": .number(0)], leaving: going(["scaleX": .number(0.8), "scaleY": .number(0.8), "opacity": .number(0)])) { item.render(CGRect(origin: .zero, size: size), offered, &$0) }
                anchor = place
            }
            // Its corner lies just outside of that of what it covers.
            let margin: CGFloat = 8, beside: CGFloat = 27, width = min(traits.width ?? menuWidth, area.width - (traits.width == nil ? 2 * beside : 2 * margin))
            let (top, bottom) = switch kind {
            case .overControl: (anchor.minY - 3, anchor.maxY + 3)
            case .overBarItem: (anchor.minY, anchor.maxY)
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
            let least = kind == .inMenu ? 0.9 : min(max(anchor.width / width, anchor.height / height), 0.9)
            card(CGRect(x: x, y: y, width: width, height: height), ProposedViewSize(width: width, height: height), pane(), 34, goesBackTo: hasMenuOverIt ? (anchor.midX < x + width / 2 ? .topLeading : .topTrailing) : nil, &pass,
                 entering: comingOut(of: anchor, CGRect(x: x, y: y, width: width, height: height), least, isInMenu: kind == .inMenu, pass))
        case .dialog:
            let anchor = origin ?? CGRect(x: area.midX, y: area.midY, width: 0, height: 0), width = min(270, area.width - 32), size = content.measure(ProposedViewSize(width: width, height: nil))
            showBeside(anchor, CGSize(width: width, height: min(size.height, area.height - 16)), nil, area, &pass)
        case .popover(let attachment, let edge):
            let size = content.measure(.unspecified), room = area.insetBy(dx: 10, dy: 10)
            showBeside(attachment.place(on: origin ?? area), CGSize(width: min(max(size.width, 44), room.width), height: min(max(size.height, 44), room.height)), edge, area, &pass)
        case .sheet:
            if !environment.isWindowNarrow, traits.detents == nil { showWideSheet(area, &pass) } else { showSheet(window, area, safeArea.bottom, &pass) }
        }
        // Some views are only made, or chosen, once their place is known.
        if !content.presentationTraits.isLike(traits) { graph.layOutAgain() }
    }
    private func comingOut(of anchor: CGRect, _ frame: CGRect, _ least: CGFloat, isInMenu: Bool = false, _ pass: RenderPass) -> [String: AttributeValue] {
        // The engine shifts to the right.
        let side: Double = pass.window.isMirrored ? -1 : 1
        return ["scaleX": .number(Double(least)), "scaleY": .number(Double(least)), "opacity": .number(0),
         "translationX": .number(isInMenu ? 0 : side * Double(anchor.midX - frame.midX)), "translationY": .number(Double(anchor.midY - frame.midY) * (isInMenu ? 0.1 : 1))]
    }
    /// Next to what it comes out of, on the side that `edge` names or that has room for it; over the middle of it, if none has.
    private func showBeside(_ anchor: CGRect, _ size: CGSize, _ edge: Edge?, _ area: CGRect, _ pass: inout RenderPass) {
        let gap: CGFloat = 8, room = area.insetBy(dx: gap, dy: gap)
        func place(_ edge: Edge) -> CGRect {
            switch edge {
            case .top: CGRect(x: anchor.midX - size.width / 2, y: anchor.minY - gap - size.height, width: size.width, height: size.height)
            case .bottom: CGRect(x: anchor.midX - size.width / 2, y: anchor.maxY + gap, width: size.width, height: size.height)
            case .leading: CGRect(x: anchor.minX - gap - size.width, y: anchor.midY - size.height / 2, width: size.width, height: size.height)
            case .trailing: CGRect(x: anchor.maxX + gap, y: anchor.midY - size.height / 2, width: size.width, height: size.height)
            }
        }
        func fits(_ edge: Edge) -> Bool {
            let place = place(edge)
            return edge == .top || edge == .bottom ? place.minY >= room.minY && place.maxY <= room.maxY : place.minX >= room.minX && place.maxX <= room.maxX
        }
        let order: [Edge] = (edge.map { [$0] } ?? []) + [.bottom, .top, .trailing, .leading]
        var frame = order.first(where: fits).map(place) ?? CGRect(x: anchor.midX - size.width / 2, y: anchor.midY - size.height / 2, width: size.width, height: size.height)
        frame.origin.x = min(max(frame.minX, room.minX), max(room.maxX - size.width, room.minX))
        frame.origin.y = min(max(frame.minY, room.minY), max(room.maxY - size.height, room.minY))
        let least = min(max(anchor.width / max(size.width, 1), anchor.height / max(size.height, 1), 0.2), 0.9)
        card(frame, ProposedViewSize(size), pane(), traits.corner ?? 34, &pass, entering: comingOut(of: anchor, frame, least, pass))
    }

    // MARK: Sheets

    /// In the middle of a wide window, as large as it wants to be.
    private func showWideSheet(_ area: CGRect, _ pass: inout RenderPass) {
        sheet.growsFirst = false
        let sizing: any PresentationSizing = traits.sizing ?? AutomaticPresentationSizing(), root = PresentationSizingRoot { [content] in content.measure($0) }
        let proposed = sizing.proposedSize(for: root, context: PresentationSizingContext()), ideal = proposed.width == nil || proposed.height == nil ? content.measure(proposed) : .zero
        var size = CGSize(width: proposed.width ?? ideal.width, height: proposed.height ?? ideal.height)
        if sizing._sticky.horizontal { size.width = max(size.width, largest.width) }
        if sizing._sticky.vertical { size.height = max(size.height, largest.height) }
        largest = size
        size = CGSize(width: min(size.width, area.width - 40), height: min(size.height, area.height - 40))
        card(CGRect(x: area.midX - size.width / 2, y: area.midY - size.height / 2, width: size.width, height: size.height), ProposedViewSize(size), GlassPaint(tint: Color.card.resolved(in: environment), blur: 4), traits.corner ?? 38, &pass,
             entering: ["translationY": .number(Double(area.height))])
    }
    private func showSheet(_ window: CGRect, _ area: CGRect, _ low: CGFloat, _ pass: inout RenderPass) {
        let all = detents(area, window.height - low), most = all.last!.height, least = all[0].height
        let index = all.firstIndex { $0.detent == (traits.chosen ?? detent) } ?? 0, rest = all[index].height
        detent = all[index].detent
        sheet.growsFirst = index < all.count - 1 && traits.scrollsFirst != true
        // It grows and shrinks with a finger, and past either end it resists or goes away.
        let wanted = rest - pull, now = min(max(wanted, least), most), over = wanted > most ? (wanted - most) * 0.1 : 0, under = wanted < least ? (least - wanted) * (traits.stays == true || traits.asks != nil ? 0.2 : 1) : 0
        let width = min(area.width, 560), height = now + over + low, full = PresentationDetent.most(area.height, below: window.height - low - area.height)
        // One that leaves the window behind it in sight floats, a pane of glass. The largest fills it, and its lower corners lie below it.
        let floats = now < full, corner: CGFloat = traits.corner ?? (floats ? 35.5 : 38), beside: CGFloat = floats ? 8 : 0
        let frame = CGRect(x: area.midX - width / 2 + beside, y: window.maxY - height + under, width: width - 2 * beside, height: height + (floats ? -beside : corner))
        // What is on one that floats is laid out as wide as the window, and is as much smaller as the sheet is.
        let scale = width > 0 ? frame.width / width : 1
        let offered = ProposedViewSize(width: width, height: min(now, frame.height) / scale)
        card(frame, offered, floats ? pane(casting: false) : GlassPaint(tint: Color.card.resolved(in: environment), blur: 4), corner, lowCorner: floats ? max(50.5, corner) : corner, scale: scale, &pass,
             entering: ["translationY": .number(Double(height))],
             // The sheet itself is dragged, so that nothing lies over the controls at its top.
             handlers: ["onDrag": { [unowned self] event in
                 guard event.state == 2 else {
                     pull = CGFloat(event.number("deltaY"))
                     return graph.invalidatePlaces()
                 }
                 pull = 0
                 let moved = CGFloat(event.number("deltaY")), end = rest - moved - CGFloat(event.number("velocityY")) * 0.12
                 // To the nearest of its heights, or away; and a short pull is enough for the next one.
                 var next = all.indices.min { abs(all[$0].height - end) < abs(all[$1].height - end) }!
                 var goes = end < least / 2
                 if next == index, !goes { if moved > 60 { if index > 0 { next = index - 1 } else { goes = true } } else if moved < -40 { next = min(index + 1, all.count - 1) } }
                 graph.moveLayout(.snappy(duration: 0.35))
                 if goes, traits.stays != true || traits.asks != nil { leave() } else { move(to: all[next].detent) }
             }]) { [unowned self] card in
            guard traits.showsIndicator ?? (all.count > 1) else { return }
            card.add(self.elementID("grabber"), "view", CGRect(x: frame.width / 2 - 28.5, y: 6, width: 57, height: 4), [
                "background": .string(Color.tertiary.resolved(in: self.environment).css), "borderRadius": .number(2), "squircleN": .number(2), "touchEnabled": .bool(false),
            ])
        }
    }
    private func move(to detent: PresentationDetent) {
        guard detent != self.detent else { return }
        self.detent = detent
        if let selection = traits.selection { withAnimation(.snappy(duration: 0.35)) { selection.wrappedValue = detent } }
    }
    private func drawGround(_ size: CGSize, _ pass: inout RenderPass) {
        guard let (view, owner) = traits.background else { return }
        // It fills what is presented, to its edges.
        pass.safeArea = nil
        let offered = ProposedViewSize(size)
        ground.item(view, .center, owner ?? node).render(CGRect(origin: .zero, size: size), offered, &pass)
    }

    /// Whether a menu has opened out of a row of this one.
    private var hasMenuOverIt: Bool {
        guard let index = graph.presented.firstIndex(where: { $0 === self }), index + 1 < graph.presented.count else { return false }
        if case .menu(_, .inMenu) = graph.presented[index + 1].presentation.kind { return true }
        return false
    }
    /// In the largest sizes of text a word may not find room in the width that menus have otherwise.
    private var menuWidth: CGFloat {
        let width: CGFloat = 250
        return environment.dynamicTypeSize.isAccessibilitySize ? max(width, content.measure(.unspecified).width.rounded(.up)) : width
    }
    /// The glass of a menu, an alert and a sheet that floats. Nothing behind it can be read, only its light is seen.
    private func pane(casting castsShadow: Bool = true) -> GlassPaint {
        let isDark = environment.colorScheme == .dark, tint = isDark ? Color(red: 96 / 255, green: 97 / 255, blue: 103 / 255, opacity: 0.36) : Color(white: 1, opacity: 0.6)
        return GlassPaint(tint: tint.resolved(in: environment), blur: GlassPaint.blur(ofPoints: 12, environment), bevel: 20, refraction: 22, rim: isDark ? 1 : GlassPaint.brightRim,
                          // In the dark there is none to be seen.
                          hasShadow: castsShadow && !isDark, isBright: !isDark)
    }
    private func going(_ attributes: [String: AttributeValue]) -> Element.Leaving { Element.Leaving(attributes: attributes, animation: .snappy(duration: 0.35), owner: self) }
    private func card(_ frame: CGRect, _ offered: ProposedViewSize, _ glass: GlassPaint, _ corner: CGFloat, lowCorner: CGFloat? = nil, scale: CGFloat? = nil, goesBackTo back: UnitPoint? = nil, _ pass: inout RenderPass,
                      entering: [String: AttributeValue], handlers: [String: Element.Handler] = [:], over: @escaping (inout RenderPass) -> Void = { _ in }) {
        let size = content.measure(offered)
        let hasGround = traits.background != nil
        let kindIsAlert = if case .alert = kind { true } else { false }
        var look = hasGround ? [:] : glass.attributes
        switch kind {
        case .alert, .dialog: look["accessibilityCategory"] = .string("alert")
        case .sheet, .cover, .popover: look["accessibilityCategory"] = .string("dialog")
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
        // An alert comes from a little nearer, and fades out where it is.
        var entering = entering, away = kindIsAlert ? ["opacity": .number(0)] : entering
        if case .crossFade = arrival { (entering, away) = (["opacity": .number(0)], ["opacity": .number(0)]) }
        if case .zoom(let key) = arrival {
            return pass.addZoomed(self, frame, corner: min(corner, lowCorner ?? corner), key, nil, owner: self) { show(&$0, CGRect(origin: .zero, size: frame.size), [:], nil) }
        }
        show(&pass, frame, entering, going(away))
        func show(_ pass: inout RenderPass, _ frame: CGRect, _ entering: [String: AttributeValue], _ leaving: Element.Leaving?) {
            pass.add(elementID(hasGround ? "plain card" : "card"), hasGround ? "view" : "LiquidGlassView", frame, look, isRightToLeft: isRightToLeft, handlers: handlers.merging(["onTap": { _ in }]) { given, _ in given }, entering: entering, leaving: leaving) { card in
                if hasGround { drawGround(frame.size, &card) }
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
}

/// What the content of a sheet says about the sheet.
struct PresentationTraits {
    var detents: Set<PresentationDetent>?
    /// The detent that the app wants, and how it is told of another.
    var chosen: PresentationDetent?, selection: Binding<PresentationDetent>?
    var showsIndicator: Bool?
    /// Whether only the app can close it.
    var stays: Bool?
    /// What the window, or the sheet, is to look like.
    var colorScheme: ColorScheme?
    /// Of a card that opens beside a control, where it holds something else than rows.
    var width: CGFloat?
    /// How it comes and goes.
    var transition: _NavigationTransitionKind?
    var background: (view: any View, owner: _ViewNode?)?
    var corner: CGFloat?
    var interaction: PresentationBackgroundInteraction?
    /// Whether what is in it scrolls before it grows.
    var scrollsFirst: Bool?
    var adaptation: (horizontal: PresentationAdaptation, vertical: PresentationAdaptation)?
    var sizing: (any PresentationSizing)?
    /// Asks the user before it goes.
    var asks: (() -> Void)?

    /// What these leave open, the others say.
    func over(_ other: PresentationTraits) -> PresentationTraits {
        PresentationTraits(detents: detents ?? other.detents, chosen: chosen ?? other.chosen, selection: selection ?? other.selection, showsIndicator: showsIndicator ?? other.showsIndicator, stays: stays ?? other.stays, colorScheme: colorScheme ?? other.colorScheme, width: width ?? other.width,
                           transition: transition ?? other.transition, background: background ?? other.background, corner: corner ?? other.corner, interaction: interaction ?? other.interaction, scrollsFirst: scrollsFirst ?? other.scrollsFirst,
                           adaptation: adaptation ?? other.adaptation, sizing: sizing ?? other.sizing, asks: asks ?? other.asks)
    }
    /// Whether a sheet is the same with either, as far as they can be compared.
    func isLike(_ other: PresentationTraits) -> Bool {
        func flags(_ traits: PresentationTraits) -> [Bool?] { [traits.showsIndicator, traits.stays, traits.scrollsFirst, traits.background == nil, traits.interaction == nil, traits.adaptation == nil, traits.sizing == nil, traits.asks == nil] }
        return flags(self) == flags(other) && transition?.known == other.transition?.known && detents == other.detents && chosen == other.chosen && width == other.width && corner == other.corner && colorScheme == other.colorScheme
    }
}
public protocol CustomPresentationDetent {
    typealias Context = PresentationDetent.Context
    static func height(in context: Context) -> CGFloat?
}
public struct PresentationDetent: Hashable, Sendable {
    enum Kind: Hashable, Sendable {
        case medium, large, height(CGFloat), fraction(CGFloat), custom(ObjectIdentifier)
    }
    let kind: Kind
    private var custom: (@Sendable (Context) -> CGFloat?)?
    private init(_ kind: Kind) { self.kind = kind }
    public static let medium = PresentationDetent(.medium), large = PresentationDetent(.large)
    public static func height(_ height: CGFloat) -> PresentationDetent { PresentationDetent(.height(height)) }
    public static func fraction(_ fraction: CGFloat) -> PresentationDetent { PresentationDetent(.fraction(fraction)) }
    public static func custom<D: CustomPresentationDetent>(_ type: D.Type) -> PresentationDetent {
        var detent = PresentationDetent(.custom(ObjectIdentifier(type)))
        detent.custom = { D.height(in: $0) }
        return detent
    }
    public static func == (a: Self, b: Self) -> Bool { a.kind == b.kind }
    public func hash(into hasher: inout Hasher) { hasher.combine(kind) }

    @dynamicMemberLookup public struct Context {
        let environment: EnvironmentValues
        public let maxDetentValue: CGFloat
        public subscript<T>(dynamicMember keyPath: KeyPath<EnvironmentValues, T>) -> T { environment[keyPath: keyPath] }
    }
    /// How high the largest one is in so much room.
    /// A sheet begins below what the system shows at the top of the window, or a little below a window without that.
    static func most(_ room: CGFloat, below top: CGFloat) -> CGFloat { max(room - max(10 - top, 0), 0) }
    /// Above the safe area of a window that is `window` high down to there. A custom one may have none here.
    func height(_ room: CGFloat, _ window: CGFloat, _ environment: EnvironmentValues) -> CGFloat? {
        let most = Self.most(room, below: window - room)
        return switch kind {
        case .medium: min((window * 0.505).rounded(), most)
        case .large: most
        case .height(let height): min(max(height, 0), most)
        case .fraction(let fraction): min(max(room * fraction, 0), most)
        case .custom: custom?(Context(environment: environment, maxDetentValue: most)).map { min(max($0, 0), most) }
        }
    }
}
struct PresentationTraitsModifier: PrimitiveModifier {
    let traits: PresentationTraits
    func makeItem(_ inner: LayoutItem, _ node: _ViewNode) -> LayoutItem { PresentationTraitsItem(self, inner, node) }
}
@MainActor private final class PresentationTraitsItem: ModifierItem<PresentationTraitsModifier> {
    override var presentationTraits: PresentationTraits {
        var own = modifier.traits
        own.background?.owner = node
        return own.over(inner.presentationTraits)
    }
}
