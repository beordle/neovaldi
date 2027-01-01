import Foundation

/// What is saved of a container's models: all rows in memory, and a file that every save is added to.
///
/// The file is a list of saves, each with its length and a sum of its bytes, so that one that was not written to its end is none. It is written
/// anew once most of it is out of date.
final class Store: @unchecked Sendable {
    typealias Rows = [String: [UInt64: Row]]
    struct Changes { var written: Rows = [:], deleted: [String: Set<UInt64>] = [:], version: Schema.Version? }

    let identifier = UUID().uuidString
    private let lock = NSRecursiveLock()
    private let url: URL?, allowsSave: Bool
    private var rows: Rows = [:]
    private(set) var version: Schema.Version?
    /// As the file says.
    private var writtenVersion: Schema.Version?
    private var order: UInt64 = 0, length = 0, liveLength = 0
    /// Files that a save left behind, which nothing refers to.
    private var outside: URL? { url.map { $0.deletingLastPathComponent().appendingPathComponent(".\($0.deletingPathExtension().lastPathComponent)_SUPPORT/_EXTERNAL_DATA", isDirectory: true) } }

    private static let head = Data("NeoValdi data 1\n".utf8)

    /// With no place, it is there for as long as the container.
    init(at url: URL?, allowsSave: Bool) throws {
        (self.url, self.allowsSave) = (url, allowsSave)
        guard let url else { return }
        if FileManager.default.fileExists(atPath: url.path) { try load(url) } else if allowsSave { try FileManager.default.createDirectory(at: url.deletingLastPathComponent(), withIntermediateDirectories: true) }
    }
    private func load(_ url: URL) throws {
        let data = try Data(contentsOf: url)
        guard data.starts(with: Self.head) else { throw data.isEmpty ? CocoaError(.fileReadCorruptFile) : CocoaError(.fileReadUnsupportedScheme) }
        var reader = ByteReader(data.dropFirst(Self.head.count)), good = Self.head.count
        while !reader.isAtEnd {
            // The app may have been stopped in the middle of a save.
            guard let sum = try? reader.fixed(), let save = try? reader.bytes(), sum == Self.sum(save), let changes = try? Self.read(save) else { break }
            apply(changes)
            writtenVersion = version
            good = reader.at - data.startIndex
        }
        length = good
        if good < data.count, allowsSave { try rewrite() }
    }

    func rows(of entity: String) -> [UInt64: Row] { lock.withLock { rows[entity] ?? [:] } }
    func row(_ entity: String, _ key: UInt64) -> Row? { lock.withLock { rows[entity]?[key] } }
    var entities: Set<String> { lock.withLock { Set(rows.keys) } }
    func nextOrder() -> UInt64 { lock.withLock { order += 1; return order } }

    private func apply(_ changes: Changes) {
        if let version = changes.version { self.version = version }
        for (entity, keys) in changes.deleted { for key in keys { rows[entity]?[key] = nil } }
        for (entity, written) in changes.written {
            rows[entity, default: [:]].merge(written) { $1 }
            for row in written.values { order = max(order, row.order) }
        }
    }
    /// All of it, or nothing where it cannot be written.
    func save(_ changes: Changes) throws {
        try lock.withLock {
            guard allowsSave else { throw CocoaError(.fileWriteNoPermission) }
            var changes = changes, left: Set<String> = []
            changes.version = changes.version ?? (version == writtenVersion ? nil : version)
            if let url {
                // What was in a file of its own, and is another now.
                func names(_ row: Row?) -> Set<String> { Set((row?.values.values).map { $0.compactMap { if case .outside(let name) = $0 { name } else { nil } } } ?? []) }
                for (entity, written) in changes.written {
                    for (key, row) in written {
                        var row = row
                        for (name, value) in row.values { if case .data(let data) = value, data.count > StoredValue.inside, isOutside(entity, name) { row.values[name] = .outside(try putOutside(data)) } }
                        changes.written[entity]![key] = row
                        left.formUnion(names(rows[entity]?[key]).subtracting(names(row)))
                    }
                }
                for (entity, keys) in changes.deleted { for key in keys { left.formUnion(names(rows[entity]?[key])) } }
                try write(Self.written(changes), to: url)
            }
            apply(changes)
            writtenVersion = version
            if let outside { for name in left { try? FileManager.default.removeItem(at: outside.appendingPathComponent(name)) } }
            if url != nil, length > 256 * 1024, length > 4 * max(liveLength, 64 * 1024) { try? rewrite() }
        }
    }
    private func write(_ save: Data, to url: URL) throws {
        var writer = ByteWriter()
        writer.fixed(Self.sum(save))
        writer.bytes(save)
        if length == 0 {
            try (Self.head + writer.data).write(to: url, options: .atomic)
            length = Self.head.count + writer.data.count
        } else {
            let file = try FileHandle(forWritingTo: url)
            defer { try? file.close() }
            try file.seek(toOffset: UInt64(length))
            do { try file.write(contentsOf: writer.data) } catch {
                try? file.truncate(atOffset: UInt64(length))
                throw error
            }
            length += writer.data.count
        }
        if liveLength == 0 { liveLength = length }
    }
    /// Only what is there now.
    private func rewrite() throws {
        guard let url else { return }
        let save = Self.written(Changes(written: rows, version: version))
        var writer = ByteWriter()
        writer.fixed(Self.sum(save))
        writer.bytes(save)
        try (Self.head + writer.data).write(to: url, options: .atomic)
        length = Self.head.count + writer.data.count
        liveLength = length
    }
    func erase() throws {
        try lock.withLock {
            (rows, length, liveLength, writtenVersion) = ([:], 0, 0, nil)
            guard let url else { return }
            if FileManager.default.fileExists(atPath: url.path) { try FileManager.default.removeItem(at: url) }
            if let folder = outside?.deletingLastPathComponent(), FileManager.default.fileExists(atPath: folder.path) { try FileManager.default.removeItem(at: folder) }
        }
    }

    // MARK: Files beside it

    /// The names of the variables whose bytes are kept in files of their own.
    var outsideNames: Set<[String]> = []
    private func isOutside(_ entity: String, _ name: String) -> Bool { outsideNames.contains([entity, name]) }
    private func putOutside(_ data: Data) throws -> String {
        let folder = outside!, name = UUID().uuidString
        try FileManager.default.createDirectory(at: folder, withIntermediateDirectories: true)
        try data.write(to: folder.appendingPathComponent(name), options: .atomic)
        return name
    }
    func inside(_ row: Row) -> Row {
        var row = row
        for (name, value) in row.values { if case .outside(let file) = value { row.values[name] = outside.flatMap { try? Data(contentsOf: $0.appendingPathComponent(file)) }.map { .data($0) } } }
        return row
    }

    // MARK: A save in bytes

    private static func sum(_ data: Data) -> UInt64 { data.reduce(0xCBF2_9CE4_8422_2325) { ($0 ^ UInt64($1)) &* 0x100_0000_01B3 } }
    private static func written(_ changes: Changes) -> Data {
        var writer = ByteWriter()
        writer.number(changes.version == nil ? 0 : 1)
        if let version = changes.version { for part in [version.major, version.minor, version.patch] { writer.number(UInt64(max(part, 0))) } }
        writer.number(UInt64(changes.deleted.count))
        for (entity, keys) in changes.deleted.sorted(by: { $0.key < $1.key }) {
            writer.text(entity)
            writer.number(UInt64(keys.count))
            keys.forEach { writer.fixed($0) }
        }
        writer.number(UInt64(changes.written.count))
        for (entity, rows) in changes.written.sorted(by: { $0.key < $1.key }) {
            writer.text(entity)
            // The names are said once.
            let names = Set(rows.values.flatMap(\.values.keys)).sorted(), places = Dictionary(uniqueKeysWithValues: names.enumerated().map { ($1, $0) })
            writer.number(UInt64(names.count))
            names.forEach { writer.text($0) }
            writer.number(UInt64(rows.count))
            for (key, row) in rows {
                writer.fixed(key)
                writer.number(row.order)
                writer.number(UInt64(row.values.count))
                for (name, value) in row.values { writer.number(UInt64(places[name]!)); writer.value(value) }
            }
        }
        return writer.data
    }
    private static func read(_ data: Data) throws -> Changes {
        var reader = ByteReader(data), changes = Changes()
        if try reader.number() == 1 { changes.version = Schema.Version(Int(try reader.number()), Int(try reader.number()), Int(try reader.number())) }
        for _ in 0..<(try reader.count()) {
            let entity = try reader.text()
            changes.deleted[entity] = Set(try (0..<reader.count()).map { _ in try reader.fixed() })
        }
        for _ in 0..<(try reader.count()) {
            let entity = try reader.text(), names = try (0..<reader.count()).map { _ in try reader.text() }
            var rows: [UInt64: Row] = [:]
            for _ in 0..<(try reader.count()) {
                let key = try reader.fixed()
                var row = Row()
                row.order = try reader.number()
                for _ in 0..<(try reader.count()) {
                    let place = Int(try reader.number())
                    guard names.indices.contains(place) else { throw CocoaError(.fileReadCorruptFile) }
                    row.values[names[place]] = try reader.value()
                }
                rows[key] = row
            }
            changes.written[entity] = rows
        }
        return changes
    }

    // MARK: Another form of the data

    /// Brings the rows to what the models are now: variables by their new names, new ones with their defaults. Fails where one has to have a value and there is none.
    func bring(to schema: Schema) throws {
        try lock.withLock {
            var changes = Changes()
            for kind in schema.kinds {
                for (key, row) in rows[kind.name] ?? [:] {
                    var new = row
                    for property in kind.properties where new.values[property.name] == nil {
                        if property.originalName != property.name, let old = new.values.removeValue(forKey: property.originalName) { new.values[property.name] = old } else if let attribute = property as? Schema.Attribute, !attribute.isEphemeral {
                            if let value = attribute.defaultValue { new.values[property.name] = try StoredValue(value, isOutside: false) } else if !attribute.isOptional { throw SwiftDataError(.loadIssueModelContainer, "\(kind.name).\(attribute.name) is new, and there is no value for those that are saved already") }
                        }
                    }
                    for (name, value) in new.values {
                        let isKnown = kind.attributesByName[name].map { attribute in if case .outside = value { true } else { StoredValue.read(value, as: attribute.valueType) != nil } } ?? true
                        if !isKnown {
                            guard let attribute = kind.attributesByName[name], attribute.isOptional || attribute.defaultValue != nil else { throw SwiftDataError(.loadIssueModelContainer, "\(kind.name).\(name) has another type than what is saved") }
                            new.values[name] = try attribute.defaultValue.map { try StoredValue($0, isOutside: false) }
                        }
                    }
                    if new != row { changes.written[kind.name, default: [:]][key] = new }
                }
            }
            if version != schema.version { changes.version = schema.version }
            if allowsSave, url == nil || !rows.isEmpty, !changes.written.isEmpty || changes.version != nil { try save(changes) } else { apply(changes) }
        }
    }
}

/// Why something could not be done with models.
public struct SwiftDataError: LocalizedError, Equatable, Sendable, CustomStringConvertible {
    enum Kind: Hashable { case loadIssueModelContainer, modelValidationFailure, missingModelContext, backwardMigration, unknownSchema, unsupportedPredicate, unsupportedSortDescriptor, includePendingChangesWithBatchSize }
    private let kind: Kind, detail: String
    init(_ kind: Kind, _ detail: String = "") { (self.kind, self.detail) = (kind, detail) }
    public static let loadIssueModelContainer = Self(.loadIssueModelContainer), modelValidationFailure = Self(.modelValidationFailure), missingModelContext = Self(.missingModelContext)
    public static let backwardMigration = Self(.backwardMigration), unknownSchema = Self(.unknownSchema), includePendingChangesWithBatchSize = Self(.includePendingChangesWithBatchSize)
    // What went wrong in detail is for those who read it.
    public static func == (a: Self, b: Self) -> Bool { a.kind == b.kind }
    public static func ~= (match: SwiftDataError, error: any Error) -> Bool { (error as? SwiftDataError) == match }
    public var description: String { detail.isEmpty ? "SwiftDataError.\(kind)" : "SwiftDataError.\(kind): \(detail)" }
    public var errorDescription: String? { description }
}
