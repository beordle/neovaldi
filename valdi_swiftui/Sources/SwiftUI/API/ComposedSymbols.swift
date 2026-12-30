import Foundation

/// Symbols whose names say how they are drawn, of which there are too many to list: `rectangle.bottomhalf.inset.filled`, `a.circle`, `12.square`.
struct ComposedSymbol {
    /// What is filled of it, and its lines.
    var parts: SymbolDrawing.Parts
    /// It is only there in a circle or a square.
    var needsPlate = false

    init?(_ name: String) {
        if let outline = Self.characters(name) { (parts, needsPlate) = (SymbolDrawing.Parts(lines: outline), true) }
        else if let parts = Self.partlyFilled(name) { self.parts = parts }
        else { return nil }
    }
    var outline: String { [parts.filled, parts.lines].filter { !$0.isEmpty }.joined(separator: " ") }

    // MARK: A letter or a number

    private static let strokes: [Character: String] = [
        "0": "M12 5 C 17.8 5 17.8 19 12 19 C 6.2 19 6.2 5 12 5 Z", "1": "M9.2 7.8 L12.9 5 L12.9 19",
        "2": "M7.8 8.6 C 8.2 3.8 16.2 3.8 16.2 8.8 C 16.2 12 11 15 7.8 19 L16.6 19",
        "3": "M7.8 7.6 C 9.2 3.8 16 4 16 8.4 C 16 11.6 13 11.8 11 11.8 C 13.4 11.8 16.6 12.2 16.6 15.4 C 16.6 20.2 8.6 20.4 7.4 15.8",
        "4": "M14.4 19 L14.4 5 L6.8 15.4 L17.6 15.4", "5": "M15.8 5 L9 5 L8.2 11.6 C 10.4 9.4 16.6 9.4 16.6 14.4 C 16.6 20 9 20.6 7.6 16",
        "6": "M15.8 7.4 C 13 2.8 7.4 5.4 7.4 13 C 7.4 21 16.8 20.4 16.8 14.4 C 16.8 8.8 8.4 8.8 7.6 14", "7": "M7.4 5 L16.6 5 L10.4 19",
        "8": "M12 11.6 C 6.6 11.6 6.6 5 12 5 C 17.4 5 17.4 11.6 12 11.6 C 5.4 11.6 5.4 19 12 19 C 18.6 19 18.6 11.6 12 11.6 Z",
        "9": "M8.2 16.6 C 11 21.2 16.6 18.6 16.6 11 C 16.6 3 7.2 3.6 7.2 9.6 C 7.2 15.2 15.6 15.2 16.4 10",
        "a": "M6.4 19 L12 5 L17.6 19 M8.4 14.2 L15.6 14.2",
        "b": "M7.6 11.7 L7.6 5 L12.3 5 C 16.6 5 16.6 11.7 12.3 11.7 L7.6 11.7 L7.6 19 L12.8 19 C 17.8 19 17.8 11.7 12.8 11.7",
        "c": "M17.4 8.6 C 14.6 3.2 6.2 4.2 6.2 12 C 6.2 19.8 14.6 20.8 17.4 15.4", "d": "M7.2 5 L7.2 19 L11.2 19 C 19.6 19 19.6 5 11.2 5 Z",
        "e": "M16 5 L8 5 L8 19 L16 19 M8 11.8 L15 11.8", "f": "M16 5 L8 5 L8 19 M8 11.8 L15 11.8",
        "g": "M17.2 8.4 C 14.4 3.2 6 4.2 6 12 C 6 20 14.8 20.6 17.6 16 L17.6 12.4 L12.8 12.4", "h": "M6.8 5 L6.8 19 M17.2 5 L17.2 19 M6.8 11.8 L17.2 11.8",
        "i": "M12 5 L12 19", "j": "M15.4 5 L15.4 14.6 C 15.4 20.6 8 20.6 8 14.8", "k": "M7.6 5 L7.6 19 M16.8 5 L7.6 14 M10.8 11 L17.2 19",
        "l": "M8.4 5 L8.4 19 L16 19", "m": "M5.4 19 L5.4 5 L12 15.4 L18.6 5 L18.6 19", "n": "M6.8 19 L6.8 5 L17.2 19 L17.2 5",
        "o": "M12 5 C 19.8 5 19.8 19 12 19 C 4.2 19 4.2 5 12 5 Z", "p": "M7.8 19 L7.8 5 L12.6 5 C 17.8 5 17.8 13 12.6 13 L7.8 13",
        "q": "M12 5 C 19.8 5 19.8 19 12 19 C 4.2 19 4.2 5 12 5 Z M13.4 14.8 L17.8 19.6", "r": "M7.8 19 L7.8 5 L12.6 5 C 17.6 5 17.6 12.8 12.6 12.8 L7.8 12.8 M12.6 12.8 L16.8 19",
        "s": "M16.4 8.4 C 15.4 3.6 7.8 4 7.8 8.6 C 7.8 13.4 16.8 10.8 16.8 15.4 C 16.8 20.2 8.2 20.4 7.2 15.4", "t": "M6.6 5 L17.4 5 M12 5 L12 19",
        "u": "M6.8 5 L6.8 13.6 C 6.8 21 17.2 21 17.2 13.6 L17.2 5", "v": "M6.4 5 L12 19 L17.6 5", "w": "M4.2 5 L8 19 L12 7.4 L16 19 L19.8 5",
        "x": "M6.8 5 L17.2 19 M17.2 5 L6.8 19", "y": "M6.6 5 L12 12.2 L17.4 5 M12 12.2 L12 19", "z": "M7 5 L17 5 L7 19 L17 19",
    ]
    private static func characters(_ name: String) -> String? {
        if name.count == 1 { return strokes[name.first!] }
        // The numbers up to 50 are there; those below ten with a zero before them, too.
        guard name.count == 2, name.allSatisfy({ ("0"..."9").contains($0) }), Int(name)! <= 50 else { return nil }
        return zip(name, [7.3, 16.7]).map { digit, middle in moved(strokes[digit]!) { ($0 - 12) * 0.68 + middle } }.joined(separator: " ")
    }
    /// An outline of lines and curves with its numbers across made others.
    private static func moved(_ outline: String, _ across: (Double) -> Double) -> String {
        var isAcross = true
        return outline.split(separator: " ").map { token in
            let letter = token.prefix { $0.isLetter }
            guard let number = Double(token.dropFirst(letter.count)) else { return String(token) }
            defer { isAcross.toggle() }
            return letter + "\(isAcross ? across(number) : number)"
        }.joined(separator: " ")
    }

    // MARK: A shape that is filled in part

    private static let shapes: [(name: String, frame: CGRect, corner: CGFloat)] = [
        ("rectangle.portrait", CGRect(x: 5, y: 3, width: 14, height: 18), 2.5), ("rectangle", CGRect(x: 3, y: 5, width: 18, height: 14), 2.5),
        ("square", CGRect(x: 3.5, y: 3.5, width: 17, height: 17), 3), ("circle", CGRect(x: 3.5, y: 3.5, width: 17, height: 17), 8.5),
    ]
    /// How far what is filled lies inside of the line around it, where it is inset.
    private static let inset: CGFloat = 3.3
    private static func partlyFilled(_ name: String) -> SymbolDrawing.Parts? {
        guard name.hasSuffix(".filled"), let shape = shapes.first(where: { name.hasPrefix($0.name + ".") }) else { return nil }
        let words = name.dropFirst(shape.name.count + 1).split(separator: "."), isInset = words.count == 3 && words[1] == "inset"
        guard words.count == 2 || isInset, let part = part(String(words[0])) else { return nil }
        // Thirds and the middle are there of rectangles, inset only; so are the halves of a circle not.
        guard shape.name == "circle" ? !isInset && part.isHalf : part.isHalf || isInset && shape.name != "square" else { return nil }
        let room = isInset ? shape.frame.insetBy(dx: inset, dy: inset) : shape.frame, corner = isInset ? min(shape.corner, 1) : shape.corner
        let filled = CGRect(x: room.minX + part.area.minX * room.width, y: room.minY + part.area.minY * room.height,
                            width: part.area.width * room.width, height: part.area.height * room.height)
        // Where it ends inside of the shape its corners are square, unless it is a thing of its own.
        func radius(_ x: CGFloat, _ y: CGFloat) -> CGFloat { isInset || (x == room.minX || x == room.maxX) && (y == room.minY || y == room.maxY) ? corner : 0 }
        let radii = [radius(filled.minX, filled.minY), radius(filled.maxX, filled.minY), radius(filled.maxX, filled.maxY), radius(filled.minX, filled.maxY)]
        let (x, y, width, height) = (shape.frame.minX, shape.frame.minY, shape.frame.width, shape.frame.height)
        return SymbolDrawing.Parts(filled: rounded(filled, radii), lines: "R \(x) \(y) \(width) \(height) \(shape.corner)")
    }
    /// The part of the unit square that a word names.
    private static func part(_ word: String) -> (area: CGRect, isHalf: Bool)? {
        if word == "center" { return (CGRect(x: 0.25, y: 0.25, width: 0.5, height: 0.5), false) }
        for (size, share) in [("half", 0.5), ("third", 1.0 / 3)] where word.hasSuffix(size) {
            let area: CGRect
            switch word.dropLast(size.count) {
            case "left", "leading": area = CGRect(x: 0, y: 0, width: share, height: 1)
            case "right", "trailing": area = CGRect(x: 1 - share, y: 0, width: share, height: 1)
            case "top": area = CGRect(x: 0, y: 0, width: 1, height: share)
            case "bottom": area = CGRect(x: 0, y: 1 - share, width: 1, height: share)
            default: return nil
            }
            return (area, size == "half")
        }
        return nil
    }
    /// A rectangle with a radius of its own at each corner, from the top left clockwise.
    private static func rounded(_ rect: CGRect, _ radii: [CGFloat]) -> String {
        // How far a curve's control points lie from the corner for it to be a quarter of a circle.
        let share = 1 - 0.5523
        let (a, b, c, d) = (radii[0], radii[1], radii[2], radii[3]), (left, top, right, bottom) = (rect.minX, rect.minY, rect.maxX, rect.maxY)
        func curve(_ x1: CGFloat, _ y1: CGFloat, _ x2: CGFloat, _ y2: CGFloat, _ x: CGFloat, _ y: CGFloat) -> String { " C \(x1) \(y1) \(x2) \(y2) \(x) \(y)" }
        var outline = "M\(left + a) \(top) L\(right - b) \(top)"
        if b > 0 { outline += curve(right - b * share, top, right, top + b * share, right, top + b) }
        outline += " L\(right) \(bottom - c)"
        if c > 0 { outline += curve(right, bottom - c * share, right - c * share, bottom, right - c, bottom) }
        outline += " L\(left + d) \(bottom)"
        if d > 0 { outline += curve(left + d * share, bottom, left, bottom - d * share, left, bottom - d) }
        outline += " L\(left) \(top + a)"
        if a > 0 { outline += curve(left, top + a * share, left + a * share, top, left + a, top) }
        return outline + " Z"
    }
}
