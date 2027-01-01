@_exported import Accessibility
@_exported import CoreTransferable
@_exported import Foundation
@_exported import FoundationAdditions
@_exported import Observation
@_exported import Spatial
@_exported import Symbols
@_exported import UIKit

@MainActor @preconcurrency public protocol View {
    associatedtype Body: View
    @ViewBuilder @MainActor @preconcurrency var body: Body { get }
    static func _makeNode(_ view: Self, _ context: _NodeContext) -> _TypedNode<Self>
}
extension View {
    public static func _makeNode(_ view: Self, _ context: _NodeContext) -> _TypedNode<Self> { CompositeNode(view, context) }
}
extension View where Body == Never {
    public var body: Never { fatalError("\(Self.self) has no body") }
}
extension Never: View {
    public var body: Never { fatalError() }
}

public struct EmptyView: View {
    nonisolated public init() {}
    public var body: Never { fatalError() }
    public static func _makeNode(_ view: Self, _ context: _NodeContext) -> _TypedNode<Self> { _TypedNode(view, context) }
}

extension Optional: View where Wrapped: View {
    public var body: Never { fatalError() }
    public static func _makeNode(_ view: Self, _ context: _NodeContext) -> _TypedNode<Self> {
        SlotsNode(view, context) { view in view.map { [(key: 0, view: $0)] } ?? [] }
    }
}

protocol ManyViews { var views: [any View] { get } }
public struct TupleView<T>: View, ManyViews {
    public nonisolated(unsafe) var value: T
    nonisolated(unsafe) let views: [any View]
    nonisolated init(_ value: T, _ views: [any View]) {
        self.value = value
        self.views = views
    }
    /// Of a tuple of views, or of one view.
    nonisolated public init(_ value: T) {
        let parts = value is any View ? [value] : Mirror(reflecting: value).children.map(\.value)
        self.init(value, parts.map {
            guard let view = $0 as? any View else { preconditionFailure("A TupleView holds views, and \(type(of: $0)) is none") }
            return view
        })
    }
    public var body: Never { fatalError() }
    public static func _makeNode(_ view: Self, _ context: _NodeContext) -> _TypedNode<Self> {
        SlotsNode(view, context, isChanging: false) { view in view.views.enumerated().map { (key: AnyHashable($0), view: $1) } }
    }
}

public struct _ConditionalContent<TrueContent, FalseContent> {
    enum Storage { case yes(TrueContent), no(FalseContent) }
    let storage: Storage
    nonisolated init(_ storage: Storage) { self.storage = storage }
}
extension _ConditionalContent: View where TrueContent: View, FalseContent: View {
    public var body: Never { fatalError() }
    public static func _makeNode(_ view: Self, _ context: _NodeContext) -> _TypedNode<Self> {
        SlotsNode(view, context) { view in
            switch view.storage {
            case .yes(let content): [(key: true, view: content)]
            case .no(let content): [(key: false, view: content)]
            }
        }
    }
}

public struct AnyView: View {
    nonisolated(unsafe) let view: any View
    nonisolated public init<V: View>(_ view: V) { self.view = view }
    nonisolated public init<V: View>(erasing view: V) { self.view = view }
    public var body: Never { fatalError() }
    public static func _makeNode(_ view: Self, _ context: _NodeContext) -> _TypedNode<Self> {
        SlotsNode(view, context) { [(key: 0, view: $0.view)] }
    }
}

public struct Group<Content> {
    package let content: Content
    package nonisolated init(content: Content) { self.content = content }
}
extension Group: View where Content: View {
    nonisolated public init(@ViewBuilder content: () -> Content) { self.content = content() }
    public var body: Content { content }
}

@resultBuilder public enum ViewBuilder {
    public static func buildExpression<Content: View>(_ content: Content) -> Content { content }
    public static func buildBlock() -> EmptyView { EmptyView() }
    public static func buildBlock<Content: View>(_ content: Content) -> Content { content }
    @_disfavoredOverload
    public static func buildBlock<each Content: View>(_ content: repeat each Content) -> TupleView<(repeat each Content)> {
        var views: [any View] = []
        repeat views.append(each content)
        return TupleView((repeat each content), views)
    }
    public static func buildIf<Content: View>(_ content: Content?) -> Content? { content }
    public static func buildEither<T: View, F: View>(first: T) -> _ConditionalContent<T, F> { _ConditionalContent(.yes(first)) }
    public static func buildEither<T: View, F: View>(second: F) -> _ConditionalContent<T, F> { _ConditionalContent(.no(second)) }
    public static func buildLimitedAvailability<Content: View>(_ content: Content) -> AnyView { AnyView(content) }
}

public typealias ContentBuilder = ViewBuilder

// MARK: ForEach

public struct ForEach<Data: RandomAccessCollection, ID: Hashable, Content> {
    public var data: Data
    public var content: (Data.Element) -> Content
    package let id: (Data.Element) -> ID
    /// What the user can do with the elements in a list.
    var delete: ((IndexSet) -> Void)?
    var move: ((IndexSet, Int) -> Void)?
    package nonisolated init(data: Data, content: @escaping (Data.Element) -> Content, id: @escaping (Data.Element) -> ID) { (self.data, self.content, self.id) = (data, content, id) }
}
extension ForEach: View where Content: View {
    nonisolated public init(_ data: Data, id: KeyPath<Data.Element, ID>, @ViewBuilder content: @escaping (Data.Element) -> Content) {
        self.data = data
        self.content = content
        self.id = { $0[keyPath: id] }
    }
    nonisolated public init(_ data: Data, @ViewBuilder content: @escaping (Data.Element) -> Content) where Data.Element: Identifiable, ID == Data.Element.ID {
        self.data = data
        self.content = content
        id = { $0.id }
    }
    nonisolated public init(_ data: Range<Int>, @ViewBuilder content: @escaping (Int) -> Content) where Data == Range<Int>, ID == Int {
        self.data = data
        self.content = content
        id = { $0 }
    }
    nonisolated public init<C: MutableCollection & RandomAccessCollection>(_ data: Binding<C>, @ViewBuilder content: @escaping (Binding<C.Element>) -> Content)
    where Data == LazyMapSequence<C.Indices, (C.Index, ID)>, C.Element: Identifiable, ID == C.Element.ID, C.Index: Hashable, C.Indices: RandomAccessCollection {
        let values = data.wrappedValue
        self.data = values.indices.lazy.map { ($0, values[$0].id) }
        self.content = { item in content(data[item.0]) }
        id = { $0.1 }
    }
    nonisolated public init<C: MutableCollection & RandomAccessCollection>(_ data: Binding<C>, id: KeyPath<C.Element, ID>, @ViewBuilder content: @escaping (Binding<C.Element>) -> Content)
    where Data == LazyMapSequence<C.Indices, (C.Index, ID)>, C.Index: Hashable, C.Indices: RandomAccessCollection {
        let values = data.wrappedValue
        self.init(data: values.indices.lazy.map { ($0, values[$0][keyPath: id]) }, content: { item in content(data[item.0]) }) { $0.1 }
    }
    public var body: Never { fatalError() }
    public static func _makeNode(_ view: Self, _ context: _NodeContext) -> _TypedNode<Self> {
        guard let source = view.data as? any PieceSource, !source.isResolved else { return SlotsNode(view, context, mayWait: true) { view in view.elements } }
        return PiecesNode(view, context) { ($0.data as! any PieceSource).base } result: { view, pieces in
            var resolved = ForEach(data: (view.data as! any PieceSource).resolved(pieces) as! Data, content: view.content, id: view.id)
            (resolved.delete, resolved.move) = (view.delete, view.move)
            return resolved
        }
    }
}

extension ForEach where Content: View {
    /// One view for each element, told apart by the elements' identities.
    var elements: [(key: AnyHashable, view: () -> any View)] {
        data.enumerated().map { index, element in
            let key = AnyHashable(id(element))
            return (key, { identified(key, element, index) })
        }
    }
    /// The view for one element, which is the `index`th.
    private func identified(_ key: AnyHashable, _ element: Data.Element, _ index: Int) -> IdentifiedContent<Content> {
        var content = IdentifiedContent(id: key, content: content(element))
        if delete != nil || move != nil {
            // The row that is meant, wherever it is by the time that it goes.
            let delete = delete.map { delete in { if let index = data.enumerated().first(where: { AnyHashable(id($0.element)) == key })?.offset { delete(IndexSet(integer: index)) } } }
            content.edit = RowEdit(index: index, delete: delete, move: move)
        }
        return content
    }
}

public protocol DynamicViewContent<Data>: View {
    associatedtype Data: Collection
    var data: Data { get }
    /// The same with what the user can do with its elements in a list.
    func _editing(delete: ((IndexSet) -> Void)?, move: ((IndexSet, Int) -> Void)?) -> Self
}
extension DynamicViewContent {
    public func _editing(delete: ((IndexSet) -> Void)?, move: ((IndexSet, Int) -> Void)?) -> Self { self }
    /// In a list, a swipe on a row uncovers a button to delete it, unless the row has actions of its own.
    nonisolated public func onDelete(perform action: ((IndexSet) -> Void)?) -> some DynamicViewContent { MainActor.assumeIsolated { UncheckedBox(_editing(delete: action, move: nil)) }.value }
    /// While a list is edited, its rows can be put into another order.
    nonisolated public func onMove(perform action: ((IndexSet, Int) -> Void)?) -> some DynamicViewContent { MainActor.assumeIsolated { UncheckedBox(_editing(delete: nil, move: action)) }.value }
}
extension ForEach: DynamicViewContent where Content: View {
    public func _editing(delete: ((IndexSet) -> Void)?, move: ((IndexSet, Int) -> Void)?) -> ForEach<Data, ID, Content> {
        var other = self
        other.delete = delete ?? other.delete
        other.move = move ?? other.move
        return other
    }
}

/// What a `ForEach` made for one element: its identity is its tag as well.
struct IdentifiedContent<Content: View>: View {
    let id: AnyHashable
    let content: Content
    var edit: RowEdit?
    var body: some View {
        if let edit { content.modifier(RowModifier(part: .edit(edit))).modifier(TagModifier(tag: id, isImplicit: true)) } else { content.modifier(TagModifier(tag: id, isImplicit: true)) }
    }
}

extension RangeReplaceableCollection where Self: MutableCollection, Index == Int {
    public mutating func remove(atOffsets offsets: IndexSet) {
        for offset in offsets.reversed() { remove(at: startIndex + offset) }
    }
    /// Moves elements in front of the one that is at `destination` before the move.
    public mutating func move(fromOffsets source: IndexSet, toOffset destination: Int) {
        let moved = source.map { self[startIndex + $0] }
        remove(atOffsets: source)
        insert(contentsOf: moved, at: startIndex + destination - source.count { $0 < destination })
    }
}
