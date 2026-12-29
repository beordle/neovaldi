import Foundation

/// The rows of a column that turns: how many there are, which one is chosen, and how one is drawn.
@MainActor struct WheelRows {
    var count: Int
    /// Goes on from the last to the first. Only for more rows than can be seen at once.
    var isEndless = false
    /// The number that the first row has among all there could be. When it changes, the same rows have moved along.
    var base = 0
    var selected: Int?
    var select: (Int) -> Void
    /// What a screen reader calls the column, and what it has chosen.
    var name = "", value = ""
    var idealWidth: CGFloat
    /// Draws the row at its place with these attributes on its element, which `absolute` tells from others in sight.
    var draw: (_ wheel: WheelItem, _ index: Int, _ absolute: Int, _ place: CGRect, _ look: [String: AttributeValue], _ touched: @escaping Element.Handler, _ pass: inout RenderPass) -> Void
}

/// A column that turns under a finger and comes to rest on one of its rows, which it chooses.
///
/// The engine scrolls a flat list. What makes it a wheel is how far each row is pushed to the middle and flattened, and that
/// follows from where the list is, which the engine tells with every step.
@MainActor final class WheelItem: LayoutItem {
    static let row: CGFloat = 32, height: CGFloat = 216
    private let read: () -> WheelRows
    private let environment: () -> EnvironmentValues
    init(_ graph: ViewGraph, _ environment: @escaping () -> EnvironmentValues, _ read: @escaping () -> WheelRows) {
        self.read = read
        self.environment = environment
        super.init(graph)
    }
    /// The row in the middle when the wheel is at rest, counted through all rounds.
    private var rest: Int?
    private var base = 0
    private var offset: CGFloat = 0, wanted: CGFloat = 0, isAnimated = false, isNudged = false

    override func computeSize(_ proposal: ProposedViewSize) -> CGSize {
        CGSize(width: proposal.width.map { max($0, 0) } ?? read().idealWidth, height: min(max(proposal.height ?? Self.height, Self.row), Self.height))
    }
    /// Enough rounds that a finger does not get to the end of them, and few enough that the engine still knows a place among them exactly.
    private func rounds(_ rows: WheelRows) -> Int { rows.isEndless ? max(3000 / max(rows.count, 1), 3) : 1 }
    private func nearest(_ index: Int, _ rows: WheelRows) -> Int {
        guard rows.isEndless else { return index }
        let from = rest ?? rounds(rows) / 2 * rows.count, round = from - (from % rows.count + rows.count) % rows.count + index
        let choices = [round - rows.count, round, round + rows.count].filter { $0 >= 0 && $0 < rounds(rows) * rows.count }
        return choices.min { abs($0 - from) < abs($1 - from) } ?? index
    }
    private func move(to row: Int, animated: Bool) {
        rest = row
        // The engine takes a value that it was given before for no change: a hundredth of a point makes it another.
        isNudged.toggle()
        wanted = CGFloat(row) * Self.row + (isNudged && animated ? 0.01 : 0)
        isAnimated = animated
        if !animated { offset = wanted }
    }
    private func settle(at place: CGFloat) {
        let rows = read(), all = rounds(rows) * rows.count
        guard all > 0 else { return }
        move(to: min(max(Int((place / Self.row).rounded()), 0), all - 1), animated: true)
        let index = rest! % rows.count
        if index != rows.selected { rows.select(index) }
        changed()
    }
    private func changed() {
        graph.invalidateLayout()
        graph.backend.requestUpdate()
    }

    override func render(_ frame: CGRect, _ proposal: ProposedViewSize, _ pass: inout RenderPass) {
        let rows = read(), environment = environment(), all = rounds(rows) * rows.count
        guard rows.count > 0 else { return }
        if base != rows.base, let old = rest {
            let new = old + base - rows.base
            // What it stood at is still in sight, or it is far away and nothing turns there.
            if 0..<all ~= new { move(to: new, animated: false) } else { rest = nil }
        }
        base = rows.base
        if let selected = rows.selected {
            // Also after a choice that was not taken: then the wheel turns back.
            if rest.map({ $0 % rows.count != selected || $0 >= all }) ?? true { move(to: nearest(selected, rows), animated: rest != nil) }
        } else if let rest, rest >= all { move(to: all - 1, animated: false) } else if rest == nil { rest = 0 }
        let row = Self.row, above = (frame.height - row) / 2, radius = Self.height / 2
        // In the flow, not absolute: the engine takes the size of what scrolls from it.
        var document = RenderPass()
        document.add(elementID("document"), "view", CGRect(x: 0, y: 0, width: frame.width, height: CGFloat(all) * row + 2 * above)) { inside in
            let middle = Int((offset / row).rounded()), inSight = 5
            for absolute in max(middle - inSight, 0)...max(min(middle + inSight, all - 1), max(middle - inSight, 0)) where absolute < all {
                let distance = CGFloat(absolute) * row - offset, angle = distance / radius
                guard abs(angle) < .pi / 2 else { continue }
                let flat = Double(cos(angle)), apart = Double(min(abs(distance) / row, 1))
                rows.draw(self, absolute % rows.count, absolute, CGRect(x: 0, y: above + CGFloat(absolute) * row, width: frame.width, height: row), [
                    "scaleY": .number(flat), "translationY": .number(Double(radius * sin(angle) - distance)), "opacity": .number(1 - apart + apart * 0.6 * flat),
                    "accessibilityNavigation": .string("ignored"),
                ], { [weak self] _ in self?.settle(at: CGFloat(absolute) * row) }, &inside)
            }
        }
        document.elements[0].attributes["position"] = .string("relative")
        pass.add(elementID("wheel"), "scroll", frame, [
            "showsVerticalScrollIndicator": .bool(false), "contentOffsetY": .number(Double(wanted)), "contentOffsetAnimated": .bool(isAnimated),
            "touchEnabled": .bool(environment.isEnabled), "opacity": .number(environment.isEnabled ? 1 : 0.4),
            "accessibilityCategory": .string("input"), "accessibilityLabel": .string(rows.name), "accessibilityValue": .string(rows.value),
            "accessibilityStateDisabled": .bool(!environment.isEnabled),
        ], handlers: [
            "onScroll": { [weak self] event in
                guard let self else { return }
                offset = event.number("y")
                changed()
            },
            // Where it would have come to rest by itself, or nearly.
            "onDragEnd": { [weak self] event in self?.settle(at: event.number("y") + event.number("velocityY") * 0.25) },
            "onScrollEnd": { [weak self] event in
                guard let self, let rest else { return }
                let place = event.number("y")
                if abs(place - CGFloat(rest) * row) > 0.5 { settle(at: place) }
            },
        ]) { $0.elements = document.elements }
    }
}

/// A wheel of texts.
struct TextWheel: View {
    let name: String
    let count: Int
    var isEndless = false
    var base = 0
    let selected: Int
    var alignment = TextAlignment.center
    /// The longest of its texts, which the column has room for.
    let longest: String
    let text: @MainActor (Int) -> String
    var isOff: @MainActor (Int) -> Bool = { _ in false }
    let select: @MainActor (Int) -> Void
    static let font = Font.system(size: 22)

    var body: Never { fatalError() }
    static func _makeNode(_ view: Self, _ context: _NodeContext) -> _TypedNode<Self> {
        LeafNode(view, context) { node in
            WheelItem(node.graph, { [unowned node] in node.environment }) { [unowned node, unowned graph = node.graph] in
                let view = node.view, environment = node.environment
                let size = graph.backend.measureText(view.longest, font: font.attribute, maxWidth: nil, maxLines: 1, letterSpacing: 0).size
                return WheelRows(count: view.count, isEndless: view.isEndless, base: view.base, selected: view.selected, select: view.select, name: view.name,
                                 value: view.text(view.selected), idealWidth: size.width + 20) { wheel, index, absolute, place, look, touched, pass in
                    // The same elements over and over: a wheel shows few of its rows.
                    let slot = absolute % 16, height = size.height, room = place.insetBy(dx: view.alignment == .center ? 0 : 10, dy: (place.height - height) / 2)
                    pass.add(wheel.elementID("row \(slot)"), "view", place, look, handlers: ["onTap": touched]) {
                        $0.add(wheel.elementID("text \(slot)"), "label", CGRect(x: room.minX, y: room.minY - place.minY, width: room.width, height: height), [
                            "value": .string(view.text(index)), "font": .string(font.attribute), "numberOfLines": .number(1),
                            "color": .string((view.isOff(index) ? Color.tertiary : .primary).resolved(in: environment).css),
                            "textAlign": .string(view.alignment == .center ? "center" : view.alignment == .leading ? "left" : "right"),
                        ])
                    }
                }
            }
        }
    }
}

/// Behind the row in the middle of all wheels side by side.
struct WheelBand: View {
    var body: some View { RoundedRectangle(cornerRadius: 9).fill(Color.faintFill).frame(height: WheelItem.row + 2).allowsHitTesting(false) }
}
