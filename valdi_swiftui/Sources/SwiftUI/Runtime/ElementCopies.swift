import Foundation

/// What a layout has drawn once, drawn again elsewhere: the shadow of a view, its mirror image, the second of a canvas's symbols.
/// The views are not made again for it, so they have one state and appear once. A copy only shows: no finger and no screen reader
/// gets at it. Each thing keeps its number as long as what it is a copy of does.
@MainActor final class ElementCopies {
    private struct Key: Hashable { let of: UInt32; let isAround: Bool }
    private unowned let graph: ViewGraph
    private var before: [Key: UInt32] = [:], now: [Key: UInt32] = [:]
    init(_ graph: ViewGraph) { self.graph = graph }

    /// Before the copies of a layout.
    func begin() { (before, now) = (now, [:]) }
    private func number(_ key: Key) -> UInt32 {
        let number = before[key] ?? graph.makeElementID()
        now[key] = number
        return number
    }
    /// The number of an element that the copy of this one is in.
    func around(_ element: Element) -> UInt32 { number(Key(of: element.id, isAround: true)) }

    func copy(_ element: Element) -> Element {
        var copy = Element(id: number(Key(of: element.id, isAround: false)), elementClass: element.elementClass, attributes: element.attributes, handlers: [:], children: [])
        copy.attributes = element.attributes.filter { $1 != .event && !$0.hasPrefix("accessibility") }
        copy.entering = element.entering
        // What is typed into is there once.
        copy.children = element.children.filter { $0.elementClass != "textfield" }.map(self.copy)
        return copy
    }
    /// A copy whose corner is at this place.
    func copy(_ element: Element, at corner: CGPoint) -> Element {
        var copy = copy(element)
        for (name, value) in [("left", corner.x), ("top", corner.y)] {
            copy.attributes[name] = .number(Double(value))
            copy.entering[name] = nil
        }
        return copy
    }
}

/// Puts a shadow under what is drawn. The engine knows shadows of boxes and of texts, one for each; what has another outline, or a
/// shadow already, is drawn once more beneath itself, in the color of the shadow and out of focus.
@MainActor struct ShadowCaster {
    let x, y, radius: CGFloat
    let color: Color.RGBA
    let copies: ElementCopies
    private var shadow: Shadow { Shadow(x: x, y: y, radius: radius, color: color.css) }

    func cast(on elements: inout [Element], in parent: Element? = nil) {
        var index = 0
        while index < elements.count {
            defer { index += 1 }
            // The shadow of a shadow lies under that of what casts them both.
            guard elements[index].shadow == nil else { continue }
            if elements[index].castsItsOutline {
                var first = index
                while first > 0, elements[first - 1].shadow == .beneath { first -= 1 }
                elements.insert(silhouette(elements[index]), at: first)
                index += 1
            } else if !elements[index].take(shadow) {
                let element = elements[index]
                cast(on: &elements[index].children, in: element)
            }
            // What stands on a box as large as what they are in casts none, as the box hides it.
            if let parent, elements[index].isBox, elements[index].covers(parent) { return }
        }
    }
    private func silhouette(_ element: Element) -> Element {
        var attributes: [String: AttributeValue] = [
            "colorMatrix": .list(ColorMatrix.silhouette(color).rows), "touchEnabled": .bool(false), "accessibilityNavigation": .string("ignored"),
        ]
        if radius > 0 { attributes["contentBlur"] = .number(Double(radius) * _ResolvedStyle.spreadOfShadow) }
        for name in ["position", "left", "top", "width", "height", "zIndex"] { attributes[name] = element.attributes[name] }
        for (name, shift) in [("left", x), ("top", y)] { if case .number(let value)? = attributes[name] { attributes[name] = .number(value + Double(shift)) } }
        var shadow = Element(id: copies.around(element), elementClass: "view", attributes: attributes, handlers: [:], children: [copies.copy(element, at: .zero)])
        shadow.shadow = .beneath
        return shadow
    }
}
