import Foundation

/// The values that a navigation stack shows the pages of, of any types.
public struct NavigationPath {
    /// A value that came out of storage waits as text until its type is asked for.
    enum Element {
        case plain(any Hashable)
        case codable(any Hashable & Codable)
        var value: any Hashable {
            switch self {
            case .plain(let value): value
            case .codable(let value): value
            }
        }
    }
    var elements: [Element] = []
    public init() {}
    public init<S: Sequence>(_ elements: S) where S.Element: Hashable { self.elements = elements.map { .plain($0) } }
    public init<S: Sequence>(_ elements: S) where S.Element: Hashable & Codable { self.elements = elements.map { .codable($0) } }
    public init(_ codable: CodableRepresentation) { elements = codable.values.map { .codable($0) } }

    public var count: Int { elements.count }
    public var isEmpty: Bool { elements.isEmpty }
    public mutating func append<V: Hashable>(_ value: V) { elements.append((value as? any Hashable & Codable).map(Element.codable) ?? .plain(value)) }
    public mutating func append<V: Hashable & Codable>(_ value: V) { elements.append(.codable(value)) }
    public mutating func removeLast(_ k: Int = 1) { elements.removeLast(k) }

    /// What can be stored of it: nothing where a value in it cannot be encoded.
    public var codable: CodableRepresentation? {
        var values: [any Hashable & Codable] = []
        for element in elements {
            guard case .codable(let value) = element else { return nil }
            values.append(value)
        }
        return CodableRepresentation(values: values)
    }
    /// Each value as the name of its type and its JSON, the last one first.
    public struct CodableRepresentation: Codable {
        let values: [any Hashable & Codable]
        init(values: [any Hashable & Codable]) { self.values = values }
        public init(from decoder: any Decoder) throws {
            var container = try decoder.unkeyedContainer(), values: [any Hashable & Codable] = []
            while !container.isAtEnd {
                let name = try container.decode(String.self), text = try container.decode(String.self)
                guard let type = _typeByName(name) as? any (Hashable & Codable).Type else {
                    throw DecodingError.dataCorruptedError(in: container, debugDescription: "There is no type \(name) that can be decoded")
                }
                values.append(try JSONDecoder().decode(type, from: Data(text.utf8)))
            }
            self.values = values.reversed()
        }
        public func encode(to encoder: any Encoder) throws {
            var container = encoder.unkeyedContainer()
            for value in values.reversed() {
                guard let name = _mangledTypeName(type(of: value)) else {
                    throw EncodingError.invalidValue(value, .init(codingPath: encoder.codingPath, debugDescription: "Its type has no name"))
                }
                try container.encode(name)
                try container.encode(String(decoding: JSONEncoder().encode(value), as: UTF8.self))
            }
        }
    }
}
extension NavigationPath: Equatable {
    public static func == (a: NavigationPath, b: NavigationPath) -> Bool { a.elements.map { AnyHashable($0.value) } == b.elements.map { AnyHashable($0.value) } }
}
extension NavigationPath.CodableRepresentation: Equatable {
    public static func == (a: Self, b: Self) -> Bool { a.values.map { AnyHashable($0) } == b.values.map { AnyHashable($0) } }
}

/// The path of a stack, whatever it is kept in.
@MainActor struct PathAccess {
    /// What the pages that are shown are made of, and what it holds by now.
    let values: [any Hashable], now: () -> [any Hashable]
    /// False where the path does not take values of this type.
    let append: (any Hashable) -> Bool
    private let removeLast: (Int) -> Void
    /// Only the first `count` values stay.
    func cut(to count: Int) {
        let rest = now().count - count
        if rest > 0 { removeLast(rest) }
    }
    /// Only this value over the root.
    func set(_ value: any Hashable) {
        cut(to: 0)
        _ = append(value)
    }

    init(_ path: Binding<NavigationPath>) {
        let now: () -> [any Hashable] = { path.wrappedValue.elements.map(\.value) }
        (self.now, values) = (now, now())
        append = { value in
            func add<V: Hashable>(_ value: V) { path.wrappedValue.append(value) }
            add(value)
            return true
        }
        removeLast = { path.wrappedValue.removeLast(min($0, path.wrappedValue.count)) }
    }
    init<Data: MutableCollection & RandomAccessCollection & RangeReplaceableCollection>(_ path: Binding<Data>) where Data.Element: Hashable {
        let now: () -> [any Hashable] = { path.wrappedValue.map { $0 as any Hashable } }
        (self.now, values) = (now, now())
        append = { value in
            guard let value = value as? Data.Element else { return false }
            path.wrappedValue.append(value)
            return true
        }
        removeLast = { count in
            var values = path.wrappedValue
            values.removeSubrange(values.index(values.endIndex, offsetBy: -Swift.min(count, values.count))...)
            path.wrappedValue = values
        }
    }
}
