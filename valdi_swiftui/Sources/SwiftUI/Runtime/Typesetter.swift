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
    /// Whether what there is no room for is just left out, without a mark in its place.
    var leavesNoMark = false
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
        /// What a paragraph says of a line in it, and whether it is its first and its last.
        func paragraph(of range: Range<Int>) -> (says: TextParagraph, isFirst: Bool, isLast: Bool)? {
            guard isInParagraphs, let says = self.paragraph(glyphs, at: range.lowerBound) else { return nil }
            return (says, range.lowerBound == 0 || glyphs[range.lowerBound - 1].character.isNewline, range.isEmpty || range.upperBound == glyphs.count || glyphs[range.upperBound - 1].character.isNewline)
        }
        var lines: [(says: TextParagraph, isFirst: Bool, isLast: Bool)?] = []
        var block = Block(), y: CGFloat = 0, last = 0
        for (index, range) in ranges.enumerated() {
            // An empty line is as high as the font that it is written in.
            let content = glyphs[range].last?.character.isNewline == true ? glyphs[range].dropLast() : glyphs[range]
            let metrics = metrics(content.isEmpty ? glyphs[range].map(\.piece) + (range.isEmpty ? [max(range.lowerBound - 1, 0)].compactMap { glyphs.indices.contains($0) ? glyphs[$0].piece : 0 } : []) : content.map(\.piece))
            let paragraph = paragraph(of: range)
            var line = place(content, metrics, paragraph?.says)
            var gap = index == 0 ? 0 : lineSpacing * scale
            if index > 0, let paragraph, let before = lines[index - 1] {
                gap = (before.says.lineSpacing + (paragraph.isFirst ? before.says.spacingAfter + paragraph.says.spacingBefore : 0)) * scale
            }
            lines.append(paragraph)
            // The first line is there whatever room there is.
            if index > 0, maxLines > 0 && index >= maxLines || height.map({ y + gap + line.height > $0 + 0.5 }) == true { block.isCut = true; break }
            y += gap
            line.top = y
            y += line.height
            block.lines.append(line)
            last = index
        }
        if block.isCut, !leavesNoMark {
            let start = ranges[last].lowerBound
            // The end of the text goes into the last line, as much of it as there is room for.
            let rest = truncation == .tail ? glyphs[start..<glyphs[start...].prefix { !$0.character.isNewline }.endIndex] : glyphs[start...]
            let insets = lines[last]?.says.insets(isFirst: lines[last]!.isFirst, limit ?? .infinity) ?? (left: 0, right: 0)
            var line = place(cut(rest, (limit ?? .infinity) - insets.left - insets.right)[...], metrics(rest.map(\.piece)), lines[last]?.says)
            line.top = block.lines[last].top
            block.lines[last] = line
        }
        if isInParagraphs {
            var width: CGFloat = 0
            for (index, line) in block.lines.enumerated() {
                let insets = lines[index]?.says.insets(isFirst: lines[index]!.isFirst, .infinity) ?? (left: 0, right: 0)
                width = max(width, insets.left + line.width + insets.right)
            }
            // They stand between the edges of the room, however short they are.
            block.size = CGSize(width: width, height: y)
            stand(&block, lines, in: fills ?? width, glyphs, ranges, isCut: block.isCut && !leavesNoMark)
            return block
        }
        block.size = CGSize(width: block.lines.map(\.width).max() ?? 0, height: y)
        for index in block.lines.indices {
            let free = block.size.width - block.lines[index].width, shift = switch alignment { case .leading: CGFloat(0); case .center: free / 2; case .trailing: free }
            for fragment in block.lines[index].fragments.indices { block.lines[index].fragments[fragment].frame.origin.x += shift }
        }
        return block
    }

    /// The width that lines of paragraphs stand in, where that is more than the widest of them takes.
    var fills: CGFloat?
    private var isInParagraphs: Bool { pieces.contains { $0.paragraph != nil } }
    /// That of the piece that the paragraph begins with.
    private func paragraph(_ glyphs: [Glyph], at index: Int) -> TextParagraph? {
        guard !glyphs.isEmpty else { return pieces.first?.paragraph }
        var start = min(index, glyphs.count - 1)
        while start > 0, !glyphs[start - 1].character.isNewline { start -= 1 }
        return pieces[glyphs[start].piece].paragraph
    }
    private func stand(_ block: inout Block, _ lines: [(says: TextParagraph, isFirst: Bool, isLast: Bool)?], in width: CGFloat, _ glyphs: [Glyph], _ ranges: [Range<Int>], isCut: Bool) {
        for index in block.lines.indices {
            guard let (says, isFirst, isLast) = lines[index] else { continue }
            let insets = says.insets(isFirst: isFirst, width), line = block.lines[index], free = width - insets.left - insets.right - line.width
            if says.alignment == .justified, !isLast, free > 0, !(isCut && index == block.lines.count - 1) {
                var words: [Range<Int>] = [], at = ranges[index].lowerBound
                while at < ranges[index].upperBound {
                    let word = word(glyphs, from: at)
                    words.append(word.clamped(to: ranges[index]))
                    at = word.upperBound
                }
                guard words.count > 1 else { continue }
                // What is free is shared by the places where the line could have ended. Each word is measured for itself, as it is written.
                let last = glyphs[words[words.count - 1]]
                let widths = words.dropLast().map { self.width(glyphs[$0]) } + [self.width(last[..<((last.lastIndex { $0.character != " " } ?? last.startIndex - 1) + 1)])]
                let share = max(width - insets.left - insets.right - widths.reduce(0, +), 0) / CGFloat(words.count - 1), baseline = line.fragments.first?.baseline ?? 0
                block.lines[index].fragments = []
                var x = insets.left
                for (word, width) in zip(words, widths) {
                    let stretch = glyphs[word], placed = place(stretch, metrics(stretch.map(\.piece)), nil)
                    for var fragment in placed.fragments {
                        fragment.frame = fragment.frame.offsetBy(dx: x, dy: baseline - placed.baseline)
                        fragment.baseline += baseline - placed.baseline
                        block.lines[index].fragments.append(fragment)
                    }
                    x += width + share
                }
                continue
            }
            let shift: CGFloat = switch says.alignment { case .left: insets.left; case .center: insets.left + free / 2; case .right: insets.left + free; case .justified: insets.left + (says.isRightToLeft ? free : 0) }
            for fragment in line.fragments.indices { block.lines[index].fragments[fragment].frame.origin.x += shift }
        }
    }

    /// Where the letters of a line stand.
    private func place(_ glyphs: ArraySlice<Glyph>, _ metrics: Metrics, _ paragraph: TextParagraph?) -> Line {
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
        if let paragraph {
            if paragraph.heightFactor > 0 { line.height *= paragraph.heightFactor }
            line.height = max(line.height, paragraph.leastHeight * scale)
            if paragraph.mostHeight > 0 { line.height = min(line.height, paragraph.mostHeight * scale) }
            // What a line has more, it has above.
            line.baseline = line.height - metrics.below
        }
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
        let isInParagraphs = isInParagraphs, whole = limit
        while at < glyphs.count {
            var limit = whole
            if isInParagraphs, let says = paragraph(glyphs, at: at) {
                let insets = says.insets(isFirst: at == 0 || glyphs[at - 1].character.isNewline, whole)
                limit = max(whole - insets.left - insets.right, 1)
            }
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
        // The spaces after a letter go with it.
        if pieces[glyphs[start].piece].paragraph?.breaksWords == true {
            while end < glyphs.count, glyphs[end].character == " " { end += 1 }
            return start..<end
        }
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
