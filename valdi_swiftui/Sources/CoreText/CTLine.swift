import CoreGraphics
import Foundation
import UIKit

// What a text says of a part of itself.
public let kCTFontAttributeName: CFString = "NSFont"
public let kCTForegroundColorAttributeName: CFString = "CTForegroundColor"
public let kCTBackgroundColorAttributeName: CFString = "CTBackgroundColor"
/// How much farther the next letter is than the font says, in points. With 0, letters that go well together are not moved closer either.
public let kCTKernAttributeName: CFString = "NSKern"
/// Room behind each letter, in points. It counts instead of `kCTKernAttributeName`, and letters do not become one.
public let kCTTrackingAttributeName: CFString = "CTTracking"
/// 0 for letters that become one only where they have to, 1 for those that usually do.
public let kCTLigatureAttributeName: CFString = "NSLigature"
/// How far above the line it stands.
public let kCTBaselineOffsetAttributeName: CFString = "CTBaselineOffset"

public enum CTLineTruncationType: UInt32, Sendable { case start = 0, end = 1, middle = 2 }
public struct CTLineBoundsOptions: OptionSet, Sendable {
    public let rawValue: UInt
    public init(rawValue: UInt) { self.rawValue = rawValue }
    public static let excludeTypographicLeading = Self(rawValue: 1), excludeTypographicShifts = Self(rawValue: 1 << 1), useHangingPunctuation = Self(rawValue: 1 << 2)
    public static let useGlyphPathBounds = Self(rawValue: 1 << 3), useOpticalBounds = Self(rawValue: 1 << 4)
}

/// A text in one line.
public final class CTLine: @unchecked Sendable {
    let runs: [CTRun], range: CFRange
    /// Where each character that is written for itself begins and ends, from left to right.
    let clusters: [Cluster]
    struct Cluster { let start: Int, end: Int, left: Double, right: Double, isRightToLeft: Bool, isSpace: Bool, hangs: Bool }
    let width: Double
    /// What the characters of the text are, by which it is cut.
    let ends: [Int: Int]

    init(_ runs: [CTRun], _ range: CFRange, _ ends: [Int: Int]) {
        (self.runs, self.range, self.ends) = (runs, range, ends)
        width = runs.reduce(0) { $0 + $1.width }
        clusters = runs.flatMap { run in
            var found: [Cluster] = [], at = run.start
            for piece in run.pieces {
                let right = at + piece.advance
                if let last = found.last, last.start == piece.cluster { found[found.count - 1] = Cluster(start: last.start, end: last.end, left: last.left, right: right, isRightToLeft: last.isRightToLeft, isSpace: last.isSpace && piece.isSpace, hangs: last.hangs && piece.hangs) } else {
                    found.append(Cluster(start: piece.cluster, end: ends[piece.cluster] ?? piece.cluster + 1, left: at, right: right, isRightToLeft: run.status.contains(.rightToLeft), isSpace: piece.isSpace, hangs: piece.hangs))
                }
                at = right
            }
            return found
        }
    }
}

// MARK: Making one

/// The runs of a text: as long as their attributes and their direction are the same, and the font has glyphs for them or not.
public func CTLineCreateWithAttributedString(_ attrString: CFAttributedString) -> CTLine {
    let writer = LineWriter(attrString)
    return writer.line
}

/// Works out where the glyphs of a text stand.
private struct LineWriter {
    private struct Letter { let start: Int, end: Int, scalars: [Unicode.Scalar], isHeld: Bool, isSpace: Bool, hangs: Bool; var level: Int }
    let line: CTLine
    init(_ text: NSAttributedString) {
        let string = text.string
        var letters: [Letter] = [], spans: [(range: NSRange, says: [NSAttributedString.Key: Any], font: CTFont)] = [], ends: [Int: Int] = [:], at = 0
        text.enumerateAttributes(in: NSRange(location: 0, length: text.length), options: []) { says, range, _ in
            spans.append((range, says, says[NSAttributedString.Key(kCTFontAttributeName)] as? CTFont ?? CTFontCreateWithName("Helvetica", 12, nil)))
        }
        var span = 0
        for character in string {
            let end = at + character.utf16.count
            while span + 1 < spans.count, spans[span].range.location + spans[span].range.length <= at { span += 1 }
            let own = spans[span].font.face?.file.written(character)
            letters.append(Letter(start: at, end: end, scalars: own ?? FontFile.seen(character), isHeld: own != nil, isSpace: character.isWhitespace, hangs: character.hangs, level: Self.direction(character)))
            ends[at] = end
            at = end
        }
        Self.settle(&letters, spans.first?.says[.paragraphStyle] as? NSParagraphStyle)

        // Parts that are written in one go, in the order of the text.
        struct Part { let letters: Range<Int>, span: Int, level: Int, isHeld: Bool }
        var parts: [Part] = [], from = 0
        span = 0
        func spanOf(_ letter: Int) -> Int { spans.lastIndex { $0.range.location <= letters[letter].start } ?? 0 }
        while from < letters.count {
            let own = spanOf(from), limit = spans[own].range.location + spans[own].range.length
            var to = from + 1
            while to < letters.count, letters[to].start < limit, letters[to].level == letters[from].level, letters[to].isHeld == letters[from].isHeld { to += 1 }
            parts.append(Part(letters: from..<to, span: own, level: letters[from].level, isHeld: letters[from].isHeld))
            from = to
        }
        // Those of a higher level turn around, from the highest on.
        let levels = parts.map(\.level)
        if let most = levels.max(), most > 0 {
            for level in stride(from: most, to: 0, by: -1) {
                var start = 0
                while start < parts.count {
                    guard parts[start].level >= level else { start += 1; continue }
                    var end = start
                    while end < parts.count, parts[end].level >= level { end += 1 }
                    parts[start..<end].reverse()
                    start = end
                }
            }
        }

        var runs: [CTRun] = [], x = 0.0
        for part in parts {
            let (_, says, font) = spans[part.span], here = letters[part.letters], isRightToLeft = part.level % 2 == 1
            func number(_ key: CFString) -> Double? {
                switch says[NSAttributedString.Key(key)] {
                case let number as Double: number
                case let number as CGFloat: Double(number)
                case let number as Float: Double(number)
                case let number as Int: Double(number)
                case let number as NSNumber: number.doubleValue
                default: nil
                }
            }
            let tracking = number(kCTTrackingAttributeName).flatMap { $0 == 0 ? nil : $0 }, kern = number(kCTKernAttributeName), room = tracking ?? kern ?? 0
            var pieces: [CTRun.Piece] = []
            // The font's matrix makes its glyphs larger, and so the way from one to the next. The line itself goes on straight.
            let matrix = font._matrix, shape = CGAffineTransform(a: matrix.a, b: 0, c: matrix.c, d: matrix.d, tx: 0, ty: 0)
            if part.isHeld, let face = font.face {
                let text = here.flatMap { letter in letter.scalars.map { (scalar: $0, cluster: letter.start) } }, unit = font.unit
                let shaped = face.shape(text, size: Double(font.pointSize), isLoose: number(kCTLigatureAttributeName).map { $0 == 0 } ?? (tracking != nil), isKerned: tracking != nil || kern != 0,
                                        hasTabularDigits: font._kind == .monospacedDigit)
                pieces = shaped.map { glyph in
                    let place = CGPoint(x: glyph.x * unit, y: glyph.y * unit).applying(shape)
                    return CTRun.Piece(glyph: glyph.glyph, cluster: glyph.cluster, advance: glyph.advance * unit * Double(shape.a), x: Double(place.x), y: Double(place.y))
                }
                // A character without anything to be seen, such as the end of a line, has the glyph of a space, and no width.
                let space = file(font)?.glyph(" ") ?? 0, seen = Set(text.map(\.cluster))
                for letter in here where !seen.contains(letter.start) {
                    pieces.insert(CTRun.Piece(glyph: space, cluster: letter.start, advance: 0), at: pieces.firstIndex { $0.cluster > letter.start } ?? pieces.endIndex)
                }
            } else {
                pieces = here.map { letter in
                    let text = String(String.UnicodeScalarView(letter.scalars))
                    return CTRun.Piece(glyph: 0, cluster: letter.start, advance: (HeldFonts.width(text, font) ?? font.face.map { $0.advance(0) * font.unit } ?? Double(font.pointSize)) * Double(shape.a))
                }
            }
            let spaces = Set(here.lazy.filter(\.isSpace).map(\.start)), marks = Set(here.lazy.filter(\.hangs).map(\.start)), tabs = Set(here.lazy.filter { $0.scalars == ["\t"] }.map(\.start))
            for index in pieces.indices {
                let isLast = index + 1 == pieces.count || pieces[index + 1].cluster != pieces[index].cluster
                (pieces[index].isSpace, pieces[index].hangs) = (spaces.contains(pieces[index].cluster), marks.contains(pieces[index].cluster))
                if isLast { pieces[index].advance += room }
                // To the next of the stops that a paragraph has where it says nothing of them.
                if tabs.contains(pieces[index].cluster) {
                    let before = x + pieces[..<index].reduce(0) { $0 + $1.advance }
                    (pieces[index].glyph, pieces[index].advance) = (file(font)?.glyph(" ") ?? 0, ((before / 28).rounded(.down) + 1) * 28 - before)
                }
            }
            if isRightToLeft { pieces.reverse() }
            let shift = CGFloat(number(kCTBaselineOffsetAttributeName) ?? number(NSAttributedString.Key.baselineOffset.rawValue) ?? 0)
            var attributes = says
            attributes[NSAttributedString.Key(kCTFontAttributeName)] = font
            let run = CTRun(pieces, attributes, font, CFRange(location: here.first!.start, length: here.last!.end - here.first!.start), isRightToLeft: isRightToLeft, shift: shift, from: x)
            runs.append(run)
            x += run.width
        }
        line = CTLine(runs, CFRange(location: 0, length: at), ends)
    }

    // MARK: Direction

    private static let left = 0, right = 1, number = 2, other = 3
    private static func direction(_ character: Character) -> Int {
        let scalar = character.unicodeScalars.first!
        switch scalar.value {
        case 0x660...0x669, 0x6F0...0x6F9: return number
        case 0x590...0x8FF, 0x200F, 0xFB1D...0xFDFF, 0xFE70...0xFEFE, 0x10800...0x10FFF, 0x1E800...0x1EFFF: return right
        default: return scalar.properties.isAlphabetic || character.isLetter ? left : character.isNumber ? number : other
        }
    }
    /// From what each letter is to how often its direction turns: 0 for what goes from the left, 1 for what goes from the right in it, 2 for numbers and what goes from the left in that.
    private static func settle(_ letters: inout [Letter], _ style: NSParagraphStyle?) {
        let whole = switch style?.baseWritingDirection ?? .natural {
        case .leftToRight: 0
        case .rightToLeft: 1
        case .natural: letters.first { $0.level == left || $0.level == right }?.level ?? 0
        }
        guard whole == 1 || letters.contains(where: { $0.level == right }) else {
            for index in letters.indices { letters[index].level = 0 }
            return
        }
        var last = whole
        var kinds = letters.map(\.level)
        for index in kinds.indices {
            if kinds[index] == left || kinds[index] == right { last = kinds[index] } else if kinds[index] == number, last == left { kinds[index] = left }
        }
        // What has no direction goes with what is around it, if that is one.
        var index = 0
        while index < kinds.count {
            guard kinds[index] == other else { index += 1; continue }
            var end = index
            while end < kinds.count, kinds[end] == other { end += 1 }
            func side(_ kind: Int) -> Int { kind == number ? right : kind }
            let before = index == 0 ? whole : side(kinds[index - 1]), after = end == kinds.count ? whole : side(kinds[end])
            for at in index..<end { kinds[at] = before == after ? before : whole }
            index = end
        }
        for index in letters.indices { letters[index].level = switch kinds[index] { case right: 1; case number: 2; default: whole * 2 } }
        // Spaces at the end of the line stand at its end.
        for index in letters.indices.reversed() { guard letters[index].isSpace else { break }; letters[index].level = whole }
    }
}
private func file(_ font: CTFont) -> FontFile? { font.face?.file }
extension FontFile {
    /// What of a character the font writes, that is empty for one that is not to be seen; nil if it has no glyph for a part of it.
    func written(_ character: Character) -> [Unicode.Scalar]? {
        let whole = Self.seen(character)
        func isHeld(_ scalars: [Unicode.Scalar]) -> Bool { scalars.allSatisfy { glyph($0) != 0 } }
        // A letter with an accent may be one glyph, or two that the font puts together. One that is alone stays the one that it is.
        if whole.count == 1, isHeld(whole) { return whole }
        let joined = Array(String(String.UnicodeScalarView(whole)).precomposedStringWithCanonicalMapping.unicodeScalars)
        return isHeld(joined) ? joined : isHeld(whole) ? whole : nil
    }
    /// Without ends of lines, marks of direction, and what joins and chooses glyphs. With a tab.
    static func seen(_ character: Character) -> [Unicode.Scalar] {
        character.unicodeScalars.filter { $0 == "\t" || !($0.value < 0x20 || $0.value == 0x7F || $0.value == 0x2028 || $0.value == 0x2029 || $0.properties.isDefaultIgnorableCodePoint) }
    }
}

/// The line as it is if it is no wider than `width`; else one without what is too much, and with the token in its place. Nil if not even the token has room.
public func CTLineCreateTruncatedLine(_ line: CTLine, _ width: Double, _ truncationType: CTLineTruncationType, _ truncationToken: CTLine?) -> CTLine? {
    guard line.width > width else { return line }
    let free = width - (truncationToken?.width ?? 0)
    guard free >= 0 else { return nil }
    let all = line.clusters
    var (first, last) = (0, all.count)
    var used = 0.0
    // From the left, from the right, or from both in turn.
    var isLeft = truncationType != .start
    while first < last {
        let next = isLeft ? all[first] : all[last - 1]
        guard used + next.right - next.left <= free else { break }
        used += next.right - next.left
        if isLeft { first += 1 } else { last -= 1 }
        if truncationType == .middle { isLeft.toggle() }
    }
    var runs: [CTRun] = [], x = 0.0
    func add(_ run: CTRun) { runs.append(run.moved(by: x - run.start)); x += run.width }
    /// Of what was in the line from there to there.
    func addPart(_ range: Range<Int>) {
        guard !range.isEmpty else { return }
        let (from, to) = (all[range.lowerBound].left, all[range.upperBound - 1].right)
        for run in line.runs {
            var at = run.start
            let pieces = run.pieces.filter { piece in defer { at += piece.advance }; return at >= from - 1e-6 && at + piece.advance <= to + 1e-6 }
            guard let low = pieces.map(\.cluster).min(), let high = pieces.map({ line.ends[$0.cluster] ?? $0.cluster + 1 }).max() else { continue }
            add(CTRun(pieces, run.attributes, run.font, CFRange(location: low, length: high - low), isRightToLeft: run.status.contains(.rightToLeft), shift: run.shift, from: 0))
        }
    }
    addPart(0..<first)
    truncationToken?.runs.forEach(add)
    addPart(last..<all.count)
    return CTLine(runs, line.range, line.ends)
}
/// The line as wide as `justificationWidth`, or a part of the way there: its spaces take what is free, and give what is missing.
public func CTLineCreateJustifiedLine(_ line: CTLine, _ justificationFactor: CGFloat, _ justificationWidth: Double) -> CTLine? {
    let trailing = CTLineGetTrailingWhitespaceWidth(line), free = (justificationWidth - line.width + trailing) * Double(min(max(justificationFactor, 0), 1))
    guard free != 0 else { return line }
    let end = line.width - trailing
    // Without any space in it, all of its letters do.
    var places = line.clusters.filter { $0.isSpace && $0.right <= end + 1e-6 }
    if places.isEmpty { places = line.clusters.filter { $0.right < end - 1e-6 } }
    guard !places.isEmpty else { return nil }
    let share = free / Double(places.count), starts = Set(places.map(\.start))
    var runs: [CTRun] = [], x = 0.0
    for run in line.runs {
        var pieces = run.pieces
        for index in pieces.indices where starts.contains(pieces[index].cluster) && (index + 1 == pieces.count || pieces[index + 1].cluster != pieces[index].cluster) { pieces[index].advance += share }
        let wider = CTRun(pieces, run.attributes, run.font, run.range, isRightToLeft: run.status.contains(.rightToLeft), shift: run.shift, from: x)
        runs.append(wider)
        x += wider.width
    }
    return CTLine(runs, line.range, line.ends)
}

// MARK: What it says of itself

public func CTLineGetGlyphCount(_ line: CTLine) -> CFIndex { line.runs.reduce(0) { $0 + $1.pieces.count } }
/// The `CTRun`s, from left to right.
public func CTLineGetGlyphRuns(_ line: CTLine) -> CFArray { line.runs }
public func CTLineGetStringRange(_ line: CTLine) -> CFRange { line.range }

@discardableResult
public func CTLineGetTypographicBounds(_ line: CTLine, _ ascent: UnsafeMutablePointer<CGFloat>?, _ descent: UnsafeMutablePointer<CGFloat>?, _ leading: UnsafeMutablePointer<CGFloat>?) -> Double {
    ascent?.pointee = line.runs.map { CTFontGetAscent($0.font) + $0.shift }.max() ?? 0
    descent?.pointee = line.runs.map { CTFontGetDescent($0.font) - $0.shift }.max() ?? 0
    leading?.pointee = line.runs.map { CTFontGetLeading($0.font) }.max() ?? 0
    return line.width
}
/// From the bottom left up, with the line's own beginning at 0. No font here says where the optical edges of its glyphs are: then they are those of the
/// font's height and of the way that each glyph takes. The language extents (`includeLanguageExtents`) nobody says, and so they are not there.
public func CTLineGetBoundsWithOptions(_ line: CTLine, _ options: CTLineBoundsOptions) -> CGRect {
    let isOptical = options.contains(.useOpticalBounds), hangs = options.contains(.useHangingPunctuation)
    // What hangs at either end is in the margin.
    let shown = hangs ? line.withoutHanging : 0...line.width
    func shift(_ run: CTRun) -> CGFloat { options.contains(.excludeTypographicShifts) ? 0 : run.shift }
    if options.contains(.useGlyphPathBounds), !isOptical {
        var all = CGRect.null
        for run in line.runs {
            var at = run.start
            for (glyph, (place, piece)) in zip(run.glyphs.all, zip(run.positions.all, run.pieces)) {
                defer { at += piece.advance }
                guard at >= shown.lowerBound - 1e-6, at + piece.advance <= shown.upperBound + 1e-6, let path = CTFontCreatePathForGlyph(run.font, glyph, nil) else { continue }
                all = all.union(tightBox(path).offsetBy(dx: place.x, dy: place.y - run.shift + shift(run)))
            }
        }
        return all
    }
    guard !line.runs.isEmpty else { return .zero }
    let up = line.runs.map { CTFontGetAscent($0.font) + shift($0) }.max()!, down = line.runs.map { CTFontGetDescent($0.font) - shift($0) }.max()!
    let gap = isOptical || options.contains(.excludeTypographicLeading) ? 0 : max(line.runs.map { CTFontGetLeading($0.font) }.max()!, 0)
    return CGRect(x: CGFloat(shown.lowerBound), y: -down - gap, width: CGFloat(shown.upperBound - shown.lowerBound), height: up + down + gap)
}
extension CTLine {
    /// From where to where the line goes without the marks at its ends that may stand in the margin: one at the start, and one before the spaces at the end.
    fileprivate var withoutHanging: ClosedRange<Double> {
        var (left, right) = (0.0, width)
        guard clusters.contains(where: { !$0.isSpace && !$0.hangs }) else { return left...right }
        if let first = clusters.first, first.hangs { left = first.right }
        if let last = clusters.last(where: { !$0.isSpace }), last.hangs { right = last.left }
        return left...max(left, right)
    }
}
extension Character {
    /// Periods, commas, hyphens, dashes, quotation marks and asterisks.
    fileprivate var hangs: Bool {
        guard let scalar = unicodeScalars.first, unicodeScalars.count == 1 else { return false }
        switch scalar.properties.generalCategory {
        case .dashPunctuation, .initialPunctuation, .finalPunctuation: return true
        default: return ".,*\"'\u{201A}\u{201E}\u{2026}\u{3001}\u{3002}\u{FF0C}\u{FF0E}\u{300C}\u{300D}\u{300E}\u{300F}\u{FF0A}".unicodeScalars.contains(scalar)
        }
    }
}
public func CTLineGetTrailingWhitespaceWidth(_ line: CTLine) -> Double {
    guard let last = line.clusters.map(\.end).max() else { return 0 }
    var width = 0.0, end = last
    for cluster in line.clusters.sorted(by: { $0.start > $1.start }) {
        guard cluster.isSpace, cluster.end == end else { break }
        width += cluster.right - cluster.left
        end = cluster.start
    }
    return width
}
/// How far to go before a line that is to stand at the left (0), at the right (1) or between them.
public func CTLineGetPenOffsetForFlush(_ line: CTLine, _ flushFactor: CGFloat, _ flushWidth: Double) -> Double {
    max((flushWidth - line.width + CTLineGetTrailingWhitespaceWidth(line)) * Double(min(max(flushFactor, 0), 1)), 0)
}

// MARK: Places in the text

/// Of the character that a new one would be put before.
public func CTLineGetStringIndexForPosition(_ line: CTLine, _ position: CGPoint) -> CFIndex {
    guard let first = line.clusters.first, let last = line.clusters.last else { return kCFNotFound }
    let x = Double(position.x)
    let cluster = line.clusters.first { x < $0.right } ?? last
    if x < first.left { return first.isRightToLeft ? first.end : first.start }
    // Of several characters that are one glyph, each has its share of it.
    let count = max(cluster.end - cluster.start, 1), share = cluster.right > cluster.left ? min(max((x - cluster.left) / (cluster.right - cluster.left), 0), 1) : 1
    let steps = line.ends[cluster.start] == cluster.end ? 1 : count
    let part = Int((share * Double(steps)).rounded())
    let offset = steps == 1 ? part * count : part
    return cluster.isRightToLeft ? cluster.end - offset : cluster.start + offset
}
/// Where the caret stands before a character. Where the direction turns there are two such places, and the second is that behind the character before it.
@discardableResult
public func CTLineGetOffsetForStringIndex(_ line: CTLine, _ charIndex: CFIndex, _ secondaryOffset: UnsafeMutablePointer<CGFloat>?) -> CGFloat {
    let before = line.clusters.first { $0.end == charIndex }.map { $0.isRightToLeft ? $0.left : $0.right }
    let at = line.clusters.first { $0.start <= charIndex && charIndex < $0.end }.map { cluster in
        let share = Double(charIndex - cluster.start) / Double(cluster.end - cluster.start) * (cluster.right - cluster.left)
        return cluster.isRightToLeft ? cluster.right - share : cluster.left + share
    }
    let primary = at ?? before ?? 0
    secondaryOffset?.pointee = CGFloat(before ?? primary)
    return CGFloat(primary)
}
/// Tells of both edges of every character, from left to right, until the block says that it is enough.
public func CTLineEnumerateCaretOffsets(_ line: CTLine, _ block: @escaping (Double, CFIndex, Bool, UnsafeMutablePointer<Bool>) -> Void) {
    var isEnough = false
    for cluster in line.clusters {
        for (place, isLeading) in cluster.isRightToLeft ? [(cluster.left, false), (cluster.right, true)] : [(cluster.left, true), (cluster.right, false)] {
            block(place, cluster.start, isLeading, &isEnough)
            if isEnough { return }
        }
    }
}
