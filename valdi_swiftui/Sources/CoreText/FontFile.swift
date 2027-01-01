import Foundation

/// A font file in the OpenType format with outlines of quadratic curves (`glyf`), and what a variable one says of its axes.
/// All numbers are in the font's units unless something else is said.
final class FontFile: @unchecked Sendable {
    let bytes: [UInt8]
    private let tables: [String: Int]
    let unitsPerEm: Int, glyphCount: Int, ascender: Int, descender: Int, lineGap: Int, box: (left: Int, bottom: Int, right: Int, top: Int)
    let underlinePosition: Int, underlineThickness: Int
    private let hasLongPlaces: Bool, metricCount: Int, map: Int, isWideMap: Bool

    /// Nil if it is no such file.
    init?(_ data: Data) {
        bytes = [UInt8](data)
        guard bytes.count > 12, bytes.starts(with: [0, 1, 0, 0]) else { return nil }
        var tables: [String: Int] = [:]
        let count = Int(bytes[4]) << 8 | Int(bytes[5])
        guard bytes.count >= 12 + 16 * count else { return nil }
        for entry in 0..<count {
            let at = 12 + 16 * entry
            let place = bytes[(at + 8)..<(at + 12)].reduce(0) { $0 << 8 | Int($1) }
            guard place < bytes.count else { return nil }
            tables[String(decoding: bytes[at..<(at + 4)], as: UTF8.self)] = place
        }
        self.tables = tables
        guard let head = tables["head"], let hhea = tables["hhea"], let maxp = tables["maxp"], let cmap = tables["cmap"], tables["glyf"] != nil, tables["loca"] != nil, tables["hmtx"] != nil else { return nil }
        let read = Bytes(bytes)
        unitsPerEm = read.u16(head + 18)
        box = (read.i16(head + 36), read.i16(head + 38), read.i16(head + 40), read.i16(head + 42))
        hasLongPlaces = read.i16(head + 50) != 0
        (ascender, descender, lineGap) = (read.i16(hhea + 4), read.i16(hhea + 6), read.i16(hhea + 8))
        metricCount = read.u16(hhea + 34)
        glyphCount = read.u16(maxp + 4)
        (underlinePosition, underlineThickness) = tables["post"].map { (read.i16($0 + 8), read.i16($0 + 10)) } ?? (0, 0)
        var narrow: Int?, wide: Int?
        for entry in 0..<read.u16(cmap + 2) {
            let at = cmap + read.u32(cmap + 8 + 8 * entry)
            switch read.u16(at) { case 4: narrow = at; case 12: wide = at; default: break }
        }
        guard let map = wide ?? narrow else { return nil }
        (self.map, isWideMap) = (map, wide != nil)
    }
    var read: Bytes { Bytes(bytes) }
    subscript(_ table: String) -> Int? { tables[table] }

    struct Bytes {
        let bytes: [UInt8]
        init(_ bytes: [UInt8]) { self.bytes = bytes }
        func u8(_ at: Int) -> Int { Int(bytes[at]) }
        func i8(_ at: Int) -> Int { Int(Int8(bitPattern: bytes[at])) }
        func u16(_ at: Int) -> Int { Int(bytes[at]) << 8 | Int(bytes[at + 1]) }
        func i16(_ at: Int) -> Int { Int(Int16(truncatingIfNeeded: u16(at))) }
        /// Places in the file and characters, which never are more than an `Int` of 32 bits holds.
        func u32(_ at: Int) -> Int { u16(at) << 16 | u16(at + 2) }
        func i32(_ at: Int) -> Int { Int(Int32(truncatingIfNeeded: u16(at) << 16 | u16(at + 2))) }
        /// A fraction with 14 bits behind the point.
        func part(_ at: Int) -> Double { Double(i16(at)) / 16384 }
        func fixed(_ at: Int) -> Double { Double(i32(at)) / 65536 }
    }

    // MARK: Characters

    /// 0 for one that the font has no glyph for.
    func glyph(_ character: Unicode.Scalar) -> Int {
        let read = read, code = Int(character.value)
        if isWideMap {
            var low = 0, high = read.u32(map + 12)
            while low < high {
                let middle = (low + high) / 2, at = map + 16 + 12 * middle
                if code < read.u32(at) { high = middle } else if code > read.u32(at + 4) { low = middle + 1 } else { return read.u32(at + 8) + code - read.u32(at) }
            }
            return 0
        }
        guard code <= 0xFFFF else { return 0 }
        let count = read.u16(map + 6) / 2, ends = map + 14, starts = ends + 2 * count + 2, deltas = starts + 2 * count, places = deltas + 2 * count
        guard let segment = (0..<count).first(where: { read.u16(ends + 2 * $0) >= code }), read.u16(starts + 2 * segment) <= code else { return 0 }
        let delta = read.u16(deltas + 2 * segment), place = read.u16(places + 2 * segment)
        if place == 0 { return (code + delta) & 0xFFFF }
        let glyph = read.u16(places + 2 * segment + place + 2 * (code - read.u16(starts + 2 * segment)))
        return glyph == 0 ? 0 : (glyph + delta) & 0xFFFF
    }
    private lazy var names: [String: Int] = {
        guard let post = self["post"], read.fixed(post) == 2 else { return [:] }
        let count = read.u16(post + 32)
        var texts: [String] = [], at = post + 34 + 2 * count, all: [String: Int] = [:]
        let own = (0..<count).map { read.u16(post + 34 + 2 * $0) }
        for _ in 0..<((own.max() ?? 0) - 257) {
            texts.append(String(decoding: bytes[(at + 1)..<(at + 1 + Int(bytes[at]))], as: UTF8.self))
            at += 1 + Int(bytes[at])
        }
        // The first 258 numbers are those of names that every such font may have.
        for (glyph, name) in own.enumerated() {
            let text = name < 258 ? Self.standardNames[name] : texts[name - 258]
            if all[text] == nil { all[text] = glyph }
        }
        return all
    }()
    func glyph(named name: String) -> Int { names[name] ?? 0 }
    private static let standardNames: [String] = """
        .notdef .null nonmarkingreturn space exclam quotedbl numbersign dollar percent ampersand quotesingle parenleft parenright asterisk plus comma hyphen period slash \
        zero one two three four five six seven eight nine colon semicolon less equal greater question at A B C D E F G H I J K L M N O P Q R S T U V W X Y Z bracketleft backslash bracketright \
        asciicircum underscore grave a b c d e f g h i j k l m n o p q r s t u v w x y z braceleft bar braceright asciitilde Adieresis Aring Ccedilla Eacute Ntilde Odieresis Udieresis aacute agrave \
        acircumflex adieresis atilde aring ccedilla eacute egrave ecircumflex edieresis iacute igrave icircumflex idieresis ntilde oacute ograve ocircumflex odieresis otilde uacute ugrave ucircumflex \
        udieresis dagger degree cent sterling section bullet paragraph germandbls registered copyright trademark acute dieresis notequal AE Oslash infinity plusminus lessequal greaterequal yen mu \
        partialdiff summation product pi integral ordfeminine ordmasculine Omega ae oslash questiondown exclamdown logicalnot radical florin approxequal Delta guillemotleft guillemotright ellipsis \
        nonbreakingspace Agrave Atilde Otilde OE oe endash emdash quotedblleft quotedblright quoteleft quoteright divide lozenge ydieresis Ydieresis fraction currency guilsinglleft guilsinglright fi fl \
        daggerdbl periodcentered quotesinglbase quotedblbase perthousand Acircumflex Ecircumflex Aacute Edieresis Egrave Iacute Icircumflex Idieresis Igrave Oacute Ocircumflex apple Ograve Uacute \
        Ucircumflex Ugrave dotlessi circumflex tilde macron breve dotaccent ring cedilla hungarumlaut ogonek caron Lslash lslash Scaron scaron Zcaron zcaron brokenbar Eth eth Yacute yacute Thorn thorn \
        minus multiply onesuperior twosuperior threesuperior onehalf onequarter threequarters franc Gbreve gbreve Idotaccent Scedilla scedilla Cacute cacute Ccaron ccaron dcroat
        """.split(separator: " ").map(String.init)

    // MARK: Glyphs, as they are without a variation

    func metrics(_ glyph: Int) -> (advance: Int, left: Int) {
        let at = self["hmtx"]!, read = read
        return glyph < metricCount ? (read.u16(at + 4 * glyph), read.i16(at + 4 * glyph + 2)) : (read.u16(at + 4 * (metricCount - 1)), read.i16(at + 4 * metricCount + 2 * (glyph - metricCount)))
    }
    /// Where its outline is in the file. Nil for one without.
    func outline(_ glyph: Int) -> Int? {
        guard glyph >= 0, glyph < glyphCount else { return nil }
        let loca = self["loca"]!, read = read
        let (from, to) = hasLongPlaces ? (read.u32(loca + 4 * glyph), read.u32(loca + 4 * glyph + 4)) : (2 * read.u16(loca + 2 * glyph), 2 * read.u16(loca + 2 * glyph + 2))
        return from < to ? self["glyf"]! + from : nil
    }

    // MARK: Axes

    struct Axis { let name: String, least: Double, usual: Double, most: Double }
    private(set) lazy var axes: [Axis] = {
        guard let fvar = self["fvar"] else { return [] }
        let read = read, first = fvar + read.u16(fvar + 4), size = read.u16(fvar + 10)
        return (0..<read.u16(fvar + 8)).map { index in
            let at = first + size * index
            return Axis(name: String(decoding: bytes[at..<(at + 4)], as: UTF8.self), least: read.fixed(at + 4), usual: read.fixed(at + 8), most: read.fixed(at + 12))
        }
    }()
    /// Where values of the axes lie between the least, the usual and the most, from -1 over 0 to 1, as `avar` bends it.
    func place(_ values: [String: Double]) -> [Double] {
        var at = self["avar"].map { $0 + 8 }
        let read = read
        /// As the file has such numbers.
        func rounded(_ part: Double) -> Double { (part * 16384).rounded(.toNearestOrAwayFromZero) / 16384 }
        return axes.map { axis in
            let value = min(max(values[axis.name] ?? axis.usual, axis.least), axis.most)
            var part = value < axis.usual ? -(axis.usual - value) / (axis.usual - axis.least) : value > axis.usual ? (value - axis.usual) / (axis.most - axis.usual) : 0
            part = rounded(part)
            guard let start = at else { return part }
            let count = read.u16(start), pairs = (0..<count).map { (read.part(start + 2 + 4 * $0), read.part(start + 4 + 4 * $0)) }
            at = start + 2 + 4 * count
            guard let next = pairs.firstIndex(where: { $0.0 >= part }) else { return part }
            if next == 0 || pairs[next].0 == part { return pairs[next].1 }
            let (from, to) = (pairs[next - 1], pairs[next])
            return rounded(from.1 + (to.1 - from.1) * (part - from.0) / (to.0 - from.0))
        }
    }
}

/// How numbers of a font change with the place on its axes (`ItemVariationStore`).
struct VariationStore {
    private let read: FontFile.Bytes, at: Int
    /// For each region of the store, how much of its changes counts.
    private let parts: [Double]
    init(_ file: FontFile, _ at: Int, _ place: [Double]) {
        (read, self.at) = (file.read, at)
        let read = read, regions = at + read.u32(at + 2), axes = read.u16(regions)
        parts = (0..<read.u16(regions + 2)).map { region in
            (0..<axes).reduce(1) { part, axis in
                let from = regions + 4 + 6 * (region * axes + axis)
                return part * VariationStore.part(place[axis], read.part(from), read.part(from + 2), read.part(from + 4))
            }
        }
    }
    /// How much of a change counts on one axis, that is whole at `peak` and nothing beyond its ends.
    static func part(_ place: Double, _ start: Double, _ peak: Double, _ end: Double) -> Double {
        if peak == 0 || place == peak || start > peak || peak > end || start < 0 && end > 0 { return 1 }
        if place <= start || place >= end { return 0 }
        return place < peak ? (place - start) / (peak - start) : (end - place) / (end - peak)
    }
    func change(_ outer: Int, _ inner: Int) -> Double {
        guard outer < read.u16(at + 6) else { return 0 }
        let data = at + read.u32(at + 8 + 4 * outer), count = read.u16(data + 4), wide = read.u16(data + 2)
        guard inner < read.u16(data) else { return 0 }
        // The first of them take more bytes than the rest.
        let isLong = wide & 0x8000 != 0, words = wide & 0x7FFF, (large, small) = isLong ? (4, 2) : (2, 1)
        let row = data + 6 + 2 * count + inner * (words * large + (count - words) * small)
        return (0..<count).reduce(0) { sum, index in
            let part = parts[read.u16(data + 6 + 2 * index)]
            guard part != 0 else { return sum }
            let from = row + min(index, words) * large + max(index - words, 0) * small
            let change = index < words ? (isLong ? read.i32(from) : read.i16(from)) : isLong ? read.i16(from) : read.i8(from)
            return sum + part * Double(change)
        }
    }
}
