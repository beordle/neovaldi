import Foundation

/// A glyph of a line, as it is worked out which it is and where.
struct ShapedGlyph {
    var glyph: Int
    /// The first character that it stands for, of those that the shaper was given.
    var cluster: Int
    var advance = 0.0, x = 0.0, y = 0.0
    /// What it is a mark on, counted from here back; 0 for none.
    var base = 0
    /// The features that are asked for here and not everywhere.
    var features: Set<String> = []
    /// For one that several became: a number of its own, and which of the parts a mark behind it belongs to.
    var ligature = 0, part = 0
}

/// Which glyphs a font puts in the place of others (`GSUB`), and how it moves them (`GPOS`): the kinds of rules that the fonts here have.
final class LayoutTables {
    private let file: FontFile
    private let read: FontFile.Bytes
    private let changes: VariationStore?
    private let classes: Int?, markSets: Int?
    init(_ file: FontFile, _ place: [Double]) {
        (self.file, read) = (file, file.read)
        let gdef = file["GDEF"], read = read
        func table(_ offset: Int) -> Int? { gdef.flatMap { at in read.u16(at + offset) == 0 ? nil : at + read.u16(at + offset) } }
        classes = table(4)
        markSets = gdef.flatMap { read.u16($0 + 2) >= 2 ? table(12) : nil }
        changes = gdef.flatMap { at in read.u16(at + 2) >= 3 && read.u32(at + 14) != 0 && !place.isEmpty ? VariationStore(file, at + read.u32(at + 14), place) : nil }
    }

    // MARK: What the tables share

    /// The rules of these features, in the order that they are followed, each with the features that ask for it.
    private func lookups(_ table: Int, _ script: String, _ features: Set<String>) -> [(number: Int, features: Set<String>)] {
        let scripts = table + read.u16(table + 4), list = table + read.u16(table + 6)
        func tag(_ at: Int) -> String { String(decoding: read.bytes[at..<(at + 4)], as: UTF8.self) }
        let all = (0..<read.u16(scripts)).map { scripts + 2 + 6 * $0 }
        guard let own = all.first(where: { tag($0) == script }) ?? all.first(where: { tag($0) == "DFLT" }) else { return [] }
        let at = scripts + read.u16(own + 4), usual = read.u16(at)
        guard usual != 0 else { return [] }
        var found: [Int: Set<String>] = [:]
        for index in 0..<read.u16(at + usual + 4) {
            let record = list + 2 + 6 * read.u16(at + usual + 6 + 2 * index), name = tag(record)
            guard features.contains(name) else { continue }
            let feature = list + read.u16(record + 4)
            for lookup in 0..<read.u16(feature + 2) { found[read.u16(feature + 4 + 2 * lookup), default: []].insert(name) }
        }
        return found.sorted { $0.key < $1.key }.map { ($0.key, $0.value) }
    }
    private struct Lookup { let kind: Int, flags: Int, marks: Int?, tables: [Int] }
    private var known: [Int: Lookup] = [:]
    private func lookup(_ table: Int, _ number: Int) -> Lookup {
        if let found = known[table + number] { return found }
        let list = table + read.u16(table + 8), at = list + read.u16(list + 2 + 2 * number), count = read.u16(at + 4), flags = read.u16(at + 2)
        var kind = read.u16(at), tables = (0..<count).map { at + read.u16(at + 6 + 2 * $0) }
        // Some are farther away than two bytes reach.
        if kind == (table == file["GSUB"] ? 7 : 9), let first = tables.first {
            kind = read.u16(first + 2)
            tables = tables.map { $0 + read.u32($0 + 4) }
        }
        let found = Lookup(kind: kind, flags: flags, marks: flags & 0x10 != 0 ? read.u16(at + 6 + 2 * count) : nil, tables: tables)
        known[table + number] = found
        return found
    }
    /// Which of the glyphs that a rule is for it is.
    private func coverage(_ at: Int, _ glyph: Int) -> Int? {
        var low = 0, high = read.u16(at + 2)
        let isList = read.u16(at) == 1
        while low < high {
            let middle = (low + high) / 2, from = at + 4 + (isList ? 2 : 6) * middle, start = read.u16(from), end = isList ? start : read.u16(from + 2)
            if glyph < start { high = middle } else if glyph > end { low = middle + 1 } else { return isList ? middle : read.u16(from + 4) + glyph - start }
        }
        return nil
    }
    private func kind(_ at: Int, _ glyph: Int) -> Int {
        if read.u16(at) == 1 {
            let index = glyph - read.u16(at + 2)
            return index >= 0 && index < read.u16(at + 4) ? read.u16(at + 6 + 2 * index) : 0
        }
        var low = 0, high = read.u16(at + 2)
        while low < high {
            let middle = (low + high) / 2, from = at + 4 + 6 * middle
            if glyph < read.u16(from) { high = middle } else if glyph > read.u16(from + 2) { low = middle + 1 } else { return read.u16(from + 4) }
        }
        return 0
    }
    func isMark(_ glyph: Int) -> Bool { classes.map { kind($0, glyph) == 3 } ?? false }
    private func skips(_ lookup: Lookup, _ glyph: Int) -> Bool {
        guard lookup.flags != 0, let classes else { return false }
        let own = kind(classes, glyph)
        if own == 1 && lookup.flags & 2 != 0 || own == 2 && lookup.flags & 4 != 0 || own == 3 && lookup.flags & 8 != 0 { return true }
        if own == 3, let set = lookup.marks, let markSets { return coverage(markSets + read.u32(markSets + 4 + 4 * set), glyph) == nil }
        return false
    }
    private func next(_ glyphs: [ShapedGlyph], _ index: Int, _ step: Int, _ lookup: Lookup) -> Int? {
        var index = index + step
        while glyphs.indices.contains(index) {
            if !skips(lookup, glyphs[index].glyph) { return index }
            index += step
        }
        return nil
    }

    // MARK: Other glyphs

    func substitute(_ glyphs: inout [ShapedGlyph], _ script: String, _ features: Set<String>, only some: Set<String>) {
        guard let table = file["GSUB"] else { return }
        var ligatures = 0
        for (number, asked) in lookups(table, script, features) {
            let lookup = lookup(table, number)
            var index = 0
            while index < glyphs.count {
                let isAsked = asked.contains { !some.contains($0) || glyphs[index].features.contains($0) }
                if isAsked, !skips(lookup, glyphs[index].glyph), let after = substitute(table, lookup, &glyphs, index, &ligatures, 0) { index = after } else { index += 1 }
            }
        }
    }
    /// Where to go on, if the rule changed something.
    private func substitute(_ table: Int, _ lookup: Lookup, _ glyphs: inout [ShapedGlyph], _ index: Int, _ ligatures: inout Int, _ depth: Int) -> Int? {
        for at in lookup.tables {
            switch lookup.kind {
            case 1:
                guard let place = coverage(at + read.u16(at + 2), glyphs[index].glyph) else { continue }
                glyphs[index].glyph = read.u16(at) == 1 ? (glyphs[index].glyph + read.u16(at + 4)) & 0xFFFF : read.u16(at + 6 + 2 * place)
                return index + 1
            case 4:
                guard let place = coverage(at + read.u16(at + 2), glyphs[index].glyph) else { continue }
                let set = at + read.u16(at + 6 + 2 * place)
                for choice in 0..<read.u16(set) {
                    let ligature = set + read.u16(set + 2 + 2 * choice), count = read.u16(ligature + 2)
                    var taken = [index]
                    while taken.count < count, let next = next(glyphs, taken.last!, 1, lookup), glyphs[next].glyph == read.u16(ligature + 4 + 2 * (taken.count - 1)) { taken.append(next) }
                    if taken.count == count { return join(&glyphs, taken, read.u16(ligature), &ligatures) }
                }
            case 5, 6:
                guard depth < 8, let (found, records, count) = context(lookup, at, glyphs, index) else { continue }
                var places = found, end = found.last! + 1
                for record in 0..<count {
                    let which = read.u16(records + 4 * record)
                    guard which < places.count else { continue }
                    let before = glyphs.count
                    _ = substitute(table, self.lookup(table, read.u16(records + 4 * record + 2)), &glyphs, places[which], &ligatures, depth + 1)
                    let gone = before - glyphs.count
                    if gone > 0 {
                        // Those that became one with it are not there any more.
                        end -= gone
                        places.removeSubrange((which + 1)..<min(which + 1 + gone, places.count))
                        for later in places.indices where later > which { places[later] -= gone }
                    }
                }
                return max(end, index + 1)
            default: continue
            }
        }
        return nil
    }
    private func join(_ glyphs: inout [ShapedGlyph], _ taken: [Int], _ ligature: Int, _ ligatures: inout Int) -> Int {
        guard taken.count > 1 else { glyphs[taken[0]].glyph = ligature; return taken[0] + 1 }
        // A base with its own marks is still that one base; others have a part for each.
        let isOneBase = taken.dropFirst().allSatisfy { isMark(glyphs[$0].glyph) }
        if !isOneBase || isMark(glyphs[taken[0]].glyph) { ligatures += 1 }
        let number = isOneBase ? glyphs[taken[0]].ligature : ligatures
        for (part, index) in taken.enumerated() where !isOneBase {
            let end = part + 1 < taken.count ? taken[part + 1] : glyphs.endIndex
            for mark in (index + 1)..<max(end, index + 1) {
                guard isMark(glyphs[mark].glyph) else { break }
                (glyphs[mark].ligature, glyphs[mark].part) = (number, part + 1)
            }
        }
        let cluster = taken.map { glyphs[$0].cluster }.min()!
        for index in taken[0]...taken.last! { glyphs[index].cluster = cluster }
        glyphs[taken[0]].glyph = ligature
        (glyphs[taken[0]].ligature, glyphs[taken[0]].part) = (number, 0)
        for index in taken.dropFirst().reversed() { glyphs.remove(at: index) }
        return taken[0] + 1
    }
    /// Whether what a rule asks for stands here, before it and after it: where the glyphs of the rule are, and what is to be done to which of them.
    private func context(_ lookup: Lookup, _ at: Int, _ glyphs: [ShapedGlyph], _ index: Int) -> (places: [Int], records: Int, count: Int)? {
        let isChained = lookup.kind == 6, format = read.u16(at)
        func matches(_ from: Int, _ step: Int, _ count: Int, _ fits: (Int, Int) -> Bool) -> [Int]? {
            var places: [Int] = [], last = from
            while places.count < count {
                guard let next = next(glyphs, last, step, lookup), fits(places.count, glyphs[next].glyph) else { return nil }
                places.append(next)
                last = next
            }
            return places
        }
        /// Reads one rule, whose numbers stand for glyphs in one of three ways: before, in it, and after.
        func rule(_ at: Int, _ fits: @escaping (_ part: Int, _ value: Int, _ glyph: Int) -> Bool, hasFirst: Bool) -> (places: [Int], records: Int, count: Int)? {
            var from = at
            func list(_ part: Int, _ shortBy: Int = 0) -> (count: Int, fits: (Int, Int) -> Bool) {
                let count = read.u16(from) - shortBy, values = from + 2
                from = values + 2 * count
                return (count, { [read] in fits(part, read.u16(values + 2 * $0), $1) })
            }
            if isChained {
                let before = list(0), own = list(1, hasFirst ? 0 : 1), after = list(2)
                guard let places = hasFirst ? matches(index - 1, 1, own.count, own.fits) : matches(index, 1, own.count, own.fits).map({ [index] + $0 }), places.first == index,
                      matches(index, -1, before.count, before.fits) != nil, matches(places.last!, 1, after.count, after.fits) != nil else { return nil }
                return (places, from + 2, read.u16(from))
            }
            let own = read.u16(from) - (hasFirst ? 0 : 1), count = read.u16(from + 2), values = from + 4
            let fit: (Int, Int) -> Bool = { [read] in fits(1, read.u16(values + 2 * $0), $1) }
            guard let places = hasFirst ? matches(index - 1, 1, own, fit) : matches(index, 1, own, fit).map({ [index] + $0 }), places.first == index else { return nil }
            return (places, values + 2 * own, count)
        }
        if format == 3 { return rule(at + 2, { [unowned self] _, value, glyph in coverage(at + value, glyph) != nil }, hasFirst: true) }
        guard let place = coverage(at + read.u16(at + 2), glyphs[index].glyph) else { return nil }
        var set = place
        var fits: (Int, Int, Int) -> Bool = { $1 == $2 }
        var sets = at + 4
        if format == 2 {
            let kinds = isChained ? (0..<3).map { read.u16(at + 4 + 2 * $0) } : Array(repeating: read.u16(at + 4), count: 3)
            set = kind(at + kinds[1], glyphs[index].glyph)
            fits = { [unowned self] part, value, glyph in value == (kinds[part] == 0 ? 0 : kind(at + kinds[part], glyph)) }
            sets = at + (isChained ? 10 : 6)
        }
        guard set < read.u16(sets), read.u16(sets + 2 + 2 * set) != 0 else { return nil }
        let rules = at + read.u16(sets + 2 + 2 * set)
        return (0..<read.u16(rules)).lazy.compactMap { [read] in rule(rules + read.u16(rules + 2 + 2 * $0), fits, hasFirst: false) }.first
    }

    // MARK: Other places

    func position(_ glyphs: inout [ShapedGlyph], _ script: String, _ features: Set<String>) {
        guard let table = file["GPOS"] else { return }
        for (number, _) in lookups(table, script, features) {
            let lookup = lookup(table, number)
            var index = 0
            while index < glyphs.count {
                if !skips(lookup, glyphs[index].glyph), let after = position(lookup, &glyphs, index) { index = max(after, index + 1) } else { index += 1 }
            }
        }
    }
    /// The numbers of a rule: how far to move a glyph, and how much farther the next one is.
    private func move(_ glyph: inout ShapedGlyph, _ at: Int, _ format: Int, _ parent: Int) {
        var from = at
        func number(_ bit: Int) -> Double {
            guard format & bit != 0 else { return 0 }
            defer { from += 2 }
            return Double(read.i16(from))
        }
        let (x, y, advance, _) = (number(1), number(2), number(4), number(8))
        func change(_ bit: Int) -> Double {
            guard format & bit != 0 else { return 0 }
            defer { from += 2 }
            return read.u16(from) == 0 ? 0 : self.change(parent + read.u16(from))
        }
        glyph.x += x + change(0x10)
        glyph.y += y + change(0x20)
        glyph.advance += advance + change(0x40)
    }
    private func change(_ device: Int) -> Double { read.u16(device + 4) == 0x8000 ? changes?.change(read.u16(device), read.u16(device + 2)).rounded() ?? 0 : 0 }
    private func anchor(_ at: Int) -> (x: Double, y: Double) {
        var (x, y) = (Double(read.i16(at + 2)), Double(read.i16(at + 4)))
        if read.u16(at) == 3 {
            if read.u16(at + 6) != 0 { x += change(at + read.u16(at + 6)) }
            if read.u16(at + 8) != 0 { y += change(at + read.u16(at + 8)) }
        }
        return (x, y)
    }
    private func position(_ lookup: Lookup, _ glyphs: inout [ShapedGlyph], _ index: Int) -> Int? {
        for at in lookup.tables {
            guard let place = coverage(at + read.u16(at + 2), glyphs[index].glyph) else { continue }
            switch lookup.kind {
            case 1:
                let format = read.u16(at + 4)
                move(&glyphs[index], read.u16(at) == 1 ? at + 6 : at + 8 + 2 * format.nonzeroBitCount * place, format, at)
                return index + 1
            case 2:
                guard let second = next(glyphs, index, 1, lookup) else { continue }
                let one = read.u16(at + 4), two = read.u16(at + 6), size = 2 * (one.nonzeroBitCount + two.nonzeroBitCount)
                var values: Int?, parent = at
                if read.u16(at) == 1 {
                    let set = at + read.u16(at + 10 + 2 * place)
                    var low = 0, high = read.u16(set)
                    while low < high {
                        let middle = (low + high) / 2, from = set + 2 + (2 + size) * middle, glyph = read.u16(from)
                        if glyph == glyphs[second].glyph { values = from + 2; break }
                        if glyph < glyphs[second].glyph { low = middle + 1 } else { high = middle }
                    }
                    parent = set
                } else {
                    let first = kind(at + read.u16(at + 8), glyphs[index].glyph), next = kind(at + read.u16(at + 10), glyphs[second].glyph)
                    values = at + 16 + size * (first * read.u16(at + 14) + next)
                }
                guard let values else { continue }
                move(&glyphs[index], values, one, parent)
                move(&glyphs[second], values + 2 * one.nonzeroBitCount, two, parent)
                return two == 0 ? second : second + 1
            case 4, 6:
                // The nearest before it that is no mark, or the mark before it on the same one.
                var base = index - 1
                if lookup.kind == 4 { while base >= 0, isMark(glyphs[base].glyph) { base -= 1 } } else { base = next(glyphs, index, -1, lookup) ?? -1 }
                guard base >= 0, lookup.kind == 4 || isMark(glyphs[base].glyph) && (glyphs[base].ligature, glyphs[base].part) == (glyphs[index].ligature, glyphs[index].part),
                      let row = coverage(at + read.u16(at + 4), glyphs[base].glyph) else { continue }
                let count = read.u16(at + 6), marks = at + read.u16(at + 8), bases = at + read.u16(at + 10)
                let own = read.u16(marks + 2 + 4 * place), there = read.u16(bases + 2 + 2 * (row * count + own))
                guard there != 0 else { continue }
                let mark = anchor(marks + read.u16(marks + 4 + 4 * place)), hold = anchor(bases + there)
                (glyphs[index].x, glyphs[index].y, glyphs[index].base) = (hold.x - mark.x, hold.y - mark.y, index - base)
                return index + 1
            default: continue
            }
        }
        return nil
    }
}

extension FontFace {
    /// What the font writes text with. `isLoose` where there is room between the letters: none of them become one then, unless they have to.
    func shape(_ text: [(scalar: Unicode.Scalar, cluster: Int)], size: Double, isLoose: Bool = false, isKerned: Bool = true, hasTabularDigits: Bool = false) -> [ShapedGlyph] {
        var glyphs = text.map { ShapedGlyph(glyph: file.glyph($0.scalar), cluster: $0.cluster) }
        // The digits around a fraction slash become one fraction.
        var features: Set<String> = ["ccmp", "rlig", "calt", "rclt"]
        for slash in text.indices where text[slash].scalar.value == 0x2044 {
            func isDigit(_ index: Int) -> Bool { text.indices.contains(index) && text[index].scalar.properties.generalCategory == .decimalNumber }
            var (first, last) = (slash, slash)
            while isDigit(first - 1) { first -= 1 }
            while isDigit(last + 1) { last += 1 }
            guard first < slash, last > slash else { continue }
            for index in first...last { glyphs[index].features.insert("frac") }
            for index in first..<slash { glyphs[index].features.insert("numr") }
            for index in (slash + 1)...last { glyphs[index].features.insert("dnom") }
            features.formUnion(["frac", "numr", "dnom"])
        }
        if !isLoose { features.formUnion(["liga", "clig"]) }
        if hasTabularDigits { features.insert("tnum") }
        let script = text.lazy.compactMap { Self.script($0.scalar) }.first ?? "DFLT"
        layout.substitute(&glyphs, script, features, only: ["frac", "numr", "dnom"])
        for index in glyphs.indices { glyphs[index].advance = advance(glyphs[index].glyph) }
        layout.position(&glyphs, script, isKerned ? ["kern", "mark", "mkmk"] : ["mark", "mkmk"])
        for index in glyphs.indices where layout.isMark(glyphs[index].glyph) { glyphs[index].advance = 0 }
        let room = tracking(size)
        for index in glyphs.indices where !layout.isMark(glyphs[index].glyph) { glyphs[index].advance += room }
        // A mark stands on its base, wherever that is by now.
        for index in glyphs.indices where glyphs[index].base > 0 {
            let base = index - glyphs[index].base
            glyphs[index].x += glyphs[base].x - glyphs[base..<index].reduce(0) { $0 + $1.advance }
            glyphs[index].y += glyphs[base].y
        }
        return glyphs
    }
    private static func script(_ scalar: Unicode.Scalar) -> String? {
        switch scalar.value {
        case 0x41...0x5A, 0x61...0x7A, 0xAA, 0xBA, 0xC0...0x24F where scalar.properties.isAlphabetic, 0x1E00...0x1EFF: "latn"
        case 0x370...0x3FF, 0x1F00...0x1FFF: "grek"
        case 0x400...0x52F, 0x1C80...0x1C8F: "cyrl"
        default: nil
        }
    }
    /// The room that the font has between its letters at a size in points (`trak`).
    func tracking(_ size: Double) -> Double {
        guard let trak = file["trak"] else { return 0 }
        let read = file.read, data = trak + read.u16(trak + 6), count = read.u16(data + 2), sizes = trak + read.u32(data + 4)
        let tracks = data + 8, usual = (0..<read.u16(data)).first { read.fixed(tracks + 8 * $0) == 0 }
        guard let usual, count > 0 else { return 0 }
        let values = trak + read.u16(tracks + 8 * usual + 6)
        func value(_ index: Int) -> Double { Double(read.i16(values + 2 * index)) }
        guard let next = (0..<count).first(where: { read.fixed(sizes + 4 * $0) >= size }) else { return value(count - 1) }
        if next == 0 { return value(0) }
        let (from, to) = (read.fixed(sizes + 4 * (next - 1)), read.fixed(sizes + 4 * next))
        return (value(next - 1) + (value(next) - value(next - 1)) * (size - from) / (to - from)).rounded()
    }
}
