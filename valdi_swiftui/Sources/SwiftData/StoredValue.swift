import Foundation

/// A value as the store has it.
enum StoredValue: Equatable, Sendable {
    case bool(Bool), int(Int64), real(Double), text(String), data(Data), coded(Data)
    /// Bytes in a file of their own.
    case outside(String)
    case links([UInt64])

    /// Larger ones are not written with the others, where the model says so.
    static let inside = 64 * 1024

    init(_ value: Any, isOutside: Bool) throws {
        switch value {
        case let value as Bool where type(of: value) == Bool.self: self = .bool(value)
        case let value as Int: self = .int(Int64(value))
        case let value as Double: self = .real(value)
        case let value as String: self = .text(value)
        case let value as Date: self = .real(value.timeIntervalSinceReferenceDate)
        case let value as Data: self = .data(value)
        case let value as any Encodable:
            let encoder = JSONEncoder()
            encoder.nonConformingFloatEncodingStrategy = .convertToString(positiveInfinity: "∞", negativeInfinity: "-∞", nan: "nan")
            encoder.outputFormatting = .sortedKeys
            // Not every version of JSON has a text or a number by itself.
            self = .coded(try encoder.encode([AnyEncodable(value)]))
        default: throw CocoaError(.coderInvalidValue)
        }
    }
    private struct AnyEncodable: Encodable {
        let value: any Encodable
        init(_ value: any Encodable) { self.value = value }
        func encode(to encoder: any Encoder) throws { try value.encode(to: encoder) }
    }
    static func read(_ stored: StoredValue, as type: any Any.Type) -> Any? {
        let plain = (type as? any AnyOptional.Type)?.wrapped ?? type
        switch stored {
        case .bool(let value): if plain == Bool.self { return value }
        case .int(let value):
            if plain == Int.self { return Int(exactly: value) }
            // The variable has another type now, which has room for it.
            if plain == Double.self { return Double(value) }
            return decoded(Data("[\(value)]".utf8), type)
        case .real(let value):
            if plain == Double.self { return value }
            if plain == Date.self { return Date(timeIntervalSinceReferenceDate: value) }
            return decoded(Data("[\(value)]".utf8), type)
        case .text(let value):
            if plain == String.self { return value }
            return (try? JSONEncoder().encode([value])).flatMap { decoded($0, type) }
        case .data(let value): if plain == Data.self { return value }
        case .coded(let value): return decoded(value, type)
        case .outside, .links: break
        }
        return nil
    }
    private static func decoded(_ data: Data, _ type: any Any.Type) -> Any? {
        func read<T: Decodable>(_: T.Type) -> Any? {
            let decoder = JSONDecoder()
            decoder.nonConformingFloatDecodingStrategy = .convertFromString(positiveInfinity: "∞", negativeInfinity: "-∞", nan: "nan")
            return (try? decoder.decode([T].self, from: data))?.first
        }
        return (type as? any Decodable.Type).flatMap { read($0) }
    }
}

/// The values of a model in the store, by the names of its variables, and when it came there.
struct Row: Equatable, Sendable {
    var values: [String: StoredValue] = [:]
    var order: UInt64 = 0
}

/// Numbers and texts one after the other.
struct ByteWriter {
    var data = Data()
    mutating func number(_ value: UInt64) {
        var rest = value
        while rest >= 0x80 { data.append(UInt8(truncatingIfNeeded: rest) | 0x80); rest >>= 7 }
        data.append(UInt8(rest))
    }
    mutating func fixed(_ value: UInt64) { for shift in stride(from: 0, to: 64, by: 8) { data.append(UInt8(truncatingIfNeeded: value >> UInt64(shift))) } }
    mutating func bytes(_ value: Data) { number(UInt64(value.count)); data.append(value) }
    mutating func text(_ value: String) { bytes(Data(value.utf8)) }
    mutating func value(_ value: StoredValue) {
        switch value {
        case .bool(let value): data.append(value ? 1 : 0)
        case .int(let value): data.append(2); fixed(UInt64(bitPattern: value))
        case .real(let value): data.append(3); fixed(value.bitPattern)
        case .text(let value): data.append(4); text(value)
        case .data(let value): data.append(5); bytes(value)
        case .coded(let value): data.append(6); bytes(value)
        case .outside(let name): data.append(7); text(name)
        case .links(let keys): data.append(8); number(UInt64(keys.count)); keys.forEach { fixed($0) }
        }
    }
}
struct ByteReader {
    let data: Data
    private(set) var at: Int
    init(_ data: Data) { (self.data, at) = (data, data.startIndex) }
    var isAtEnd: Bool { at >= data.endIndex }
    mutating func byte() throws -> UInt8 {
        guard at < data.endIndex else { throw CocoaError(.fileReadCorruptFile) }
        defer { at += 1 }
        return data[at]
    }
    mutating func number() throws -> UInt64 {
        var value: UInt64 = 0, shift: UInt64 = 0
        while true {
            let byte = try byte()
            value |= UInt64(byte & 0x7F) << shift
            if byte & 0x80 == 0 { return value }
            shift += 7
            if shift > 63 { throw CocoaError(.fileReadCorruptFile) }
        }
    }
    mutating func count() throws -> Int {
        guard let count = Int(exactly: try number()), count <= data.endIndex - at else { throw CocoaError(.fileReadCorruptFile) }
        return count
    }
    mutating func fixed() throws -> UInt64 { try stride(from: UInt64(0), to: 64, by: 8).reduce(0) { try $0 | UInt64(byte()) << $1 } }
    mutating func bytes() throws -> Data {
        let count = try count()
        defer { at += count }
        return Data(data[at..<at + count])
    }
    mutating func text() throws -> String { String(decoding: try bytes(), as: UTF8.self) }
    mutating func value() throws -> StoredValue {
        switch try byte() {
        case 0: .bool(false)
        case 1: .bool(true)
        case 2: .int(Int64(bitPattern: try fixed()))
        case 3: .real(Double(bitPattern: try fixed()))
        case 4: .text(try text())
        case 5: .data(try bytes())
        case 6: .coded(try bytes())
        case 7: .outside(try text())
        case 8: .links(try (0..<count()).map { _ in try fixed() })
        default: throw CocoaError(.fileReadCorruptFile)
        }
    }
}
