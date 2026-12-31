import Foundation

/// What Markdown can say inside of a line: `*slanted*`, `**bold**`, `~~struck~~`, `` `code` ``, `[text](address)`, and an address by itself.
package struct InlineMarkdown {
    package struct Run: Equatable {
        package var text: String
        package var intent: InlinePresentationIntent
        package var link: String?
    }

    package static func runs(of text: String) -> [Run] {
        // Most texts have none of its signs.
        guard text.contains(where: { "*_`~[\\<".contains($0) }) || text.contains("://") else { return text.isEmpty ? [] : [Run(text: text, intent: [], link: nil)] }
        var parser = InlineMarkdown(characters: Array(text))
        return parser.parse(0..<parser.characters.count, [], nil)
    }

    private let characters: [Character]
    /// Where the bracket ends that begins at a place.
    private let brackets: [Int: Int]
    /// From where on no sign of a kind closes one that opened, up to an end: a text full of signs that close nothing is not searched for each of them.
    private var unclosed: [Search: Int] = [:]
    private struct Search: Hashable { let sign: Character; let width, end: Int }

    private init(characters: [Character]) {
        self.characters = characters
        var open: [Int] = [], pairs: [Int: Int] = [:], at = 0
        while at < characters.count {
            switch characters[at] {
            case "\\": at += 1
            case "[": open.append(at)
            case "]": if let start = open.popLast() { pairs[start] = at }
            default: break
            }
            at += 1
        }
        brackets = pairs
    }

    private mutating func parse(_ range: Range<Int>, _ intent: InlinePresentationIntent, _ link: String?) -> [Run] {
        var runs: [Run] = [], plain = "", at = range.lowerBound
        func flush() { if !plain.isEmpty { runs.append(Run(text: plain, intent: intent, link: link)); plain = "" } }
        while at < range.upperBound {
            let character = characters[at]
            if character == "\\", at + 1 < range.upperBound, characters[at + 1].isASCII, characters[at + 1].isPunctuation || characters[at + 1].isSymbol {
                plain.append(characters[at + 1])
                at += 2
            } else if character == "`", let code = code(at, range) {
                flush()
                runs.append(Run(text: code.text, intent: intent.union(.code), link: link))
                at = code.end
            } else if "*_~".contains(character), let span = emphasis(at, range) {
                flush()
                runs += parse(span.inside, intent.union(span.intent), link)
                at = span.end
            } else if character == "[", link == nil, let found = address(at, range) {
                flush()
                runs += parse(found.text, intent, found.target)
                at = found.end
            } else if link == nil, let found = bareAddress(at, range) {
                flush()
                runs.append(Run(text: found.text, intent: intent, link: found.text))
                at = found.end
            } else if "*_~".contains(character) {
                // Signs that begin nothing are read as one: a part of them would begin something else.
                let end = run(of: character, at, range)
                plain += String(characters[at..<end])
                at = end
            } else {
                plain.append(character)
                at += 1
            }
        }
        flush()
        return runs
    }

    private func run(of character: Character, _ start: Int, _ range: Range<Int>) -> Int {
        var end = start
        while end < range.upperBound, characters[end] == character { end += 1 }
        return end
    }

    private func code(_ start: Int, _ range: Range<Int>) -> (text: String, end: Int)? {
        let inside = run(of: "`", start, range)
        var at = inside
        while at < range.upperBound {
            guard characters[at] == "`" else { at += 1; continue }
            let end = run(of: "`", at, range)
            if end - at == inside - start {
                var text = String(characters[inside..<at])
                if text.count > 2, text.hasPrefix(" "), text.hasSuffix(" ") { text = String(text.dropFirst().dropLast()) }
                return (text, end)
            }
            at = end
        }
        return nil
    }

    private func isWord(_ index: Int, _ range: Range<Int>) -> Bool { range.contains(index) && (characters[index].isLetter || characters[index].isNumber) }
    private func isSpace(_ index: Int, _ range: Range<Int>) -> Bool { !range.contains(index) || characters[index].isWhitespace }
    private func isSign(_ index: Int, _ range: Range<Int>) -> Bool { range.contains(index) && (characters[index].isPunctuation || characters[index].isSymbol) }
    private func canOpen(_ start: Int, _ end: Int, _ range: Range<Int>) -> Bool {
        guard !isSpace(end, range), !isSign(end, range) || isSpace(start - 1, range) || isSign(start - 1, range) else { return false }
        return characters[start] != "_" || !isWord(start - 1, range)
    }
    private func canClose(_ start: Int, _ end: Int, _ range: Range<Int>) -> Bool {
        guard !isSpace(start - 1, range), !isSign(start - 1, range) || isSpace(end, range) || isSign(end, range) else { return false }
        return characters[start] != "_" || !isWord(end, range)
    }

    private mutating func emphasis(_ start: Int, _ range: Range<Int>) -> (inside: Range<Int>, intent: InlinePresentationIntent, end: Int)? {
        let sign = characters[start], opened = run(of: sign, start, range), count = opened - start
        guard canOpen(start, opened, range), sign != "~" || count <= 2 else { return nil }
        // Three signs are one and two: the outer ones close last.
        for width in (sign == "~" ? [count] : Array([3, 2, 1].drop { $0 > count })) {
            let search = Search(sign: sign, width: width, end: range.upperBound)
            if let from = unclosed[search], from <= start { continue }
            var at = start + width
            while at < range.upperBound {
                if characters[at] == "\\" { at += 2; continue }
                if characters[at] == "`", let code = code(at, range) { at = code.end; continue }
                guard characters[at] == sign else { at += 1; continue }
                let end = run(of: sign, at, range), length = end - at
                if length >= width, at > start + width, canClose(at, end, range), length == width || width == 3 || length == 3 || length % 2 == width % 2 {
                    let intent: InlinePresentationIntent = sign == "~" ? .strikethrough : width == 3 ? [.emphasized, .stronglyEmphasized] : width == 2 ? .stronglyEmphasized : .emphasized
                    return (start + width..<end - width, intent, end)
                }
                at = end
            }
            unclosed[search] = min(start, unclosed[search] ?? start)
        }
        return nil
    }

    private func address(_ start: Int, _ range: Range<Int>) -> (text: Range<Int>, target: String, end: Int)? {
        guard let close = brackets[start], close + 1 < range.upperBound, characters[close + 1] == "(" else { return nil }
        var at = close + 2
        var target = "", open = 0
        while at < range.upperBound, characters[at] != ")" || open > 0 {
            if characters[at] == "(" { open += 1 } else if characters[at] == ")" { open -= 1 }
            target.append(characters[at])
            at += 1
        }
        guard at < range.upperBound else { return nil }
        // What follows the address is a title, which nothing shows.
        let words = target.split(separator: " ", maxSplits: 1)
        return (start + 1..<close, words.first.map { String($0.trimmingPrefix("<")).replacing(">", with: "") } ?? "", at + 1)
    }

    /// `https://…` in the text, or in `<` and `>`.
    private func bareAddress(_ start: Int, _ range: Range<Int>) -> (text: String, end: Int)? {
        let isBracketed = characters[start] == "<", from = isBracketed ? start + 1 : start
        guard from < range.upperBound, characters[from] == "h" || characters[from] == "H", isBracketed || !isWord(from - 1, range) else { return nil }
        let head = String(characters[from..<min(from + 8, range.upperBound)]).lowercased()
        guard head.hasPrefix("http://") || head.hasPrefix("https://") else { return nil }
        var end = from
        while end < range.upperBound, !characters[end].isWhitespace, characters[end] != "<", characters[end] != ">", characters[end].isASCII { end += 1 }
        if isBracketed { return end < range.upperBound && characters[end] == ">" ? (String(characters[from..<end]), end + 1) : nil }
        while end > from, "?!.,:*_~'\"".contains(characters[end - 1]) || characters[end - 1] == ")" && !characters[from..<end].contains("(") { end -= 1 }
        return end - from > (head.hasPrefix("https") ? 8 : 7) ? (String(characters[from..<end]), end) : nil
    }
}
