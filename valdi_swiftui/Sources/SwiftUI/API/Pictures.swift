import Foundation
import UIKit

extension Image.Orientation {
    /// Whether what are the sides of the file are above and below.
    var isSideways: Bool { switch self { case .left, .leftMirrored, .right, .rightMirrored: true; default: false } }
    /// To the left and right first, and then around, clockwise.
    fileprivate var turn: (isMirrored: Bool, angle: Double) {
        switch self {
        case .up: (false, 0)
        case .upMirrored: (true, 0)
        case .down: (false, .pi)
        case .downMirrored: (true, .pi)
        case .right: (false, .pi / 2)
        case .rightMirrored: (true, .pi / 2)
        case .left: (false, -.pi / 2)
        case .leftMirrored: (true, -.pi / 2)
        }
    }
    /// The box of an element that shows the file, and what is done to it, so that the picture is seen upright in `place`.
    func laid(in place: CGRect) -> (box: CGRect, attributes: [String: AttributeValue]) {
        var attributes: [String: AttributeValue] = [:]
        if turn.angle != 0 { attributes["rotation"] = .number(turn.angle) }
        if turn.isMirrored { attributes["scaleX"] = .number(-1) }
        // It is turned about its middle.
        let box = isSideways ? CGRect(x: place.midX - place.height / 2, y: place.midY - place.width / 2, width: place.height, height: place.width) : place
        return (box, attributes)
    }
}

/// Shows a picture whose pixels come from its node.
@MainActor final class PictureItem: LayoutItem {
    /// What the elements of a picture depend on, which are the same for the next picture that looks so.
    struct Look: Equatable {
        let size: CGSize, orientation: Image.Orientation, isTemplate, isAntialiased: Bool, resizing: Image.Resizing?, name: String?
        init(_ picture: Image.Picture, _ image: Image, _ environment: EnvironmentValues) {
            (size, orientation, isTemplate, resizing) = (picture.size, picture.orientation, picture.isTemplate, image.resizing)
            isAntialiased = image.isAntialiased
            name = image.spokenName(in: environment)
        }
        /// As it is shown.
        var upright: CGSize { orientation.isSideways ? CGSize(width: size.height, height: size.width) : size }
    }
    let look: Look
    private unowned let node: _ViewNode
    private let shown: UIImageView
    init(_ node: _ViewNode, _ shown: UIImageView, _ look: Look) {
        (self.node, self.shown, self.look) = (node, shown, look)
        super.init(node.graph)
    }
    override func computeSize(_ proposal: ProposedViewSize) -> CGSize { look.resizing != nil ? proposal.replacingUnspecifiedDimensions(by: look.upright) : look.upright }

    override func render(_ frame: CGRect, _ proposal: ProposedViewSize, _ pass: inout RenderPass) {
        if node.environment.isRedacted { return drawPlaceholder(nil, ForegroundStyle()._resolve(in: node.environment), frame, &pass) }
        guard frame.width > 0, frame.height > 0 else { return }
        let first = pass.elements.count
        if look.isTemplate {
            // One picture is enough for the whole of it: what else there is of it are more elements that show it.
            cut(ForegroundStyle()._resolve(in: node.environment), frame, &pass, purpose: "template") { draw($1, &$0, $2) }
        } else { draw(frame, &pass, "") }
        if let name = look.name, first < pass.elements.count { pass.elements[first].attributes.merge(["accessibilityLabel": .string(name), "accessibilityCategory": .string("image")]) { $1 } }
    }

    private func draw(_ frame: CGRect, _ pass: inout RenderPass, _ purpose: String) {
        guard let resizing = look.resizing, resizing.mode == .tile || resizing.caps != EdgeInsets() else {
            var (place, attributes) = look.orientation.laid(in: frame)
            shown.frame.size = place.size
            attributes["externalTextureId"] = .number(Double(shown._picture!))
            // The engine draws a box that is round, however little, up to its edge and softly there.
            if look.isAntialiased { attributes["borderRadius"] = .number(0.02) }
            return pass.add(elementID("picture" + purpose), "ExternalTextureView", place, attributes)
        }
        // The caps are those of the picture as it is seen.
        let caps = resizing.caps, size = look.upright, isMirrored = node.environment.layoutDirection == .rightToLeft
        /// The lengths that a side is parted into: as they are in the picture, and as they are shown.
        func parts(_ first: CGFloat, _ last: CGFloat, _ own: CGFloat, _ length: CGFloat) -> [(from: CGFloat, own: CGFloat, at: CGFloat, length: CGFloat, isCap: Bool)] {
            let first = min(max(first, 0), own), last = min(max(last, 0), own - first)
            // Where there is no room for both caps, they share it.
            let share = first + last > length ? length / (first + last) : 1, shownFirst = first * share, shownLast = last * share
            return [(0, first, 0, shownFirst, true), (first, own - first - last, shownFirst, length - shownFirst - shownLast, false), (own - last, last, length - shownLast, shownLast, true)]
                .filter { $0.own > 0 && $0.length > 0 }
        }
        let rows = parts(caps.top, caps.bottom, size.height, frame.height)
        let columns = parts(isMirrored ? caps.trailing : caps.leading, isMirrored ? caps.leading : caps.trailing, size.width, frame.width)
        // It has the pixels for the part that is stretched the most.
        let growth = resizing.mode == .tile ? 1 : max(1, (rows + columns).map { $0.length / $0.own }.max() ?? 1)
        shown.frame.size = CGSize(width: look.size.width * growth, height: look.size.height * growth)
        pass.add(elementID("parts" + purpose), "view", frame) { inside in
            for row in rows {
                for column in columns {
                    let place = CGRect(x: column.at, y: row.at, width: column.length, height: row.length)
                    var paint = PicturePaint(picture: shown.image!.cgImage!, color: .clear)
                    (paint.number, paint.orientation) = (shown._picture, look.orientation)
                    paint.part = CGRect(x: column.from / size.width, y: row.from / size.height, width: column.own / size.width, height: row.own / size.height)
                    // Only what is between the caps goes on and on.
                    if resizing.mode == .tile { paint.size = CGSize(width: column.isCap ? column.length : column.own, height: row.isCap ? row.length : row.own) }
                    draw(Path(CGRect(origin: .zero, size: place.size)), _ResolvedStyle(paint: .picture(paint)), place, &inside, purpose: purpose + " \(row.from),\(column.from)")
                }
            }
        }
    }
}

extension UIImage {
    /// A symbol, as large as it is beside the text of a body. Nil if there is none of that name.
    public convenience init?(systemName name: String) {
        guard let symbol = SymbolDrawing(systemName: name), SymbolDrawing.outline(of: symbol.icon) != nil else { return nil }
        self.init(_content: .symbol(name, symbol.metrics(line: symbol.line(.regular)).size(em: 17)))
    }
}
