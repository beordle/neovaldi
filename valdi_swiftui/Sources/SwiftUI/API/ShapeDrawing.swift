import Foundation
import UIKit

/// The pictures that an item shows, each under the name of what it is for.
@MainActor final class PictureShelf {
    private var shown: [String: UIImageView] = [:]
    /// Of the paths that are drawn as pixels, which are the same again each time a view is laid out.
    private var paths: [String: (path: Path, color: Color.RGBA, isEvenOdd: Bool, scale: CGFloat, picture: PathPicture)] = [:]
    /// A path as a picture, and where that lies. Nil if it is too large for one.
    func number(_ purpose: String, _ path: Path, _ color: Color.RGBA, isEvenOdd: Bool, scale: CGFloat) -> (number: UInt32, place: CGRect)? {
        if paths[purpose].map({ $0.color != color || $0.isEvenOdd != isEvenOdd || $0.scale != scale || $0.path != path }) ?? true {
            paths[purpose] = PathPicture(path, color, isEvenOdd: isEvenOdd, scale: scale).map { (path, color, isEvenOdd, scale, $0) }
        }
        guard let picture = paths[purpose]?.picture else { return nil }
        return (number(purpose, picture.image, shownAs: picture.place.size, .medium), picture.place)
    }
    /// The number that the engine knows the picture under.
    func number(_ purpose: String, _ picture: CGImage, shownAs size: CGSize, _ smoothing: CGImage._Smoothing) -> UInt32 {
        let view = shown[purpose] ?? UIImageView(image: nil)
        (view.frame.size, view._smoothing) = (size, smoothing)
        if view.image?.cgImage !== picture { view.image = UIImage(cgImage: picture) }
        if shown[purpose] == nil {
            shown[purpose] = view
            UIDisplay._setShown(view, true)
        }
        return view._picture!
    }
    deinit {
        // Whatever holds one is of the main actor, and so goes there.
        let shown = shown
        MainActor.assumeIsolated { shown.values.forEach { UIDisplay._setShown($0, false) } }
    }
}

extension _ResolvedStyle {
    /// How far the engine's blur spreads each point, where a shadow of a box has the radius of 1: both are as soft then.
    static let spreadOfShadow = 1.16
}

extension LayoutItem {
    /// Puts a path into a frame, whose corner is its origin.
    final func draw(_ path: Path, _ style: _ResolvedStyle, _ frame: CGRect, _ pass: inout RenderPass, purpose: String = "", isEvenOdd: Bool = false) {
        guard !path.isEmpty else { return }
        if style.blend != .normal {
            var style = style
            let blend = style.blend
            style.blend = .normal
            pass.add(elementID("blend" + purpose), "view", frame, ["blendMode": .string(blend.name), "touchEnabled": .bool(false)]) {
                draw(path, style, CGRect(origin: .zero, size: frame.size), &$0, purpose: purpose, isEvenOdd: isEvenOdd)
            }
            return
        }
        var drops = style.shadows.enumerated().filter { !$0.element.shadow.isInner }
        // The one that is nearest can be the box's own.
        let own = drops.last?.element.caster == nil && path.boxCorners(frame.size) != nil ? drops.popLast()?.element : nil
        for (index, cast) in drops {
            under(cast, frame, "shadow\(index)" + purpose, &pass) { fill(path, cast.caster ?? .color(cast.color), CGRect(origin: .zero, size: frame.size), &$0, purpose: " \(index)s" + purpose, isEvenOdd) }
        }
        let first = pass.elements.count
        fill(path, style.paint, frame, &pass, purpose: purpose, isEvenOdd)
        if let own, first < pass.elements.count { _ = pass.elements[first].take(own.css) }
        for (index, cast) in style.shadows.enumerated() where cast.shadow.isInner { inner(cast.shadow, cast.color, path, frame, &pass, " \(index)i" + purpose, isEvenOdd) }
    }
    /// A shadow beneath: what casts it, moved and out of focus, in its color.
    private func under(_ cast: CastShadow, _ frame: CGRect, _ purpose: String, _ pass: inout RenderPass, _ caster: (inout RenderPass) -> Void) {
        var attributes: [String: AttributeValue] = ["touchEnabled": .bool(false), "accessibilityNavigation": .string("ignored")]
        if cast.shadow.radius > 0 { attributes["contentBlur"] = .number(Double(cast.shadow.radius) * _ResolvedStyle.spreadOfShadow) }
        if cast.caster != nil { attributes["colorMatrix"] = .list(ColorMatrix.silhouette(cast.color).rows) }
        pass.add(elementID(purpose), "view", frame.offsetBy(dx: cast.shadow.x, dy: cast.shadow.y), attributes, children: caster)
        pass.elements[pass.elements.count - 1].shadow = .beneath
    }

    /// The shadow of all that is around the path, where the path is.
    private func inner(_ shadow: ShadowStyle, _ color: Color.RGBA, _ path: Path, _ frame: CGRect, _ pass: inout RenderPass, _ purpose: String, _ isEvenOdd: Bool) {
        let box = path.boundingRect, whole = CGRect(origin: .zero, size: frame.size)
        guard !box.isNull else { return }
        pass.add(elementID("inner" + purpose), "view", frame, ["isolated": .bool(true), "touchEnabled": .bool(false)]) { inside in
            let reach = 3 * shadow.radius + abs(shadow.x) + abs(shadow.y) + 2
            var around = Path(box.insetBy(dx: -reach, dy: -reach))
            around.addPath(path)
            let soft: [String: AttributeValue] = shadow.radius > 0 ? ["contentBlur": .number(Double(shadow.radius) * _ResolvedStyle.spreadOfShadow)] : [:]
            inside.add(elementID("around" + purpose), "view", whole.offsetBy(dx: shadow.x, dy: shadow.y), soft) {
                fill(around, .color(color), whole, &$0, purpose: "around" + purpose, true)
            }
            mask(&inside, whole, "mask" + purpose) { fill(path, .color(.mask), whole, &$0, purpose: "mask" + purpose, isEvenOdd) }
        }
        pass.elements[pass.elements.count - 1].shadow = .inside
    }
    /// Puts a text there, whose element is told all but how it is painted.
    final func drawText(_ attributes: [String: AttributeValue], _ style: _ResolvedStyle, _ frame: CGRect, _ pass: inout RenderPass, purpose: String = "") {
        let whole = CGRect(origin: .zero, size: frame.size)
        if style.blend != .normal {
            var style = style
            let blend = style.blend
            style.blend = .normal
            return pass.add(elementID("blend" + purpose), "view", frame, ["blendMode": .string(blend.name)]) { drawText(attributes, style, whole, &$0, purpose: purpose) }
        }
        var attributes = attributes, drops = style.shadows.enumerated().filter { !$0.element.shadow.isInner }
        // The nearest can be the label's own, unless the label is what something else is cut to.
        let own = drops.last?.element.caster == nil && letters(attributes, style.paint, frame.size) != nil ? drops.popLast()?.element : nil
        for (index, cast) in drops {
            under(cast, frame, "text shadow\(index)" + purpose, &pass) { put(attributes, cast.caster ?? .color(cast.color), whole, &$0, " \(index)s" + purpose) }
        }
        let plain = attributes
        if let own { attributes["textShadow"] = .string(own.css.css) }
        put(attributes, style.paint, frame, &pass, purpose)
        for (index, cast) in style.shadows.enumerated() where cast.shadow.isInner { inner(cast, whole, frame, &pass, "\(index)i" + purpose) { put(plain, .color(.mask), whole, &$0, $1) } }
    }
    /// The shadow of what is around a thing, where that is: moved and out of focus.
    private func inner(_ cast: CastShadow, _ whole: CGRect, _ frame: CGRect, _ pass: inout RenderPass, _ name: String, _ content: (inout RenderPass, String) -> Void) {
        let shadow = cast.shadow, reach = 3 * shadow.radius + abs(shadow.x) + abs(shadow.y) + 2
        pass.add(elementID("inner text" + name), "view", frame, ["isolated": .bool(true), "touchEnabled": .bool(false), "accessibilityNavigation": .string("ignored")]) { inside in
            let soft: [String: AttributeValue] = shadow.radius > 0 ? ["contentBlur": .number(Double(shadow.radius) * _ResolvedStyle.spreadOfShadow)] : [:]
            inside.add(elementID("around text" + name), "view", whole.offsetBy(dx: shadow.x, dy: shadow.y), soft.merging(["isolated": .bool(true)]) { a, _ in a }) { around in
                around.add(elementID("field" + name), "view", whole.insetBy(dx: -reach, dy: -reach), ["background": .string(cast.color.css)])
                around.add(elementID("hole" + name), "view", whole, ["blendMode": .string("destinationOut")]) { content(&$0, "hole" + name) }
            }
            mask(&inside, whole, "inner text" + name) { content(&$0, "mask" + name) }
        }
        pass.elements[pass.elements.count - 1].shadow = .inside
    }
    /// Paints what `content` covers, whatever that is, in a frame. It is asked for it once for each thing that is made of it, with a name for each.
    final func cut(_ style: _ResolvedStyle, _ frame: CGRect, _ pass: inout RenderPass, purpose: String, _ content: (inout RenderPass, CGRect, String) -> Void) {
        let whole = CGRect(origin: .zero, size: frame.size)
        if style.blend != .normal {
            var style = style
            let blend = style.blend
            style.blend = .normal
            return pass.add(elementID("blend" + purpose), "view", frame, ["blendMode": .string(blend.name)]) { cut(style, whole, &$0, purpose: purpose, content) }
        }
        /// In one color the engine draws it over; else it is what a paint is seen through.
        func paint(_ paint: Paint, _ frame: CGRect, _ pass: inout RenderPass, _ purpose: String) {
            if case .color(let color) = paint {
                return pass.add(elementID("cut" + purpose), "view", frame, ["colorMatrix": .list(ColorMatrix.silhouette(color).rows)]) { content(&$0, whole, purpose) }
            }
            pass.add(elementID("cut" + purpose), "view", frame, ["isolated": .bool(true)]) { inside in
                fill(Path(whole), paint, whole, &inside, purpose: "cut" + purpose, false)
                mask(&inside, whole, "through" + purpose) { content(&$0, whole, purpose) }
            }
        }
        for (index, cast) in style.shadows.enumerated() where !cast.shadow.isInner {
            under(cast, frame, "cut shadow\(index)" + purpose, &pass) { paint(cast.caster ?? .color(cast.color), whole, &$0, " \(index)s" + purpose) }
        }
        paint(style.paint, frame, &pass, purpose)
        for (index, cast) in style.shadows.enumerated() where cast.shadow.isInner { inner(cast, whole, frame, &pass, "\(index)i" + purpose) { content(&$0, whole, $1) } }
    }
    /// The attributes of a label of this paint; nil if letters cannot be painted with it themselves.
    private func letters(_ attributes: [String: AttributeValue], _ paint: Paint, _ size: CGSize) -> [String: AttributeValue]? {
        var attributes = attributes
        attributes["color"] = .string(paint.color.css)
        switch paint {
        case .color, .glass: return attributes
        case .picture: return size.width > 0 && size.height > 0 ? nil : attributes
        case .gradient(let gradient):
            let (place, css) = gradient.placed(in: size, around: CGRect(origin: .zero, size: size))
            if abs(place.minX) < 0.01, abs(place.minY) < 0.01, abs(place.width - size.width) < 0.01, abs(place.height - size.height) < 0.01 { attributes["textGradient"] = .string(css); return attributes }
            return size.width > 0 && size.height > 0 ? nil : attributes
        }
    }
    private func put(_ attributes: [String: AttributeValue], _ paint: Paint, _ frame: CGRect, _ pass: inout RenderPass, _ purpose: String) {
        if let attributes = letters(attributes, paint, frame.size) { return pass.add(elementID("label" + purpose), "label", frame, attributes) }
        // What the letters themselves cannot be painted with is painted behind them, and cut to them.
        let whole = CGRect(origin: .zero, size: frame.size), white = attributes.merging(["color": .string(Color.RGBA.mask.css)]) { $1 }
        pass.add(elementID("painted" + purpose), "view", frame, ["isolated": .bool(true)]) { inside in
            fill(Path(whole), paint, whole, &inside, purpose: "text" + purpose, false)
            mask(&inside, whole, "text" + purpose) { $0.add(elementID("label" + purpose), "label", whole, white) }
        }
    }
    /// Leaves of what is in an isolated element only what `content` covers.
    final func mask(_ pass: inout RenderPass, _ frame: CGRect, _ purpose: String, _ content: (inout RenderPass) -> Void) {
        pass.add(elementID("cut" + purpose), "view", frame, ["blendMode": .string("destinationIn"), "touchEnabled": .bool(false)], children: content)
    }

    private func fill(_ path: Path, _ paint: Paint, _ frame: CGRect, _ pass: inout RenderPass, purpose: String, _ isEvenOdd: Bool) {
        let corners = path.boxCorners(frame.size), whole = CGRect(origin: .zero, size: frame.size)
        var attributes: [String: AttributeValue] = [:], place = whole, path = path
        switch paint {
        case .picture(let picture): return pictures(picture, path, corners, frame, &pass, purpose, isEvenOdd)
        case .glass(let glass):
            // A box is a view: it is the cheapest for the engine, and its size animates as a frame does.
            if let (box, corners) = path.box { return pass.add(elementID("glass" + purpose), "LiquidGlassView", box.offsetBy(dx: frame.minX, dy: frame.minY), glass.attributes.merging(corners.attributes) { a, _ in a }) }
            attributes["fillColor"] = .string(paint.color.css)
        case .color(let color):
            if let corners { return pass.add(elementID("view" + purpose), "view", frame, corners.attributes.merging(["background": .string(color.css)]) { a, _ in a }) }
            let boxes = path.boxes(isEvenOdd, mayMeet: color.opacity >= 1)
            if path.segments.count > (boxes == nil ? PathPicture.edges : PathPicture.boxes), let (number, place) = pictureShelf.number("path" + purpose, path, color, isEvenOdd: isEvenOdd, scale: UIScreen.main.scale) {
                return pass.add(elementID("pixels" + purpose), "ExternalTextureView", place.offsetBy(dx: frame.minX, dy: frame.minY), ["externalTextureId": .number(Double(number)), "touchEnabled": .bool(false)])
            }
            if let boxes { return add(boxes, color, frame, &pass, purpose) }
            if path.segments.count == 1, case .stroked(let line, let style) = path.segments[0], line.isDrawnRound(style) { return stroke(line, style, color, frame, &pass, purpose) }
            attributes["fillColor"] = .string(color.css)
        case .gradient(let gradient):
            let box = path.boundingRect
            guard !box.isNull else { return }
            let (laid, css) = gradient.placed(in: frame.size, around: corners != nil ? whole : box)
            func isNear(_ a: CGFloat, _ b: CGFloat) -> Bool { abs(a - b) < 0.01 }
            let isWhole = isNear(laid.minX, 0) && isNear(laid.minY, 0) && isNear(laid.width, frame.width) && isNear(laid.height, frame.height)
            if let corners, isWhole { return pass.add(elementID("view" + purpose), "view", frame, corners.attributes.merging(["background": .string(css)]) { a, _ in a }) }
            attributes["fillGradient"] = .string(css)
            if !isWhole { (place, path) = (laid, path.offsetBy(dx: -laid.minX, dy: -laid.minY)) }
        }
        if path.segments.count == 1, case .stroked(let line, let style) = path.segments[0] {
            attributes["path"] = .outline(Path(line.elements).numbers(place.size), style)
        } else { attributes["path"] = .numbers(path.numbers(place.size)) }
        if isEvenOdd { attributes["fillRule"] = .string("evenodd") }
        if path.isCircularBox { attributes["squircleN"] = .number(2) }
        pass.add(elementID("shape" + purpose), "shape", place.offsetBy(dx: frame.minX, dy: frame.minY), attributes)
    }
    private func add(_ boxes: [(rect: CGRect, corners: BoxCorners)], _ color: Color.RGBA, _ frame: CGRect, _ pass: inout RenderPass, _ purpose: String) {
        for (index, box) in boxes.enumerated() where box.rect.width > 0 && box.rect.height > 0 {
            pass.add(elementID("box \(index)" + purpose), "view", box.rect.offsetBy(dx: frame.minX, dy: frame.minY), box.corners.attributes.merging(["background": .string(color.css)]) { a, _ in a })
        }
    }
    private func stroke(_ line: Path, _ style: StrokeStyle, _ color: Color.RGBA, _ frame: CGRect, _ pass: inout RenderPass, _ purpose: String) {
        var attributes: [String: AttributeValue] = [
            "strokeColor": .string(color.css), "strokeWidth": .number(Double(style.lineWidth)),
            "strokeCap": .string(["butt", "round", "square"][Int(style.lineCap.rawValue)]), "strokeJoin": .string(["miter", "round", "bevel"][Int(style.lineJoin.rawValue)]),
        ]
        var line = line
        // The engine moves the ends of a line by itself when they change in an animation.
        if style.dash.isEmpty, line.segments.count == 1, case .trimmed(let all, let from, let to) = line.segments[0] {
            // It measures from where a path starts, and starts a box or an ellipse elsewhere when it is only told that it is one.
            line = Path(all.elements)
            attributes["strokeStart"] = .number(Double(from))
            attributes["strokeEnd"] = .number(Double(to))
        }
        attributes["path"] = .numbers((style.dash.isEmpty ? line : line.dashed(style)).numbers(frame.size))
        if line.isCircularBox { attributes["squircleN"] = .number(2) }
        pass.add(elementID("line" + purpose), "shape", frame, attributes)
    }

    private static var mostTiles: CGFloat { 1500 }
    /// Which pictures of a row meet what lies from one place to another, both in pictures.
    private func tiles(_ from: CGFloat, _ to: CGFloat) -> ClosedRange<Int> {
        let first = Int(from.rounded(.down))
        return first...max(first, Int((to - 1e-6).rounded(.down)))
    }
    private func pictures(_ paint: PicturePaint, _ path: Path, _ corners: BoxCorners?, _ frame: CGRect, _ pass: inout RenderPass, _ purpose: String, _ isEvenOdd: Bool) {
        let whole = CGRect(origin: .zero, size: frame.size), box = path.boundingRect, bounds = paint.bounds ?? whole
        guard !box.isNull, box.width > 0, box.height > 0, paint.part.width > 0, paint.part.height > 0 else { return }
        var attributes: [String: AttributeValue] = ["touchEnabled": .bool(false)]
        if let corners { attributes.merge(corners.attributes.merging(["slowClipping": .bool(true)]) { a, _ in a }) { a, _ in a } } else { attributes["isolated"] = .bool(true) }
        if paint.opacity < 1 { attributes["opacity"] = .number(paint.opacity) }
        pass.add(elementID("pictures" + purpose), "view", frame, attributes) { inside in
            var tile = paint.size ?? bounds.size
            guard tile.width > 0, tile.height > 0 else { return }
            // Each picture is an element. Where they would be too many to lay out, fewer and larger ones make the pattern.
            let count = box.width / tile.width * (box.height / tile.height), larger = count > Self.mostTiles ? (count / Self.mostTiles).squareRoot().rounded(.up) : 1
            if paint.size != nil { tile = CGSize(width: tile.width * larger, height: tile.height * larger) }
            let entire = CGSize(width: tile.width / paint.part.width, height: tile.height / paint.part.height)
            let number = AttributeValue.number(Double(paint.number ?? pictureShelf.number("paint" + purpose, paint.picture, shownAs: paint.orientation.laid(in: CGRect(origin: .zero, size: entire)).box.size, paint.smoothing)))
            let columns = tiles((box.minX - bounds.minX) / tile.width, (box.maxX - bounds.minX) / tile.width)
            let rows = tiles((box.minY - bounds.minY) / tile.height, (box.maxY - bounds.minY) / tile.height)
            @MainActor func show(_ name: String, _ place: CGRect, _ inside: inout RenderPass) {
                let (box, attributes) = paint.orientation.laid(in: place)
                inside.add(elementID("tile" + name), "ExternalTextureView", box, attributes.merging(["externalTextureId": number]) { $1 })
            }
            // A picture laid out in a rectangle is there once.
            for row in paint.size == nil ? 0...0 : rows {
                for column in paint.size == nil ? 0...0 : columns {
                    let place = CGRect(x: bounds.minX + CGFloat(column) * tile.width, y: bounds.minY + CGFloat(row) * tile.height, width: tile.width, height: tile.height)
                    let name = "\(row),\(column)" + purpose, part = paint.part
                    if part == CGRect(x: 0, y: 0, width: 1, height: 1) {
                        show(name, place, &inside)
                    } else {
                        inside.add(elementID("part" + name), "view", place, ["slowClipping": .bool(true)]) {
                            show(name, CGRect(x: -part.minX / part.width * tile.width, y: -part.minY / part.height * tile.height, width: tile.width / part.width, height: tile.height / part.height), &$0)
                        }
                    }
                }
            }
            if corners == nil { mask(&inside, whole, purpose) { fill(path, .color(.mask), whole, &$0, purpose: "mask" + purpose, isEvenOdd) } }
        }
    }
}
extension Path {
    /// Whether it is one box whose corners are parts of circles.
    var isCircularBox: Bool {
        guard segments.count == 1, case .roundedRect(let rect, let corner, .circular) = segments[0] else { return false }
        return corner.width < rect.width / 2 && corner.height < rect.height / 2
    }
}
extension Color.RGBA { static let mask = Color.RGBA(red: 1, green: 1, blue: 1, opacity: 1) }
