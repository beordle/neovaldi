import Foundation

/// Lays out a text whose parts differ, or whose lines stand otherwise than the font has them. The engine measures and draws
/// stretches of one font; which of them make a line, and where they stand in it, is found here.
@MainActor struct Typesetter {
    struct Fragment { var piece: Int; var text: String; var frame: CGRect; var baseline: CGFloat }
    struct Line { var fragments: [Fragment] = []; var width: CGFloat = 0; var top: CGFloat = 0; var height: CGFloat = 0; var baseline: CGFloat = 0 }
    struct Block { var lines: [Line] = []; var size = CGSize.zero; var isCut = false }
    /// A picture in the text: how large it is, and where the baseline of the text goes through it.
    struct Picture { var size: CGSize; var baseline: CGFloat }

    let pieces: [TextPiece]
    let pictures: [Picture]
    let backend: any ElementBackend
    /// Between the bottom of one line and the top of the next.
    var lineSpacing: CGFloat = 0
    var lineHeight: AttributedString.LineHeight?
    var alignment = TextAlignment.leading
    var truncation = Text.TruncationMode.tail
    /// All fonts get so much of their size.
    var scale: CGFloat = 1
    /// How much closer all letters stand.
    var tightening: CGFloat = 0

    /// One character, with the piece that it is of.
    private struct Glyph { let character: Character; let piece: Int }
    private struct Metrics { var above: CGFloat = 0; var below: CGFloat = 0; var pointSize: CGFloat = 0; var leading: CGFloat = 0 }

    private func font(_ piece: Int) -> String {
        var font = pieces[piece].font
        font.size *= scale
        return font.attribute
    }
    func spacing(_ piece: Int) -> CGFloat { (pieces[piece].spacing * scale - tightening * pieces[piece].font.size) / pieces[piece].font.stretch }
    private func measure(_ text: String, _ piece: Int) -> TextMeasure {
        var measure = backend.measureText(text, font: font(piece), maxWidth: nil, maxLines: 1, letterSpacing: spacing(piece))
        measure.size.width *= pieces[piece].font.stretch
        return measure
    }
    /// What the engine gives a text beyond its letters, so that it is not cut: stretches beside each other have it once.
    private func slack(_ piece: Int) -> CGFloat { max(0, 2 * measure("x", piece).size.width - measure("xx", piece).size.width) }
    private func width(_ glyphs: ArraySlice<Glyph>) -> CGFloat {
        stretches(glyphs).reduce(0) { $0 + width($1.text, $1.piece) }
    }
    private func width(_ text: String, _ piece: Int) -> CGFloat {
        if case .image(let index) = pieces[piece].content { return pictures[index].size.width * scale }
        // Spaces at the ends may not be measured with the text.
        let body = text.trimmingCharacters(in: .whitespaces), spaces = text.count - body.count, slack = slack(piece)
        let space = spaces == 0 ? 0 : measure("x x", piece).size.width - measure("xx", piece).size.width
        return (body.isEmpty ? 0 : measure(body, piece).size.width - slack) + CGFloat(spaces) * space
    }
    private func stretches(_ glyphs: ArraySlice<Glyph>) -> [(piece: Int, text: String)] {
        var all: [(piece: Int, text: String)] = []
        for glyph in glyphs {
            if all.last?.piece == glyph.piece { all[all.count - 1].text.append(glyph.character) } else { all.append((glyph.piece, String(glyph.character))) }
        }
        return all
    }

    func layout(width limit: CGFloat?, height: CGFloat?, maxLines: Int) -> Block {
        var glyphs: [Glyph] = []
        for (index, piece) in pieces.enumerated() {
            if case .text(let text) = piece.content { glyphs += text.map { Glyph(character: $0, piece: index) } } else { glyphs.append(Glyph(character: "\u{FFFC}", piece: index)) }
        }
        let ranges = breakLines(glyphs, limit ?? .infinity)
        var block = Block(), y: CGFloat = 0, last = 0
        for (index, range) in ranges.enumerated() {
            // An empty line is as high as the font that it is written in.
            let content = glyphs[range].last?.character.isNewline == true ? glyphs[range].dropLast() : glyphs[range]
            let metrics = metrics(content.isEmpty ? glyphs[range].map(\.piece) + (range.isEmpty ? [max(range.lowerBound - 1, 0)].compactMap { glyphs.indices.contains($0) ? glyphs[$0].piece : 0 } : []) : content.map(\.piece))
            var line = place(content, metrics)
            let gap = index == 0 ? 0 : lineSpacing * scale
            // The first line is there whatever room there is.
            if index > 0, maxLines > 0 && index >= maxLines || height.map({ y + gap + line.height > $0 + 0.5 }) == true { block.isCut = true; break }
            y += gap
            line.top = y
            y += line.height
            block.lines.append(line)
            last = index
        }
        if block.isCut {
            let start = ranges[last].lowerBound
            // The end of the text goes into the last line, as much of it as there is room for.
            let rest = truncation == .tail ? glyphs[start..<glyphs[start...].prefix { !$0.character.isNewline }.endIndex] : glyphs[start...]
            var line = place(cut(rest, limit ?? .infinity)[...], metrics(rest.map(\.piece)))
            line.top = block.lines[last].top
            block.lines[last] = line
        }
        block.size = CGSize(width: block.lines.map(\.width).max() ?? 0, height: y)
        for index in block.lines.indices {
            let free = block.size.width - block.lines[index].width, shift = switch alignment { case .leading: CGFloat(0); case .center: free / 2; case .trailing: free }
            for fragment in block.lines[index].fragments.indices { block.lines[index].fragments[fragment].frame.origin.x += shift }
        }
        return block
    }

    /// Where the letters of a line stand.
    private func place(_ glyphs: ArraySlice<Glyph>, _ metrics: Metrics) -> Line {
        var line = Line(), x: CGFloat = 0
        let natural = metrics.above + metrics.below
        line.height = switch lineHeight?.rule {
        case .exact(let points): points * scale
        case .multiple(let factor): metrics.pointSize * factor
        case .leading(let increase): metrics.pointSize + increase * scale
        case .variable, nil: max(natural + metrics.leading, 0)
        }
        // What a line has more than its letters lies half above and half below them.
        line.baseline = metrics.above + (line.height - natural) / 2
        for stretch in stretches(glyphs) {
            let advance = width(stretch.text, stretch.piece), offset = pieces[stretch.piece].baselineOffset * scale
            if case .image(let index) = pieces[stretch.piece].content {
                let picture = pictures[index]
                line.fragments.append(Fragment(piece: stretch.piece, text: "", frame: CGRect(x: x, y: line.baseline - offset - picture.baseline * scale, width: advance, height: picture.size.height * scale), baseline: line.baseline - offset))
            } else {
                let measure = measure(stretch.text, stretch.piece)
                line.fragments.append(Fragment(piece: stretch.piece, text: stretch.text, frame: CGRect(x: x, y: line.baseline - offset - measure.baseline, width: advance, height: measure.size.height), baseline: line.baseline - offset))
            }
            x += advance
        }
        // Spaces at the end of a line hang over.
        let hanging = glyphs.reversed().prefix { $0.character == " " }.count
        line.width = hanging == 0 ? x : width(glyphs.dropLast(hanging))
        // The last stretch has room for what the engine adds, as a text of its own has.
        if let last = glyphs.last, hanging == 0, line.fragments.last?.text.isEmpty == false { line.width += slack(last.piece) }
        return line
    }

    private func metrics(_ pieces: [Int]) -> Metrics {
        var metrics = Metrics(), isFirst = true
        for index in Set(pieces.isEmpty ? [0] : pieces).sorted() where self.pieces.indices.contains(index) {
            let piece = self.pieces[index], offset = piece.baselineOffset * scale
            var above: CGFloat, below: CGFloat, leading: CGFloat = 0
            if case .image(let picture) = piece.content {
                above = pictures[picture].baseline * scale
                below = pictures[picture].size.height * scale - above
            } else {
                let measure = measure("x", index)
                (above, below) = (measure.baseline, measure.size.height - measure.baseline)
                leading = switch piece.font.leading { case .standard: 0; case .tight: -2; case .loose: 2 }
            }
            (above, below) = (above + offset, below - offset)
            metrics.above = isFirst ? above : max(metrics.above, above)
            metrics.below = isFirst ? below : max(metrics.below, below)
            metrics.leading = isFirst ? leading : max(metrics.leading, leading)
            metrics.pointSize = max(metrics.pointSize, piece.font.size * scale)
            isFirst = false
        }
        return metrics
    }

    /// The glyphs of each line; a line that a newline ends has it at its end.
    private func breakLines(_ glyphs: [Glyph], _ limit: CGFloat) -> [Range<Int>] {
        var lines: [Range<Int>] = [], start = 0, at = 0
        while at < glyphs.count {
            var end = at
            var used: CGFloat = 0
            // A word at a time, as long as they fit.
            words: while end < glyphs.count {
                if glyphs[end].character.isNewline { end += 1; break words }
                let word = self.word(glyphs, from: end), trimmed = glyphs[word].reversed().drop { $0.character == " " }.count
                let next = width(glyphs[word.lowerBound..<word.lowerBound + trimmed])
                if used + next > limit + 0.01 {
                    if end == start { end = longWord(glyphs, word, limit) }
                    break words
                }
                used += trimmed == word.count ? next : width(glyphs[word])
                end = word.upperBound
            }
            lines.append(start..<end)
            (start, at) = (end, end)
        }
        // After a newline at the end there is a line with nothing in it.
        if glyphs.isEmpty || glyphs.last!.character.isNewline { lines.append(glyphs.count..<glyphs.count) }
        return lines
    }
    /// How much of a word fits that is longer than a line: one character at the least.
    private func longWord(_ glyphs: [Glyph], _ word: Range<Int>, _ limit: CGFloat) -> Int {
        var low = word.lowerBound + 1, high = word.upperBound
        while low < high {
            let middle = (low + high + 1) / 2
            if width(glyphs[word.lowerBound..<middle]) <= limit + 0.01 { low = middle } else { high = middle - 1 }
        }
        return low
    }
    private func word(_ glyphs: [Glyph], from start: Int) -> Range<Int> {
        var end = start + 1
        while end < glyphs.count, !glyphs[end].character.isNewline, !Self.mayBreak(glyphs[end - 1].character, glyphs[end].character) { end += 1 }
        return start..<end
    }

    /// Whether a line may end between two characters. Between those of Chinese and Japanese it may, but no line begins with
    /// what closes and none ends with what opens.
    static func mayBreak(_ before: Character, _ after: Character) -> Bool {
        if after == " " || before == "\u{A0}" || after == "\u{A0}" || before == "\u{2060}" { return false }
        if before == " " || before == "\t" || before == "\u{200B}" { return true }
        if "，。、；：？！）】》〉」』”’…—～·%.,;:?!)]}%".contains(after) || "（【《〈「『“‘([{".contains(before) { return false }
        if isIdeographic(before) || isIdeographic(after) { return true }
        if before == "\u{FFFC}" || after == "\u{FFFC}" { return true }
        return "-–—/".contains(before) && after.isLetter
    }
    private static func isIdeographic(_ character: Character) -> Bool {
        switch character.unicodeScalars.first!.value {
        case 0x2E80...0x303F, 0x3040...0x30FF, 0x3100...0x312F, 0x31F0...0x31FF, 0x3400...0x4DBF, 0x4E00...0x9FFF, 0xF900...0xFAFF, 0xFF00...0xFFEF, 0x20000...0x3FFFF: true
        case 0x2014, 0x2026, 0x201C, 0x201D, 0x2018, 0x2019: false
        default: false
        }
    }

    /// As much of the text as fits in a line, with an ellipsis for the rest.
    private func cut(_ glyphs: ArraySlice<Glyph>, _ limit: CGFloat) -> [Glyph] {
        let glyphs = Array(glyphs).filter { !$0.character.isNewline }
        guard !glyphs.isEmpty else { return [] }
        func with(_ count: Int) -> [Glyph] {
            let head = switch truncation { case .tail: count; case .head: 0; case .middle: (count + 1) / 2 }
            let start = glyphs.prefix(head).reversed().drop { $0.character == " " }.reversed()
            let owner = start.last ?? glyphs[min(head, glyphs.count - 1)]
            return start + [Glyph(character: "…", piece: textPiece(near: owner.piece))] + glyphs.suffix(count - head)
        }
        var low = 0, high = glyphs.count
        while low < high {
            let middle = (low + high + 1) / 2
            if width(with(middle)[...]) <= limit + 0.01 { low = middle } else { high = middle - 1 }
        }
        return with(low)
    }
    private func textPiece(near index: Int) -> Int {
        if case .text = pieces[index].content { return index }
        return pieces.indices.min { a, b in
            func distance(_ i: Int) -> Int { if case .text = pieces[i].content { abs(i - index) } else { .max } }
            return distance(a) < distance(b)
        } ?? index
    }
}
