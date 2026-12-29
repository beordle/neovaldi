import Foundation
import UIKit

/// The pictures that an item shows, each under the name of what it is for.
@MainActor final class PictureShelf {
    private var shown: [String: UIImageView] = [:]
    /// The number that the engine knows the picture under.
    func number(_ purpose: String, _ picture: CGImage) -> AttributeValue {
        let view = shown[purpose] ?? UIImageView(image: nil)
        if view.image?.cgImage !== picture { view.image = UIImage(cgImage: picture) }
        if shown[purpose] == nil {
            shown[purpose] = view
            UIDisplay._setShown(view, true)
        }
        return .number(Double(view._picture!))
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
        let own = path.boxCorners(frame.size) != nil ? drops.popLast()?.element : nil
        for (index, (shadow, color)) in drops {
            var softness: [String: AttributeValue] = [:]
            if shadow.radius > 0 { softness["contentBlur"] = .number(Double(shadow.radius) * _ResolvedStyle.spreadOfShadow) }
            pass.add(elementID("shadow\(index)" + purpose), "view", frame.offsetBy(dx: shadow.x, dy: shadow.y), softness.merging(["touchEnabled": .bool(false)]) { a, _ in a }) {
                fill(path, .color(color.opacity(style.paint.color.opacity)), CGRect(origin: .zero, size: frame.size), &$0, purpose: " \(index)s" + purpose, isEvenOdd)
            }
        }
        let first = pass.elements.count
        fill(path, style.paint, frame, &pass, purpose: purpose, isEvenOdd)
        if let own, first < pass.elements.count { pass.elements[first].castShadow(Shadow(x: own.shadow.x, y: own.shadow.y, radius: own.shadow.radius, color: own.color.css)) }
        for (index, (shadow, color)) in style.shadows.enumerated() where shadow.isInner { inner(shadow, color, path, frame, &pass, " \(index)i" + purpose, isEvenOdd) }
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
    }
    /// Puts a text there, whose element is told all but how it is painted.
    final func drawText(_ attributes: [String: AttributeValue], _ style: _ResolvedStyle, _ frame: CGRect, _ pass: inout RenderPass, purpose: String = "") {
        var attributes = attributes
        let whole = CGRect(origin: .zero, size: frame.size)
        for (shadow, color) in style.shadows where !shadow.isInner { attributes["textShadow"] = .string(Shadow(x: shadow.x, y: shadow.y, radius: shadow.radius, color: color.css).css) }
        if style.blend != .normal { attributes["blendMode"] = .string(style.blend.name) }
        attributes["color"] = .string(style.paint.color.css)
        if case .gradient(let gradient) = style.paint {
            let (place, css) = gradient.placed(in: frame.size, around: whole)
            if abs(place.minX) < 0.01, abs(place.minY) < 0.01, abs(place.width - frame.width) < 0.01, abs(place.height - frame.height) < 0.01 { attributes["textGradient"] = .string(css) }
        }
        let isCut = switch style.paint { case .color, .glass: false; case .gradient: attributes["textGradient"] == nil; case .picture: true }
        // What the letters themselves cannot be painted with is painted behind them, and cut to them.
        guard isCut, frame.width > 0, frame.height > 0 else { return pass.add(elementID("label" + purpose), "label", frame, attributes) }
        attributes["color"] = .string(Color.RGBA.mask.css)
        pass.add(elementID("painted" + purpose), "view", frame, ["isolated": .bool(true)]) { inside in
            fill(Path(whole), style.paint, whole, &inside, purpose: "text" + purpose, false)
            mask(&inside, whole, "text" + purpose) { $0.add(elementID("label" + purpose), "label", whole, attributes) }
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
            if let corners { return pass.add(elementID("glass" + purpose), "LiquidGlassView", frame, glass.attributes.merging(corners.attributes) { a, _ in a }) }
            attributes["fillColor"] = .string(paint.color.css)
        case .color(let color):
            if let corners { return pass.add(elementID("view" + purpose), "view", frame, corners.attributes.merging(["background": .string(color.css)]) { a, _ in a }) }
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
        attributes["path"] = .numbers(path.numbers(place.size))
        if isEvenOdd { attributes["fillRule"] = .string("evenodd") }
        if path.isCircularBox { attributes["squircleN"] = .number(2) }
        pass.add(elementID("shape" + purpose), "shape", place.offsetBy(dx: frame.minX, dy: frame.minY), attributes)
    }
    private func stroke(_ line: Path, _ style: StrokeStyle, _ color: Color.RGBA, _ frame: CGRect, _ pass: inout RenderPass, _ purpose: String) {
        var attributes: [String: AttributeValue] = [
            "strokeColor": .string(color.css), "strokeWidth": .number(Double(style.lineWidth)),
            "strokeCap": .string(["butt", "round", "square"][Int(style.lineCap.rawValue)]), "strokeJoin": .string(["miter", "round", "bevel"][Int(style.lineJoin.rawValue)]),
        ]
        var line = line
        // The engine moves the ends of a line by itself when they change in an animation.
        if style.dash.isEmpty, line.segments.count == 1, case .trimmed(let all, let from, let to) = line.segments[0] {
            line = all
            attributes["strokeStart"] = .number(Double(from))
            attributes["strokeEnd"] = .number(Double(to))
        }
        attributes["path"] = .numbers((style.dash.isEmpty ? line : line.dashed(style)).numbers(frame.size))
        if line.isCircularBox { attributes["squircleN"] = .number(2) }
        pass.add(elementID("line" + purpose), "shape", frame, attributes)
    }

    private func pictures(_ paint: PicturePaint, _ path: Path, _ corners: BoxCorners?, _ frame: CGRect, _ pass: inout RenderPass, _ purpose: String, _ isEvenOdd: Bool) {
        let whole = CGRect(origin: .zero, size: frame.size), box = path.boundingRect, bounds = paint.bounds ?? whole
        guard !box.isNull, paint.part.width > 0, paint.part.height > 0 else { return }
        var attributes: [String: AttributeValue] = ["touchEnabled": .bool(false)]
        if let corners { attributes.merge(corners.attributes.merging(["slowClipping": .bool(true)]) { a, _ in a }) { a, _ in a } } else { attributes["isolated"] = .bool(true) }
        if paint.opacity < 1 { attributes["opacity"] = .number(paint.opacity) }
        pass.add(elementID("pictures" + purpose), "view", frame, attributes) { inside in
            let number = pictureShelf.number("paint" + purpose, paint.picture)
            let tile = paint.size ?? bounds.size
            guard tile.width > 0, tile.height > 0 else { return }
            let columns = Int(((box.minX - bounds.minX) / tile.width).rounded(.down))...Int(((box.maxX - bounds.minX) / tile.width - 1e-6).rounded(.down))
            let rows = Int(((box.minY - bounds.minY) / tile.height).rounded(.down))...Int(((box.maxY - bounds.minY) / tile.height - 1e-6).rounded(.down))
            // A picture laid out in a rectangle is there once.
            for row in paint.size == nil ? 0...0 : rows {
                for column in paint.size == nil ? 0...0 : columns {
                    let place = CGRect(x: bounds.minX + CGFloat(column) * tile.width, y: bounds.minY + CGFloat(row) * tile.height, width: tile.width, height: tile.height)
                    let name = "\(row),\(column)" + purpose, part = paint.part
                    if part == CGRect(x: 0, y: 0, width: 1, height: 1) {
                        inside.add(elementID("tile" + name), "ExternalTextureView", place, ["externalTextureId": number])
                    } else {
                        inside.add(elementID("part" + name), "view", place, ["slowClipping": .bool(true)]) {
                            $0.add(elementID("tile" + name), "ExternalTextureView", CGRect(x: -part.minX / part.width * tile.width, y: -part.minY / part.height * tile.height,
                                                                                          width: tile.width / part.width, height: tile.height / part.height), ["externalTextureId": number])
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
