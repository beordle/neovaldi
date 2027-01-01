/// A QR code after ISO/IEC 18004: bytes, or only digits or capitals where that is shorter.
struct QRCode {
    /// How much of a code may be missing.
    enum Correction: String {
        case low = "L", medium = "M", quartile = "Q", high = "H"
        var index: Int { switch self { case .low: 0; case .medium: 1; case .quartile: 2; case .high: 3 } }
        var mark: Int { switch self { case .low: 1; case .medium: 0; case .quartile: 3; case .high: 2 } }
    }
    /// The topmost row first; true is dark.
    private(set) var rows: [[Bool]]
    private var isFixed: [[Bool]]
    private let version: Int
    private var size: Int { rows.count }

    /// Code words that correct errors, in each block, by correction and version.
    private static let correcting: [[Int]] = [
        [7, 10, 15, 20, 26, 18, 20, 24, 30, 18, 20, 24, 26, 30, 22, 24, 28, 30, 28, 28, 28, 28, 30, 30, 26, 28, 30, 30, 30, 30, 30, 30, 30, 30, 30, 30, 30, 30, 30, 30],
        [10, 16, 26, 18, 24, 16, 18, 22, 22, 26, 30, 22, 22, 24, 24, 28, 28, 26, 26, 26, 26, 28, 28, 28, 28, 28, 28, 28, 28, 28, 28, 28, 28, 28, 28, 28, 28, 28, 28, 28],
        [13, 22, 18, 26, 18, 24, 18, 22, 20, 24, 28, 26, 24, 20, 30, 24, 28, 28, 26, 30, 28, 30, 30, 30, 30, 28, 30, 30, 30, 30, 30, 30, 30, 30, 30, 30, 30, 30, 30, 30],
        [17, 28, 22, 16, 22, 28, 26, 26, 24, 28, 24, 28, 22, 24, 24, 30, 28, 28, 26, 28, 30, 24, 30, 30, 30, 30, 30, 30, 30, 30, 30, 30, 30, 30, 30, 30, 30, 30, 30, 30],
    ]
    private static let blocks: [[Int]] = [
        [1, 1, 1, 1, 1, 2, 2, 2, 2, 4, 4, 4, 4, 4, 6, 6, 6, 6, 7, 8, 8, 9, 9, 10, 12, 12, 12, 13, 14, 15, 16, 17, 18, 19, 19, 20, 21, 22, 24, 25],
        [1, 1, 1, 2, 2, 4, 4, 4, 5, 5, 5, 8, 9, 9, 10, 10, 11, 13, 14, 16, 17, 17, 18, 20, 21, 23, 25, 26, 28, 29, 31, 33, 35, 37, 38, 40, 43, 45, 47, 49],
        [1, 1, 2, 2, 4, 4, 6, 6, 8, 8, 8, 10, 12, 16, 12, 17, 16, 18, 21, 20, 23, 23, 25, 27, 29, 34, 34, 35, 38, 40, 43, 45, 48, 51, 53, 56, 59, 62, 65, 68],
        [1, 1, 2, 4, 4, 4, 5, 6, 8, 8, 11, 11, 16, 16, 18, 16, 19, 21, 25, 25, 25, 34, 30, 32, 35, 37, 40, 42, 45, 48, 51, 54, 57, 60, 63, 66, 70, 74, 77, 81],
    ]
    /// Code words of a version in all: what is left of its modules by everything that is fixed.
    private static func words(_ version: Int) -> Int {
        var modules = (16 * version + 128) * version + 64
        if version >= 2 {
            let marks = version / 7 + 2
            modules -= (25 * marks - 10) * marks - 55
            if version >= 7 { modules -= 36 }
        }
        return modules / 8
    }

    private struct Bits {
        var all: [Bool] = []
        mutating func add(_ value: Int, _ count: Int) { for bit in (0..<count).reversed() { all.append(value >> bit & 1 == 1) } }
    }
    private static let letters = Array("0123456789ABCDEFGHIJKLMNOPQRSTUVWXYZ $%*+-./:".utf8)

    /// Nil if it is too much for any code.
    init?(_ message: [UInt8], _ correction: Correction) {
        let digits = message.allSatisfy { $0 >= 48 && $0 <= 57 } && !message.isEmpty, indices = message.compactMap(Self.letters.firstIndex), capitals = indices.count == message.count && !message.isEmpty
        func content(_ version: Int) -> Bits {
            var bits = Bits()
            let class_ = version < 10 ? 0 : version < 27 ? 1 : 2
            if digits {
                bits.add(1, 4)
                bits.add(message.count, [10, 12, 14][class_])
                for start in stride(from: 0, to: message.count, by: 3) {
                    let part = message[start..<min(start + 3, message.count)]
                    bits.add(part.reduce(0) { $0 * 10 + Int($1) - 48 }, part.count * 3 + 1)
                }
            } else if capitals {
                bits.add(2, 4)
                bits.add(message.count, [9, 11, 13][class_])
                for start in stride(from: 0, to: indices.count, by: 2) {
                    if start + 1 < indices.count { bits.add(indices[start] * 45 + indices[start + 1], 11) } else { bits.add(indices[start], 6) }
                }
            } else {
                bits.add(4, 4)
                bits.add(message.count, class_ == 0 ? 8 : 16)
                for byte in message { bits.add(Int(byte), 8) }
            }
            return bits
        }
        let level = correction.index
        func room(_ version: Int) -> Int { Self.words(version) - Self.correcting[level][version - 1] * Self.blocks[level][version - 1] }
        guard let version = (1...40).first(where: { content($0).all.count <= room($0) * 8 }) else { return nil }
        self.version = version
        var bits = content(version)
        bits.add(0, min(4, room(version) * 8 - bits.all.count))
        bits.add(0, (8 - bits.all.count % 8) % 8)
        var words = stride(from: 0, to: bits.all.count, by: 8).map { start in bits.all[start..<start + 8].reduce(UInt8(0)) { $0 << 1 | ($1 ? 1 : 0) } }
        for filler in 0..<(room(version) - words.count) { words.append(filler % 2 == 0 ? 0xEC : 0x11) }

        // Blocks with words of their own to correct them, woven into each other.
        let count = Self.blocks[level][version - 1], correcting = Self.correcting[level][version - 1], short = room(version) / count, long = room(version) % count
        let divisor = ReedSolomon.divisor(correcting)
        var parts: [(data: [UInt8], correcting: [UInt8])] = [], at = 0
        for block in 0..<count {
            let length = short + (block >= count - long ? 1 : 0), data = Array(words[at..<at + length])
            at += length
            parts.append((data, ReedSolomon.remainder(data, divisor)))
        }
        var woven: [UInt8] = []
        for index in 0...short { for part in parts where index < part.data.count { woven.append(part.data[index]) } }
        for index in 0..<correcting { for part in parts { woven.append(part.correcting[index]) } }

        rows = Array(repeating: Array(repeating: false, count: 17 + 4 * version), count: 17 + 4 * version)
        isFixed = rows
        placeMarks()
        place(woven)
        // Of eight ways to mix light and dark the one that is easiest to read.
        var best: (penalty: Int, mask: Int)?
        for mask in 0..<8 {
            mix(mask)
            placeFormat(correction, mask)
            let penalty = penalty
            if best.map({ penalty < $0.penalty }) ?? true { best = (penalty, mask) }
            mix(mask)
        }
        mix(best!.mask)
        placeFormat(correction, best!.mask)
    }

    private mutating func fix(_ column: Int, _ row: Int, _ isDark: Bool) { (rows[row][column], isFixed[row][column]) = (isDark, true) }
    private mutating func placeMarks() {
        for index in 0..<size {
            fix(6, index, index % 2 == 0)
            fix(index, 6, index % 2 == 0)
        }
        for (x, y) in [(3, 3), (size - 4, 3), (3, size - 4)] {
            for j in -4...4 { for i in -4...4 where rows.indices.contains(x + i) && rows.indices.contains(y + j) { let ring = max(abs(i), abs(j)); fix(x + i, y + j, ring != 2 && ring != 4) } }
        }
        if version > 1 {
            let count = version / 7 + 2, step = (version * 8 + count * 3 + 5) / (count * 4 - 4) * 2, places = [6] + (0..<count - 1).reversed().map { size - 7 - $0 * step }
            for (i, x) in places.enumerated() {
                for (j, y) in places.enumerated() where !(i == 0 && j == 0 || i == 0 && j == count - 1 || i == count - 1 && j == 0) {
                    for v in -2...2 { for u in -2...2 { fix(x + u, y + v, max(abs(u), abs(v)) != 1) } }
                }
            }
        }
        // Where the format will be.
        placeFormat(.low, 0)
        if version >= 7 {
            var rest = version
            for _ in 0..<12 { rest = rest << 1 ^ (rest >> 11) * 0x1F25 }
            let bits = version << 12 | rest
            for index in 0..<18 {
                let (near, far) = (index / 3, size - 11 + index % 3)
                fix(far, near, bits >> index & 1 == 1)
                fix(near, far, bits >> index & 1 == 1)
            }
        }
    }
    private mutating func placeFormat(_ correction: Correction, _ mask: Int) {
        let data = correction.mark << 3 | mask
        var rest = data
        for _ in 0..<10 { rest = rest << 1 ^ (rest >> 9) * 0x537 }
        let bits = (data << 10 | rest) ^ 0x5412
        func bit(_ index: Int) -> Bool { bits >> index & 1 == 1 }
        for index in 0...5 { fix(8, index, bit(index)) }
        fix(8, 7, bit(6))
        fix(8, 8, bit(7))
        fix(7, 8, bit(8))
        for index in 9..<15 { fix(14 - index, 8, bit(index)) }
        for index in 0..<8 { fix(size - 1 - index, 8, bit(index)) }
        for index in 8..<15 { fix(8, size - 15 + index, bit(index)) }
        fix(8, size - 8, true)
    }
    /// In columns of two from the right, up and down.
    private mutating func place(_ words: [UInt8]) {
        var bit = 0
        for right in stride(from: size - 1, to: 0, by: -2).map({ $0 <= 6 ? $0 - 1 : $0 }) {
            for step in 0..<size {
                for column in [right, right - 1] {
                    let row = (right + 1) & 2 == 0 ? size - 1 - step : step
                    guard !isFixed[row][column], bit < words.count * 8 else { continue }
                    rows[row][column] = words[bit >> 3] >> (7 - bit & 7) & 1 == 1
                    bit += 1
                }
            }
        }
    }
    private mutating func mix(_ mask: Int) {
        for y in 0..<size {
            for x in 0..<size where !isFixed[y][x] {
                let turns = switch mask {
                case 0: (x + y) % 2 == 0
                case 1: y % 2 == 0
                case 2: x % 3 == 0
                case 3: (x + y) % 3 == 0
                case 4: (x / 3 + y / 2) % 2 == 0
                case 5: x * y % 2 + x * y % 3 == 0
                case 6: (x * y % 2 + x * y % 3) % 2 == 0
                default: ((x + y) % 2 + x * y % 3) % 2 == 0
                }
                if turns { rows[y][x].toggle() }
            }
        }
    }
    private var penalty: Int {
        var sum = 0
        let columns = (0..<size).map { x in rows.map { $0[x] } }
        /// What looks like a corner mark, with light on one side.
        let marks: [[Bool]] = [[true, false, true, true, true, false, true, false, false, false, false], [false, false, false, false, true, false, true, true, true, false, true]]
        for lines in [rows, columns] {
            for line in lines {
                var run = 0, last: Bool?
                for module in line {
                    (run, last) = module == last ? (run + 1, last) : (1, module)
                    if run == 5 { sum += 3 } else if run > 5 { sum += 1 }
                }
                for start in 0...(size - 11) where marks.contains(where: { line[start..<start + 11].elementsEqual($0) }) { sum += 40 }
            }
        }
        for y in 0..<size - 1 { for x in 0..<size - 1 where rows[y][x] == rows[y][x + 1] && rows[y][x] == rows[y + 1][x] && rows[y][x] == rows[y + 1][x + 1] { sum += 3 } }
        let dark = rows.reduce(0) { $0 + $1.filter { $0 }.count }, all = size * size
        return sum + (abs(dark * 20 - all * 10) + all - 1) / all * 10 - 10
    }
}
/// Reckons with bytes as the field of 256 numbers of QR codes.
private enum ReedSolomon {
    static func times(_ a: UInt8, _ b: UInt8) -> UInt8 {
        var product = 0
        for bit in (0..<8).reversed() { product = product << 1 ^ (product >> 7) * 0x11D ^ (Int(b) >> bit & 1) * Int(a) }
        return UInt8(product)
    }
    static func divisor(_ degree: Int) -> [UInt8] {
        var result = [UInt8](repeating: 0, count: degree - 1) + [1], root: UInt8 = 1
        for _ in 0..<degree {
            for index in 0..<degree {
                result[index] = times(result[index], root)
                if index + 1 < degree { result[index] ^= result[index + 1] }
            }
            root = times(root, 2)
        }
        return result
    }
    static func remainder(_ data: [UInt8], _ divisor: [UInt8]) -> [UInt8] {
        var result = [UInt8](repeating: 0, count: divisor.count)
        for byte in data {
            let factor = byte ^ result.removeFirst()
            result.append(0)
            for index in divisor.indices { result[index] ^= times(divisor[index], factor) }
        }
        return result
    }
}

/// Bars after Code 128, for texts of ASCII.
enum Code128 {
    /// How wide the three bars and three gaps of each sign are.
    private static let widths = """
    212222 222122 222221 121223 121322 131222 122213 122312 132212 221213 221312 231212 112232 122132 122231 113222 123122 123221 223211 221132 221231 213212 223112 312131 311222 321122 321221 312212 322112 322211 \
    212123 212321 232121 111323 131123 131321 112313 132113 132311 211313 231113 231311 112133 112331 132131 113123 113321 133121 313121 211331 231131 213113 213311 213131 311123 311321 331121 312113 312311 332111 \
    314111 221411 431111 111224 111422 121124 121421 141122 141221 112214 112412 122114 122411 142112 142211 241211 221114 413111 241112 134111 111242 121142 121241 114212 124112 124211 411212 421112 421211 212141 \
    214121 412121 111143 111341 131141 114113 114311 411113 411311 113141 114131 311141 411131 211412 211214 211232 2331112
    """.split(separator: " ").map { $0.utf8.map { Int($0) - 48 } }

    /// Each as wide as the thinnest; true is dark. Nil for a text with other letters.
    static func bars(_ message: [UInt8]) -> [Bool]? {
        guard !message.isEmpty, message.allSatisfy({ $0 < 128 }) else { return nil }
        enum Code: Int { case a = 101, b = 100, c = 99 }
        var signs: [Int] = [], code: Code?, at = 0
        func turn(_ next: Code) {
            guard next != code else { return }
            signs.append(code == nil ? (next == .a ? 103 : next == .b ? 104 : 105) : next.rawValue)
            code = next
        }
        while at < message.count {
            let digits = message[at...].prefix { $0 >= 48 && $0 <= 57 }.count
            // Two digits at a time, where that is worth the change.
            if digits >= 2, code == .c || digits >= 4 && digits % 2 == 0 || digits >= 5 && code == nil && digits % 2 == 0 {
                turn(.c)
                signs.append(Int(message[at] - 48) * 10 + Int(message[at + 1] - 48))
                at += 2
            } else {
                let sign = Int(message[at])
                if sign < 32 { turn(.a) } else if sign >= 96 || code != .a { turn(.b) }
                signs.append(sign < 32 ? sign + 64 : sign - 32)
                at += 1
            }
        }
        signs.append(signs.enumerated().reduce(0) { $0 + max($1.offset, 1) * $1.element } % 103)
        return (signs + [106]).flatMap { sign in widths[sign].enumerated().flatMap { Array(repeating: $0.offset % 2 == 0, count: $0.element) } }
    }
}
