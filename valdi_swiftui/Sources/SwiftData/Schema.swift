import Foundation

/// What kinds of models there are in a container, and what is kept of each.
public final class Schema: Hashable, @unchecked Sendable {
    /// Of an app's data, to tell which form of it a store has.
    public struct Version: Hashable, Comparable, Codable, Sendable, CustomStringConvertible {
        public let major, minor, patch: Int
        public init(_ major: Int, _ minor: Int, _ patch: Int) { (self.major, self.minor, self.patch) = (major, minor, patch) }
        public static func < (a: Self, b: Self) -> Bool { (a.major, a.minor, a.patch) < (b.major, b.minor, b.patch) }
        public var description: String { "\(major).\(minor).\(patch)" }
    }
    public let version: Version
    public let entities: [Entity]
    public var entitiesByName: [String: Entity] { Dictionary(uniqueKeysWithValues: entities.map { ($0.name, $0) }) }
    let kinds: [ModelKind]
    private let byName: [String: ModelKind]

    /// With the models that those named here are related to.
    public init(_ types: [any PersistentModel.Type], version: Version = Version(1, 0, 0)) {
        self.version = version
        var all: [ModelKind] = [], waiting = types.map(ModelKind.of), known: Set<String> = []
        while !waiting.isEmpty {
            let kind = waiting.removeFirst()
            guard known.insert(kind.name).inserted else { continue }
            all.append(kind)
            waiting += kind.relationships.map { ModelKind.of($0.destination) }
        }
        kinds = all
        byName = Dictionary(uniqueKeysWithValues: all.map { ($0.name, $0) })
        entities = all.map { Entity($0) }
    }
    public convenience init(versionedSchema: any VersionedSchema.Type) { self.init(versionedSchema.models, version: versionedSchema.versionIdentifier) }
    public func entity<T: PersistentModel>(for type: T.Type) -> Entity? { entitiesByName[Self.entityName(for: type)] }
    public static func entityName(for type: any PersistentModel.Type) -> String { String(describing: type) }

    func kind(_ name: String) -> ModelKind? { byName[name] }
    public static func == (a: Schema, b: Schema) -> Bool { a.version == b.version && Set(a.kinds.map { ObjectIdentifier($0) }) == Set(b.kinds.map { ObjectIdentifier($0) }) }
    public func hash(into hasher: inout Hasher) { hasher.combine(version) }
}

/// Something that a model keeps.
public protocol SchemaProperty: Hashable, Sendable {
    var name: String { get }
    /// What it was called in the store before.
    var originalName: String { get }
    var valueType: any Any.Type { get }
    var isAttribute: Bool { get }
    var isRelationship: Bool { get }
    var isTransient: Bool { get }
    var isOptional: Bool { get }
    var isUnique: Bool { get }
}
extension SchemaProperty { public var isTransient: Bool { false } }

extension Schema {
    /// A kind of model.
    public final class Entity: Hashable, @unchecked Sendable {
        public let name: String
        public let attributes: Set<Attribute>, relationships: Set<Relationship>
        public let uniquenessConstraints: [[String]]
        public var attributesByName: [String: Attribute] { Dictionary(uniqueKeysWithValues: attributes.map { ($0.name, $0) }) }
        public var relationshipsByName: [String: Relationship] { Dictionary(uniqueKeysWithValues: relationships.map { ($0.name, $0) }) }
        public let properties: [any SchemaProperty]
        public var storedProperties: [any SchemaProperty] { properties }
        public var storedPropertiesByName: [String: any SchemaProperty] { Dictionary(uniqueKeysWithValues: properties.map { ($0.name, $0) }) }
        init(_ kind: ModelKind) {
            name = kind.name
            (attributes, relationships) = (Set(kind.attributes), Set(kind.relationships))
            (properties, uniquenessConstraints) = (kind.properties, kind.uniques)
        }
        public static func == (a: Entity, b: Entity) -> Bool { a.name == b.name && a.attributes == b.attributes && a.relationships == b.relationships }
        public func hash(into hasher: inout Hasher) { hasher.combine(name) }
    }

    /// A value that a model keeps.
    public final class Attribute: SchemaProperty, @unchecked Sendable {
        public struct Option: Hashable, Sendable {
            fileprivate enum Kind: Hashable { case unique, externalStorage, ephemeral, preserveValueOnDeletion }
            fileprivate let kind: Kind
            /// There is one model for each value. Another with the same takes its place.
            public static var unique: Option { Option(kind: .unique) }
            /// The value is kept beside the store.
            public static var externalStorage: Option { Option(kind: .externalStorage) }
            /// Changes of it are told and not saved.
            public static var ephemeral: Option { Option(kind: .ephemeral) }
        }
        public internal(set) var name: String, originalName: String
        public let options: [Option]
        public internal(set) var valueType: any Any.Type
        public internal(set) var defaultValue: Any?
        public let hashModifier: String?
        public var isAttribute: Bool { true }
        public var isRelationship: Bool { false }
        public var isOptional: Bool { valueType is any AnyOptional.Type }
        public var isUnique: Bool { options.contains(.unique) }
        var isOutside: Bool { options.contains(.externalStorage) }
        var isEphemeral: Bool { options.contains(.ephemeral) }

        public init(_ options: Option..., originalName: String? = nil, hashModifier: String? = nil) {
            (name, self.originalName, self.options, valueType, self.hashModifier) = ("", originalName ?? "", options, Never.self, hashModifier)
        }
        public init(name: String, originalName: String? = nil, options: [Option] = [], valueType: any Any.Type, defaultValue: Any? = nil, hashModifier: String? = nil) {
            (self.name, self.originalName, self.options, self.valueType, self.defaultValue, self.hashModifier) = (name, originalName ?? name, options, valueType, defaultValue, hashModifier)
        }
        /// One that is written at a variable, with what the variable says itself.
        func named(_ name: String, _ type: any Any.Type, _ value: Any?) -> Attribute {
            Attribute(name: name, originalName: originalName.isEmpty ? name : originalName, options: options, valueType: type, defaultValue: value, hashModifier: hashModifier)
        }
        public static func == (a: Attribute, b: Attribute) -> Bool { a.name == b.name && a.originalName == b.originalName && a.options == b.options && a.valueType == b.valueType && a.hashModifier == b.hashModifier }
        public func hash(into hasher: inout Hasher) { hasher.combine(name) }
    }

    /// Other models that a model refers to.
    public final class Relationship: SchemaProperty, @unchecked Sendable {
        /// What becomes of them when it is deleted.
        public enum DeleteRule: String, Codable, Hashable, Sendable, CaseIterable { case noAction, nullify, cascade, deny }
        public struct Option: Hashable, Sendable {
            /// One of its models is related to no other model in the same way.
            public static var unique: Option { Option() }
        }
        public internal(set) var name: String, originalName: String
        public let options: [Option]
        public internal(set) var valueType: any Any.Type
        public let deleteRule: DeleteRule
        public let minimumModelCount, maximumModelCount: Int?
        public let inverseKeyPath: AnyKeyPath?
        public internal(set) var keypath: AnyKeyPath?
        public let hashModifier: String?
        public var isAttribute: Bool { false }
        public var isRelationship: Bool { true }
        public var isOptional: Bool { valueType is any AnyOptional.Type }
        public var isUnique: Bool { options.contains(.unique) }
        public var isToOneRelationship: Bool { !shape._isMany }
        /// The name of the kind of models that it refers to.
        var destinationKind: ModelKind { ModelKind.of(destination) }
        var destination: any PersistentModel.Type { shape._destination }
        var shape: any _RelationshipValue.Type { valueType as! any _RelationshipValue.Type }
        public var inverseName: String? { inverse?.name }
        /// The one of the other side that says the same, once it is asked for.
        fileprivate(set) var inverse: Relationship?

        public init(_ options: Option..., deleteRule: DeleteRule = .nullify, minimumModelCount: Int? = 0, maximumModelCount: Int? = 0, originalName: String? = nil, inverse: AnyKeyPath? = nil, hashModifier: String? = nil) {
            (name, self.originalName, self.options, valueType, self.deleteRule) = ("", originalName ?? "", options, Never.self, deleteRule)
            (self.minimumModelCount, self.maximumModelCount, inverseKeyPath, self.hashModifier) = (minimumModelCount, maximumModelCount, inverse, hashModifier)
        }
        private init(_ said: Relationship, _ name: String, _ keyPath: AnyKeyPath) {
            (self.name, originalName, options, valueType, deleteRule) = (name, said.originalName.isEmpty ? name : said.originalName, said.options, type(of: keyPath).valueType, said.deleteRule)
            (minimumModelCount, maximumModelCount, inverseKeyPath, keypath, hashModifier) = (said.minimumModelCount, said.maximumModelCount, said.inverseKeyPath, keyPath, said.hashModifier)
        }
        func named(_ name: String, _ keyPath: AnyKeyPath) -> Relationship { Relationship(self, name, keyPath) }
        public static func == (a: Relationship, b: Relationship) -> Bool { a.name == b.name && a.keypath == b.keypath && a.deleteRule == b.deleteRule && a.options == b.options && a.inverseKeyPath == b.inverseKeyPath }
        public func hash(into hasher: inout Hasher) { hasher.combine(name) }
    }

    /// What the macro of a model says of one of its variables.
    public struct PropertyMetadata {
        let name: String, keyPath: AnyKeyPath?, defaultValue: Any?, metadata: Any?, unique: [[AnyKeyPath]]
        public init(name: String, keypath: AnyKeyPath, defaultValue: Any? = nil, metadata: Any? = nil) { (self.name, keyPath, self.defaultValue, self.metadata, unique) = (name, keypath, defaultValue, metadata, []) }
        private init(unique: [[AnyKeyPath]]) { (name, keyPath, defaultValue, metadata, self.unique) = ("", nil, nil, nil, unique) }
        public static func _unique(_ sets: [[AnyKeyPath]]) -> Self { Self(unique: sets) }
    }
}

/// The models of an app in one version of it.
public protocol VersionedSchema {
    static var models: [any PersistentModel.Type] { get }
    static var versionIdentifier: Schema.Version { get }
}

// MARK: Kinds of models

protocol AnyOptional { static var wrapped: any Any.Type { get }; static var none: Any { get } }
extension Optional: AnyOptional {
    static var wrapped: any Any.Type { Wrapped.self }
    static var none: Any { Self.none as Any }
}

/// A type of a variable that refers to other models: one, one or none, or many.
public protocol _RelationshipValue {
    static var _destination: any PersistentModel.Type { get }
    static var _isMany: Bool { get }
    /// Of the models that it refers to, or of nothing. Nil where there has to be one and there is none.
    static func _made(of models: [any PersistentModel]?) -> Any?
    /// Nil for nothing.
    var _models: [any PersistentModel]? { get }
}
extension PersistentModel {
    public static var _destination: any PersistentModel.Type { Self.self }
    public static var _isMany: Bool { false }
    public static func _made(of models: [any PersistentModel]?) -> Any? { models?.first as? Self }
    public var _models: [any PersistentModel]? { [self] }
}
extension Array: _RelationshipValue where Element: PersistentModel {
    public static var _destination: any PersistentModel.Type { Element.self }
    public static var _isMany: Bool { true }
    public static func _made(of models: [any PersistentModel]?) -> Any? { models?.compactMap { $0 as? Element } ?? [] }
    public var _models: [any PersistentModel]? { self }
}
extension Optional: _RelationshipValue where Wrapped: _RelationshipValue {
    public static var _destination: any PersistentModel.Type { Wrapped._destination }
    public static var _isMany: Bool { Wrapped._isMany }
    public static func _made(of models: [any PersistentModel]?) -> Any? {
        let value: Wrapped? = models.flatMap { Wrapped._made(of: $0) as? Wrapped }
        return .some(value as Any)
    }
    public var _models: [any PersistentModel]? { self?._models }
}

/// What is known of a class of models, found out once.
final class ModelKind: @unchecked Sendable {
    let type: any PersistentModel.Type, name: String
    let attributes: [Schema.Attribute], relationships: [Schema.Relationship]
    let properties: [any SchemaProperty], uniques: [[String]]
    private let names: [AnyKeyPath: String], paths: [String: AnyKeyPath]
    let attributesByName: [String: Schema.Attribute], relationshipsByName: [String: Schema.Relationship]

    private static let lock = NSRecursiveLock()
    private nonisolated(unsafe) static var known: [ObjectIdentifier: ModelKind] = [:]
    static func of(_ type: any PersistentModel.Type) -> ModelKind {
        lock.withLock {
            if let kind = known[ObjectIdentifier(type)] { return kind }
            let kind = ModelKind(type)
            known[ObjectIdentifier(type)] = kind
            return kind
        }
    }
    private init(_ type: any PersistentModel.Type) {
        (self.type, name) = (type, Schema.entityName(for: type))
        var attributes: [Schema.Attribute] = [], relationships: [Schema.Relationship] = [], properties: [any SchemaProperty] = [], names: [AnyKeyPath: String] = [:], uniques: [[String]] = []
        let all = type.schemaMetadata
        for said in all {
            guard let path = said.keyPath else { continue }
            names[path] = said.name
            let valueType = Swift.type(of: path).valueType
            if valueType is any _RelationshipValue.Type {
                let relationship = (said.metadata as? Schema.Relationship ?? Schema.Relationship()).named(said.name, path)
                relationships.append(relationship)
                properties.append(relationship)
            } else {
                let attribute = (said.metadata as? Schema.Attribute ?? Schema.Attribute()).named(said.name, valueType, said.defaultValue)
                attributes.append(attribute)
                properties.append(attribute)
                if attribute.isUnique { uniques.append([said.name]) }
            }
        }
        for said in all { uniques += said.unique.map { $0.compactMap { names[$0] } }.filter { !$0.isEmpty } }
        (self.attributes, self.relationships, self.properties, self.names, self.uniques) = (attributes, relationships, properties, names, uniques)
        paths = Dictionary(uniqueKeysWithValues: names.map { ($1, $0) })
        attributesByName = Dictionary(uniqueKeysWithValues: attributes.map { ($0.name, $0) })
        relationshipsByName = Dictionary(uniqueKeysWithValues: relationships.map { ($0.name, $0) })
    }
    func name(of path: AnyKeyPath) -> String {
        guard let name = names[path] else { preconditionFailure("\(path) is nothing that \(self.name) keeps") }
        return name
    }
    func path(of name: String) -> AnyKeyPath { paths[name]! }

    private var hasInverses = false
    /// The relationship of the other kind that is changed with this one: the one that either of them names, or the only one that there can be.
    func inverse(of relationship: Schema.Relationship) -> Schema.Relationship? {
        Self.lock.withLock {
            if !hasInverses {
                hasInverses = true
                for one in relationships { one.inverse = findInverse(of: one) }
            }
            return relationship.inverse
        }
    }
    private func findInverse(of one: Schema.Relationship) -> Schema.Relationship? {
        let other = one.destinationKind
        if let path = one.inverseKeyPath { return other.relationshipsByName[other.name(of: path)] }
        let back = other.relationships.filter { $0.destination == type }
        if let named = back.first(where: { $0.inverseKeyPath == one.keypath }) { return named }
        // Those of which nothing is said belong together where there is one on each side.
        let free = back.filter { $0.inverseKeyPath == nil && $0 !== one }, here = relationships.filter { mine in
            mine.inverseKeyPath == nil && mine.destination == other.type && !back.contains { $0.inverseKeyPath == mine.keypath }
        }
        return free.count == 1 && here.count == 1 ? free[0] : nil
    }
}
