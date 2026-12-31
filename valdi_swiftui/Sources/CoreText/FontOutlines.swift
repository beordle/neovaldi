import CoreGraphics

/// A font at a place on its axes: how wide its glyphs are, what they look like, and how they stand beside each other.
final class FontFace: @unchecked Sendable {
    let file: FontFile
    let place: [Double]
    let layout: LayoutTables
    private let widths: (store: VariationStore, map: Int?)?
    /// The app may ask from any thread.
    private let lock = NSLock()
    private var outlines: [Int: [CGPath._Element]] = [:]
    private var areas: [Int: CGPath] = [:]

    init(_ file: FontFile, _ values: [String: Double]) {
        self.file = file
        place = file.place(values)
        let read = file.read
        widths = file["HVAR"].map { at in (VariationStore(file, at + read.u32(at + 4), file.place(values)), read.u32(at + 8) == 0 ? nil : at + read.u32(at + 8)) }
        layout = LayoutTables(file, place)
    }

    func advance(_ glyph: Int) -> Double {
        guard glyph < file.glyphCount else { return 0 }
        let own = Double(file.metrics(glyph).advance)
        guard let (store, map) = widths else { return own }
        guard let map else { return own + store.change(0, glyph).rounded() }
        let read = file.read, format = read.u16(map), size = (format >> 4 & 3) + 1, bits = (format & 0xF) + 1
        let from = map + 4 + size * min(glyph, read.u16(map + 2) - 1), entry = (0..<size).reduce(0) { $0 << 8 | read.u8(from + $1) }
        return own + store.change(entry >> bits, entry & (1 << bits - 1)).rounded()
    }

    // MARK: Outlines

    /// The curves of a glyph, from the baseline up; none for a space, and for a glyph that is not there.
    func outline(_ glyph: Int) -> [CGPath._Element] {
        lock.lock()
        defer { lock.unlock() }
        if let known = outlines[glyph] { return known }
        let path = curves(points(glyph, 0))
        outlines[glyph] = path
        return path
    }

    /// The area of a glyph. Fonts lay the strokes of a letter over each other, which nobody sees who only fills them; whoever draws along its edge, or
    /// gives it to glass, would see lines within. Goes around the same way as the outline: contours that meet those of others fill as before.
    func area(_ glyph: Int) -> CGPath {
        let outline = outline(glyph)
        lock.lock()
        defer { lock.unlock() }
        if let known = areas[glyph] { return known }
        let strokes = CGPath(_elements: outline)
        var area = strokes.normalized()
        if strokes.lines().reduce(0, { $0 + $1.area }) * area.lines().reduce(0, { $0 + $1.area }) < 0 {
            let back = CGMutablePath()
            for line in area.lines() { back.addLines(between: line.points.reversed()); back.closeSubpath() }
            area = back
        }
        areas[glyph] = area
        return area
    }

    private struct Point { var x: Double, y: Double, isOn: Bool, isLast: Bool }
    /// The points of its contours. The four that say where it begins and ends move it, and are not among them.
    private func points(_ glyph: Int, _ depth: Int) -> [Point] {
        guard depth < 8, let start = file.outline(glyph) else { return [] }
        let read = file.read, count = read.i16(start), metrics = file.metrics(glyph)
        let ends = [(Double(read.i16(start + 2) - metrics.left), 0.0), (Double(read.i16(start + 2) - metrics.left + metrics.advance), 0), (0, 0), (0, 0)]
        var points: [Point]
        var origin: Double
        if count >= 0 {
            points = simple(start, count)
            let moves = changes(glyph, points.map { ($0.x, $0.y) } + ends, contours: points.indices.filter { points[$0].isLast })
            for index in points.indices { points[index].x += moves[index].0; points[index].y += moves[index].1 }
            origin = ends[0].0 + moves[points.count].0
        } else {
            struct Part { let glyph: Int, isPlaced: Bool; var x: Double, y: Double; let a, b, c, d: Double }
            var parts: [Part] = [], at = start + 10, flags = 0x20
            while flags & 0x20 != 0 {
                flags = read.u16(at)
                let glyph = read.u16(at + 2)
                at += 4
                let (x, y) = flags & 1 != 0 ? (read.i16(at), read.i16(at + 2)) : (read.i8(at), read.i8(at + 1))
                at += flags & 1 != 0 ? 4 : 2
                var (a, b, c, d) = (1.0, 0.0, 0.0, 1.0)
                if flags & 8 != 0 { a = read.part(at); d = a; at += 2 } else if flags & 0x40 != 0 { (a, d) = (read.part(at), read.part(at + 2)); at += 4 } else if flags & 0x80 != 0 {
                    (a, b, c, d) = (read.part(at), read.part(at + 2), read.part(at + 4), read.part(at + 6))
                    at += 8
                }
                parts.append(Part(glyph: glyph, isPlaced: flags & 2 != 0, x: Double(x), y: Double(y), a: a, b: b, c: c, d: d))
            }
            let moves = changes(glyph, parts.map { ($0.x, $0.y) } + ends, contours: nil)
            points = []
            for (index, part) in parts.enumerated() {
                let own = self.points(part.glyph, depth + 1).map { Point(x: $0.x * part.a + $0.y * part.c, y: $0.x * part.b + $0.y * part.d, isOn: $0.isOn, isLast: $0.isLast) }
                var (x, y) = (part.x + moves[index].0, part.y + moves[index].1)
                // Else one of its points lies on one of those before it.
                if !part.isPlaced {
                    let (there, here) = (Int(part.x) & 0xFFFF, Int(part.y) & 0xFFFF)
                    (x, y) = there < points.count && here < own.count ? (points[there].x - own[here].x, points[there].y - own[here].y) : (0, 0)
                }
                points += own.map { Point(x: $0.x + x, y: $0.y + y, isOn: $0.isOn, isLast: $0.isLast) }
            }
            origin = ends[0].0 + moves[parts.count].0
        }
        if origin == 0 { origin = 0 }
        return points.map { Point(x: $0.x - origin, y: $0.y, isOn: $0.isOn, isLast: $0.isLast) }
    }
    private func simple(_ start: Int, _ contours: Int) -> [Point] {
        guard contours > 0 else { return [] }
        let read = file.read, ends = (0..<contours).map { read.u16(start + 10 + 2 * $0) }, count = ends[contours - 1] + 1
        var at = start + 10 + 2 * contours
        at += 2 + read.u16(at)
        var flags: [Int] = []
        while flags.count < count {
            let flag = read.u8(at)
            at += 1
            flags.append(flag)
            if flag & 8 != 0 { flags += Array(repeating: flag, count: read.u8(at)); at += 1 }
        }
        func numbers(_ isShort: Int, _ isSame: Int) -> [Double] {
            var value = 0
            return flags.prefix(count).map { flag in
                if flag & isShort != 0 { value += flag & isSame != 0 ? read.u8(at) : -read.u8(at); at += 1 } else if flag & isSame == 0 { value += read.i16(at); at += 2 }
                return Double(value)
            }
        }
        let xs = numbers(2, 16), ys = numbers(4, 32), last = Set(ends)
        return (0..<count).map { Point(x: xs[$0], y: ys[$0], isOn: flags[$0] & 1 != 0, isLast: last.contains($0)) }
    }

    /// How far each point goes with the place on the axes (`gvar`). With `contours`, the last points of them, those that nothing is said of go with
    /// their neighbours that something is said of.
    private func changes(_ glyph: Int, _ points: [(Double, Double)], contours: [Int]?) -> [(Double, Double)] {
        var all = Array(repeating: (0.0, 0.0), count: points.count)
        guard let gvar = file["gvar"], place.contains(where: { $0 != 0 }), glyph < file.read.u16(gvar + 12) else { return all }
        let read = file.read, axes = read.u16(gvar + 4), shared = gvar + read.u32(gvar + 8), isLong = read.u16(gvar + 14) & 1 != 0
        let offsets = isLong ? [read.u32(gvar + 20 + 4 * glyph), read.u32(gvar + 24 + 4 * glyph)] : [2 * read.u16(gvar + 20 + 2 * glyph), 2 * read.u16(gvar + 22 + 2 * glyph)]
        guard offsets[0] < offsets[1] else { return all }
        let start = gvar + read.u32(gvar + 16) + offsets[0], count = read.u16(start)
        var header = start + 4, data = start + read.u16(start + 2)
        /// The numbers of points, or nil for all of them.
        func numbers(_ at: inout Int) -> [Int]? {
            var count = read.u8(at)
            at += 1
            if count == 0 { return nil }
            if count & 0x80 != 0 { count = (count & 0x7F) << 8 | read.u8(at); at += 1 }
            var found: [Int] = [], last = 0
            while found.count < count {
                let control = read.u8(at)
                at += 1
                for _ in 0...(control & 0x7F) {
                    if control & 0x80 != 0 { last += read.u16(at); at += 2 } else { last += read.u8(at); at += 1 }
                    found.append(last)
                }
            }
            return found
        }
        func deltas(_ at: inout Int, _ count: Int) -> [Double] {
            var found: [Double] = []
            while found.count < count {
                let control = read.u8(at)
                at += 1
                for _ in 0...(control & 0x3F) {
                    if control & 0x80 != 0 { found.append(0) } else if control & 0x40 != 0 { found.append(Double(read.i16(at))); at += 2 } else { found.append(Double(read.i8(at))); at += 1 }
                }
            }
            return found
        }
        let sharedNumbers = count & 0x8000 != 0 ? numbers(&data) : nil
        for _ in 0..<(count & 0xFFF) {
            let size = read.u16(header), index = read.u16(header + 2)
            header += 4
            var peaks = shared + 2 * axes * (index & 0xFFF)
            if index & 0x8000 != 0 { peaks = header; header += 2 * axes }
            let ends = index & 0x4000 != 0 ? header : nil
            if ends != nil { header += 4 * axes }
            let part = (0..<axes).reduce(1.0) { part, axis in
                let peak = read.part(peaks + 2 * axis)
                return part * VariationStore.part(place[axis], ends.map { read.part($0 + 2 * axis) } ?? min(peak, 0), peak, ends.map { read.part($0 + 2 * (axes + axis)) } ?? max(peak, 0))
            }
            var at = data
            data += size
            guard part != 0 else { continue }
            let own = index & 0x2000 != 0 ? numbers(&at) : sharedNumbers, moved = own ?? Array(points.indices)
            let xs = deltas(&at, moved.count), ys = deltas(&at, moved.count)
            var moves: [(Double, Double)?] = Array(repeating: nil, count: points.count)
            for (index, point) in moved.enumerated() where point < points.count { moves[point] = (xs[index], ys[index]) }
            if own != nil, let contours { fill(&moves, points, contours) }
            for (index, move) in moves.enumerated() { if let move { all[index].0 += part * move.0; all[index].1 += part * move.1 } }
        }
        return all
    }
    /// Points between two that move go between them, and those beyond go as far as the nearer.
    private func fill(_ moves: inout [(Double, Double)?], _ points: [(Double, Double)], _ contours: [Int]) {
        func between(_ at: Double, _ a: Double, _ b: Double, _ moveA: Double, _ moveB: Double) -> Double {
            if a == b { return moveA == moveB ? moveA : 0 }
            if at <= min(a, b) { return a < b ? moveA : moveB }
            if at >= max(a, b) { return a < b ? moveB : moveA }
            return moveA + (moveB - moveA) * (at - a) / (b - a)
        }
        var first = 0
        for last in contours {
            defer { first = last + 1 }
            let told = (first...last).filter { moves[$0] != nil }
            guard !told.isEmpty else { continue }
            for (index, from) in told.enumerated() {
                let to = told[(index + 1) % told.count], a = moves[from]!, b = moves[to]!
                var point = from == last ? first : from + 1
                while point != to, point != from {
                    moves[point] = (between(points[point].0, points[from].0, points[to].0, a.0, b.0), between(points[point].1, points[from].1, points[to].1, a.1, b.1))
                    point = point == last ? first : point + 1
                }
            }
        }
    }

    private func curves(_ points: [Point]) -> [CGPath._Element] {
        var path: [CGPath._Element] = [], first = 0
        func at(_ point: Point) -> CGPoint { CGPoint(x: point.x, y: point.y) }
        func middle(_ a: Point, _ b: Point) -> Point { Point(x: (a.x + b.x) / 2, y: (a.y + b.y) / 2, isOn: true, isLast: false) }
        for last in points.indices where points[last].isLast {
            var contour = Array(points[first...last])
            first = last + 1
            guard contour.count > 1 else { continue }
            // Between two that bend a curve lies one that is on it.
            if let on = contour.firstIndex(where: \.isOn) { contour = Array(contour[on...] + contour[..<on]) } else { contour.insert(middle(contour[contour.count - 1], contour[0]), at: 0) }
            path.append(.move(at(contour[0])))
            var bend: Point?
            for point in contour.dropFirst() + [contour[0]] {
                if let control = bend {
                    path.append(.quadCurve(at(point.isOn ? point : middle(control, point)), control: at(control)))
                    bend = point.isOn ? nil : point
                } else if point.isOn { path.append(.line(at(point))) } else { bend = point }
            }
            path.append(.close)
        }
        return path
    }
}
