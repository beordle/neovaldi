@_exported import Foundation
@_exported import Observation

/// What a model is known by, in its context, in the store, and in others that read the same store.
public struct PersistentIdentifier: Hashable, Comparable, Codable, Sendable, Identifiable {
    public struct ID: Hashable, Comparable, Codable, Sendable {
        let key: UInt64
        public static func < (a: Self, b: Self) -> Bool { a.key < b.key }
        public init(from decoder: any Decoder) throws { key = try decoder.singleValueContainer().decode(UInt64.self) }
        public func encode(to encoder: any Encoder) throws { var place = encoder.singleValueContainer(); try place.encode(key) }
        init(_ key: UInt64) { self.key = key }
    }
    public let id: ID
    /// The name of its kind.
    public let entityName: String
    /// The store that it is saved in, if it is.
    public internal(set) var storeIdentifier: String?

    init(_ key: UInt64, _ entityName: String, store: String?) { (id, self.entityName, storeIdentifier) = (ID(key), entityName, store) }
    static func new(_ entityName: String) -> Self { Self(.random(in: 1 ... .max), entityName, store: nil) }
    var key: UInt64 { id.key }
    // One that is saved is still the same.
    public static func == (a: Self, b: Self) -> Bool { a.id == b.id && a.entityName == b.entityName }
    public static func < (a: Self, b: Self) -> Bool { (a.entityName, a.id) < (b.entityName, b.id) }
    public func hash(into hasher: inout Hasher) { hasher.combine(id) }
}

/// A class whose objects a container keeps. `@Model` makes one.
public protocol PersistentModel: AnyObject, Observable, Hashable, Identifiable, _RelationshipValue {
    init(backingData: any BackingData<Self>)
    var persistentBackingData: any BackingData<Self> { get set }
    static var schemaMetadata: [Schema.PropertyMetadata] { get }
    /// Those who look at a variable of it.
    var _$observers: ObservationRegistrar { get }
}

/// Where the values of a model are.
public protocol BackingData<Model> {
    associatedtype Model: PersistentModel
    init(for modelType: Model.Type)
    var persistentModelID: PersistentIdentifier? { get set }
    func getValue<Value: Decodable>(forKey: KeyPath<Model, Value>) -> Value
    func getValue<Value: _RelationshipValue>(forKey: KeyPath<Model, Value>) -> Value
    func setValue<Value: Encodable>(forKey: KeyPath<Model, Value>, to newValue: Value)
    func setValue<Value: _RelationshipValue>(forKey: KeyPath<Model, Value>, to newValue: Value)
    var _record: _ModelRecord { get }
}
struct RecordData<Model: PersistentModel>: BackingData {
    let _record: _ModelRecord
    init(for modelType: Model.Type) { _record = _ModelRecord(ModelKind.of(modelType)) }
    init(_ record: _ModelRecord) { _record = record }
    var persistentModelID: PersistentIdentifier? { get { _record.id } set { if let newValue { _record.id = newValue } } }
    func getValue<Value: Decodable>(forKey: KeyPath<Model, Value>) -> Value { _record.value(forKey) }
    func getValue<Value: _RelationshipValue>(forKey: KeyPath<Model, Value>) -> Value { _record.related(forKey) }
    func setValue<Value: Encodable>(forKey: KeyPath<Model, Value>, to newValue: Value) { _record.set(_record.kind.name(of: forKey), newValue) }
    func setValue<Value: _RelationshipValue>(forKey: KeyPath<Model, Value>, to newValue: Value) { _record.relate(_record.kind.name(of: forKey), newValue._models) }
}

extension PersistentModel {
    public static func createBackingData() -> any BackingData<Self> { RecordData(for: Self.self) }
    var record: _ModelRecord {
        let record = persistentBackingData._record
        record.isBacking(self)
        return record
    }
    public var id: PersistentIdentifier { persistentModelID }
    public var persistentModelID: PersistentIdentifier { record.id }
    /// Nil for one that was inserted nowhere, or is deleted.
    public var modelContext: ModelContext? { record.context }
    /// Whether it is another than in the store.
    public var hasChanges: Bool { record.hasChanges }
    /// Whether it is deleted with the next save.
    public var isDeleted: Bool { record.state == .deleted }

    @_disfavoredOverload public func getValue<Value: Decodable>(forKey: KeyPath<Self, Value>) -> Value { record.value(forKey) }
    public func getValue<Value: _RelationshipValue>(forKey: KeyPath<Self, Value>) -> Value { record.related(forKey) }
    @_disfavoredOverload public func setValue<Value: Encodable>(forKey: KeyPath<Self, Value>, to newValue: Value) {
        let record = record
        record.set(record.kind.name(of: forKey), newValue)
    }
    public func setValue<Value: _RelationshipValue>(forKey: KeyPath<Self, Value>, to newValue: Value) {
        let record = record
        record.relate(record.kind.name(of: forKey), newValue._models)
    }

    public static func == (a: Self, b: Self) -> Bool { a === b || a.persistentModelID == b.persistentModelID }
    public func hash(into hasher: inout Hasher) { hasher.combine(persistentModelID) }
}
extension BackingData {
    @_disfavoredOverload public func getValue<Value: Decodable>(forKey: KeyPath<Model, Value>, _: Void = ()) -> Value { _record.value(forKey) }
}

/// The values of one model, whether the store has them already or not.
public final class _ModelRecord {
    enum State { case loose, inserted, saved, deleted, gone }
    let kind: ModelKind
    var id: PersistentIdentifier
    var state = State.loose
    weak var context: ModelContext?
    private var values: [String: Any] = [:]
    /// What it is related to: the models, or what they are known by as long as nobody asked for them.
    private enum Links { case models([any PersistentModel]), stored([UInt64]) }
    private var links: [String: Links] = [:]
    /// Those of its variables that are others than in the store.
    private(set) var changed: Set<String> = []
    var hasChanges: Bool { state == .inserted || state == .deleted || !changed.isEmpty }

    /// The object that has these values, and others that took them over from it.
    private struct Known { weak var model: (any PersistentModel)? }
    private var known: [Known] = []
    /// Keeps the object there while the context has something to do with it.
    private var held: (any PersistentModel)?
    var model: any PersistentModel {
        if let model = known.lazy.compactMap(\.model).first { return model }
        func make<M: PersistentModel>(_: M.Type) -> any PersistentModel { M(backingData: RecordData<M>(self)) }
        let model = make(kind.type)
        known = [Known(model: model)]
        return model
    }
    var hasModel: Bool { known.contains { $0.model != nil } }
    func hold(_ isHeld: Bool) { held = isHeld ? model : nil }

    init(_ kind: ModelKind) { (self.kind, id) = (kind, .new(kind.name)) }
    init(_ kind: ModelKind, _ key: UInt64, _ row: Row, in context: ModelContext, store: String) {
        (self.kind, id, self.context, state) = (kind, PersistentIdentifier(key, kind.name, store: store), context, .saved)
        read(row)
    }

    /// Relationships that were given while the object was not there yet. The other side hears of them once it is.
    private var early: [String] = []
    func isBacking(_ model: any PersistentModel) {
        guard known.isEmpty || !known.contains(where: { $0.model === model }) else { return }
        known.removeAll { $0.model == nil }
        known.append(Known(model: model))
        let names = early
        early = []
        for name in names { linkBack(name, from: [], to: currentModels(name) ?? []) }
    }

    // MARK: Values

    func value<Model, Value>(_ path: KeyPath<Model, Value>) -> Value {
        let name = kind.name(of: path)
        if let value = values[name] as? Value { return value }
        if let value = kind.attributesByName[name]?.defaultValue as? Value { return value }
        if let none = (Value.self as? any AnyOptional.Type)?.none as? Value { return none }
        preconditionFailure("\(kind.name).\(name) has no value")
    }
    func related<Model, Value: _RelationshipValue>(_ path: KeyPath<Model, Value>) -> Value {
        let name = kind.name(of: path)
        guard let value = Value._made(of: currentModels(name)) as? Value else { preconditionFailure("\(kind.name).\(name) refers to no model, and is not optional") }
        return value
    }
    func currentModels(_ name: String) -> [any PersistentModel]? {
        switch links[name] {
        case .models(let models): return models
        case .stored(let keys):
            guard let context, let other = kind.relationshipsByName[name]?.destinationKind else { return [] }
            let models = keys.compactMap { context.record(other, $0)?.model }
            links[name] = .models(models)
            return models
        case nil: return nil
        }
    }
    private func note(_ name: String) {
        guard let context, state == .saved || state == .inserted else { return }
        if kind.attributesByName[name]?.isEphemeral == true { return context.changedInPassing() }
        changed.insert(name)
        context.changed(self)
    }
    /// Has those look again who look at a variable by another object than the one that was changed, or that was changed by nobody's hand.
    private func tell(_ name: String, _ change: () -> Void) {
        func tell<M: PersistentModel>(_ model: M, _ change: () -> Void) {
            let path = kind.path(of: name)
            func open<Value>(_: Value.Type) { if let path = path as? KeyPath<M, Value> { model._$observers.withMutation(of: model, keyPath: path, change) } else { change() } }
            _openExistential(type(of: path).valueType, do: open)
        }
        guard let model = known.lazy.compactMap(\.model).first else { return change() }
        tell(model, change)
    }

    func set(_ name: String, _ value: Any) {
        let before = values[name]
        if let before = before as? any Equatable, state != .loose, Self.isSame(before, value) { return }
        values[name] = value
        note(name)
        if let context { context.registerUndo(self) { [before] record in record.tell(name) { record.undo(name, before) } } }
    }
    private func undo(_ name: String, _ value: Any?) { if let value { set(name, value) } else { values[name] = nil; note(name) } }
    private static func isSame<T: Equatable>(_ a: T, _ b: Any) -> Bool { (b as? T) == a }

    // MARK: Relationships

    func relate(_ name: String, _ models: [any PersistentModel]?) {
        let before = currentModels(name)
        // A model is there once.
        var seen: Set<ObjectIdentifier> = []
        let models = models?.filter { seen.insert(ObjectIdentifier($0)).inserted }
        links[name] = models.map { .models($0) }
        if known.isEmpty { early.append(name) } else { linkBack(name, from: before ?? [], to: models ?? []) }
        if (before == nil) != (models == nil) || !(before ?? []).elementsEqual(models ?? [], by: { $0 === $1 }) { note(name) }
        context?.registerUndo(self) { [before] record in record.tell(name) { record.relate(name, before) } }
    }
    private func linkBack(_ name: String, from before: [any PersistentModel], to now: [any PersistentModel]) {
        // What is related to a model that is kept is kept with it.
        if let context, state == .saved || state == .inserted { for model in now where model.record.state == .loose { context.insert(model) } } else if let context = now.lazy.compactMap({ $0.record.context }).first, state == .loose { context.insert(model) }
        guard let relationship = kind.relationshipsByName[name], let back = kind.inverse(of: relationship) else { return }
        for model in before where !now.contains(where: { $0 === model }) { model.record.unlink(back, self) }
        for model in now where !before.contains(where: { $0 === model }) { model.record.link(back, self) }
    }
    /// The other side of a relationship was given this model.
    private func link(_ relationship: Schema.Relationship, _ other: _ModelRecord) {
        let name = relationship.name, before = currentModels(name) ?? [], model = other.model
        guard !before.contains(where: { $0 === model }) else { return }
        tell(name) {
            if relationship.isToOneRelationship {
                links[name] = .models([model])
                // It leaves the one that it was with.
                if let old = before.first, let back = kind.inverse(of: relationship) { old.record.unlink(back, self) }
            } else { links[name] = .models(before + [model]) }
            note(name)
        }
    }
    private func unlink(_ relationship: Schema.Relationship, _ other: _ModelRecord) {
        let name = relationship.name
        guard let before = currentModels(name) else { return }
        let now = before.filter { $0.record !== other }
        guard now.count != before.count else { return }
        tell(name) {
            links[name] = relationship.isToOneRelationship ? nil : .models(now)
            note(name)
        }
    }
    /// It is about to go: those that it refers to forget it, or go with it.
    func letGo(deleting delete: (any PersistentModel) -> Void) {
        for relationship in kind.relationships {
            let others = currentModels(relationship.name) ?? []
            switch relationship.deleteRule {
            case .cascade: others.forEach(delete)
            case .nullify, .deny, .noAction: break
            }
            if relationship.deleteRule != .noAction, relationship.deleteRule != .deny, let back = kind.inverse(of: relationship) { for other in others where other.record.state != .deleted { other.record.unlink(back, self) } }
        }
    }
    /// The name of a relationship that keeps it from being deleted.
    var denial: String? {
        kind.relationships.first { $0.deleteRule == .deny && (currentModels($0.name) ?? []).contains { $0.record.state == .saved || $0.record.state == .inserted } }?.name
    }
    /// It is put back after it was deleted.
    func comeBack() {
        for relationship in kind.relationships { if let back = kind.inverse(of: relationship) { for other in currentModels(relationship.name) ?? [] where other.record.state != .deleted { other.record.link(back, self) } } }
    }

    // MARK: The store

    func read(_ row: Row) {
        for attribute in kind.attributes { if let value = row.values[attribute.name].flatMap({ StoredValue.read($0, as: attribute.valueType) }) { values[attribute.name] = value } else { values[attribute.name] = nil } }
        for relationship in kind.relationships { if case .links(let keys)? = row.values[relationship.name] { links[relationship.name] = .stored(keys) } else { links[relationship.name] = nil } }
        changed = []
    }
    /// The store has it otherwise than it was read; what was changed here stays.
    func merge(_ row: Row, over old: Row?, droppingChanges: Bool = false) {
        for property in kind.properties where droppingChanges || !changed.contains(property.name) {
            guard droppingChanges || row.values[property.name] != old?.values[property.name] else { continue }
            tell(property.name) {
                if let attribute = property as? Schema.Attribute { values[property.name] = row.values[property.name].flatMap { StoredValue.read($0, as: attribute.valueType) } } else if case .links(let keys)? = row.values[property.name] { links[property.name] = .stored(keys) } else { links[property.name] = nil }
            }
        }
        if droppingChanges { changed = [] }
    }
    func written(over old: Row?) throws -> Row {
        var row = old ?? Row()
        for attribute in kind.attributes where old == nil || changed.contains(attribute.name) {
            if attribute.isEphemeral { continue }
            guard let value = values[attribute.name] ?? attribute.defaultValue else {
                if !attribute.isOptional { throw CocoaError(CocoaError.Code(rawValue: 1570), userInfo: [NSLocalizedDescriptionKey: "\(kind.name).\(attribute.name) has no value"]) }
                continue
            }
            row.values[attribute.name] = try StoredValue(value, isOutside: attribute.isOutside)
        }
        for relationship in kind.relationships where old == nil || changed.contains(relationship.name) {
            let models = currentModels(relationship.name)
            let count = models?.count ?? 0
            if let most = relationship.maximumModelCount, most > 0, count > most { throw CocoaError(CocoaError.Code(rawValue: 1590), userInfo: [NSLocalizedDescriptionKey: "\(kind.name).\(relationship.name) refers to too many models"]) }
            if let least = relationship.minimumModelCount, count < least { throw CocoaError(CocoaError.Code(rawValue: 1580), userInfo: [NSLocalizedDescriptionKey: "\(kind.name).\(relationship.name) refers to too few models"]) }
            row.values[relationship.name] = models.map { .links($0.map(\.record.id.key)) }
        }
        return row
    }
    func wasSaved(in store: String) { (changed, id.storeIdentifier, state) = ([], store, .saved) }

    /// Another object takes the place of this one, which had the same unique value.
    func becomes(_ other: _ModelRecord) {
        for (name, value) in other.values { tell(name) { set(name, value) } }
        for relationship in kind.relationships { if let models = other.currentModels(relationship.name) { tell(relationship.name) { relate(relationship.name, models) } } }
        func take<M: PersistentModel>(_ model: M) { model.persistentBackingData = RecordData<M>(self) }
        for one in other.known { if let model = one.model { take(model); isBacking(model) } }
    }
    func part() { (links, context, held) = ([:], nil, nil) }
}
