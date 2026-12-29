import Foundation

/// Rows that scroll, and of which the user can choose.
public struct List<SelectionValue: Hashable, Content: View>: View {
    nonisolated(unsafe) let content: Content
    let selection: ListSelection?
    nonisolated init(_ selection: ListSelection?, _ content: Content) { (self.selection, self.content) = (selection, content) }
    @Environment(\.columnLink) private var column
    @Environment(\.editMode) private var editMode
    public var body: some View {
        // Its rows are drawn by these, after the views were made: it has to be known here that they matter.
        let _ = (editMode?.wrappedValue, selection?.all())
        var selection = selection
        if let column {
            // A choice in a column shows in the next one; back at the column of a phone, nothing is chosen.
            let choose = selection?.choose
            selection?.choose = { value in choose?(value); if value != nil { column.go() } }
        }
        let single = selection?.isMultiple == false ? selection?.all().first : nil
        return GroupedRows(content: content).modifier(EnvironmentModifier(value: selection) { values, selection in
            values.listSelection = selection
            if let choose = selection?.choose { values.columnLink?.choose = { choose($0) } }
        }).onChange(of: column?.isOpen ?? false) { _, isOpen in if !isOpen, column?.isCompact == true { self.selection?.choose?(nil) } }
            // Also what the app chooses shows in the next column, which a phone has to go to.
            .onChange(of: single) { _, chosen in if chosen != nil, let column, column.isCompact, !column.isOpen { column.go() } }
            .onAppear { if single != nil, let column, column.isCompact, column.opensAtStart, !column.isOpen { column.go() } }
    }
}

/// What of a list is chosen, and how it changes.
struct ListSelection {
    let isMultiple: Bool
    let contains: (AnyHashable) -> Bool
    let all: () -> [AnyHashable]
    /// Chooses the one row, or for several puts a row into the choice or takes it out. Nothing takes back the choice of the one row.
    var choose: ((AnyHashable?) -> Void)?

    nonisolated init?<Value: Hashable>(one binding: Binding<Value?>?) {
        guard let binding else { return nil }
        isMultiple = false
        contains = { binding.wrappedValue.map { AnyHashable($0) } == $0 }
        all = { binding.wrappedValue.map { [AnyHashable($0)] } ?? [] }
        choose = { value in
            if let value { if let value = value.base as? Value { binding.wrappedValue = value } } else if binding.wrappedValue != nil { binding.wrappedValue = nil }
        }
    }
    nonisolated init?<Value: Hashable>(several binding: Binding<Set<Value>>?) {
        guard let binding else { return nil }
        isMultiple = true
        contains = { ($0.base as? Value).map { binding.wrappedValue.contains($0) } ?? false }
        all = { binding.wrappedValue.map { AnyHashable($0) } }
        choose = { value in
            guard let value = value?.base as? Value else { return }
            if binding.wrappedValue.remove(value) == nil { binding.wrappedValue.insert(value) }
        }
    }
}
private enum ListSelectionKey: EnvironmentKey { static var defaultValue: ListSelection? { nil } }
extension EnvironmentValues { var listSelection: ListSelection? { get { self[ListSelectionKey.self] } set { self[ListSelectionKey.self] = newValue } } }

extension List {
    nonisolated public init(selection: Binding<SelectionValue?>?, @ViewBuilder content: () -> Content) { self.init(ListSelection(one: selection), content()) }
    nonisolated public init(selection: Binding<Set<SelectionValue>>?, @ViewBuilder content: () -> Content) { self.init(ListSelection(several: selection), content()) }

    // MARK: Of a collection
    nonisolated public init<Data: RandomAccessCollection, Row: View>(_ data: Data, selection: Binding<SelectionValue?>?, @ViewBuilder rowContent: @escaping (Data.Element) -> Row)
    where Data.Element: Identifiable, Content == ForEach<Data, Data.Element.ID, Row> { self.init(ListSelection(one: selection), ForEach(data, content: rowContent)) }
    nonisolated public init<Data: RandomAccessCollection, Row: View>(_ data: Data, selection: Binding<Set<SelectionValue>>?, @ViewBuilder rowContent: @escaping (Data.Element) -> Row)
    where Data.Element: Identifiable, Content == ForEach<Data, Data.Element.ID, Row> { self.init(ListSelection(several: selection), ForEach(data, content: rowContent)) }
    nonisolated public init<Data: RandomAccessCollection, ID: Hashable, Row: View>(_ data: Data, id: KeyPath<Data.Element, ID>, selection: Binding<SelectionValue?>?, @ViewBuilder rowContent: @escaping (Data.Element) -> Row)
    where Content == ForEach<Data, ID, Row> { self.init(ListSelection(one: selection), ForEach(data, id: id, content: rowContent)) }
    nonisolated public init<Data: RandomAccessCollection, ID: Hashable, Row: View>(_ data: Data, id: KeyPath<Data.Element, ID>, selection: Binding<Set<SelectionValue>>?, @ViewBuilder rowContent: @escaping (Data.Element) -> Row)
    where Content == ForEach<Data, ID, Row> { self.init(ListSelection(several: selection), ForEach(data, id: id, content: rowContent)) }
    nonisolated public init<Row: View>(_ data: Range<Int>, selection: Binding<SelectionValue?>?, @ViewBuilder rowContent: @escaping (Int) -> Row) where Content == ForEach<Range<Int>, Int, Row> {
        self.init(ListSelection(one: selection), ForEach(data, content: rowContent))
    }
    nonisolated public init<Row: View>(_ data: Range<Int>, selection: Binding<Set<SelectionValue>>?, @ViewBuilder rowContent: @escaping (Int) -> Row) where Content == ForEach<Range<Int>, Int, Row> {
        self.init(ListSelection(several: selection), ForEach(data, content: rowContent))
    }

    // MARK: Of a collection that the rows can change
    nonisolated public init<Data: MutableCollection & RandomAccessCollection, Row: View>(_ data: Binding<Data>, selection: Binding<SelectionValue?>?, @ViewBuilder rowContent: @escaping (Binding<Data.Element>) -> Row)
    where Content == ForEach<LazyMapSequence<Data.Indices, (Data.Index, Data.Element.ID)>, Data.Element.ID, Row>, Data.Element: Identifiable, Data.Index: Hashable, Data.Indices: RandomAccessCollection {
        self.init(ListSelection(one: selection), ForEach(data, content: rowContent))
    }
    nonisolated public init<Data: MutableCollection & RandomAccessCollection, Row: View>(_ data: Binding<Data>, selection: Binding<Set<SelectionValue>>?, @ViewBuilder rowContent: @escaping (Binding<Data.Element>) -> Row)
    where Content == ForEach<LazyMapSequence<Data.Indices, (Data.Index, Data.Element.ID)>, Data.Element.ID, Row>, Data.Element: Identifiable, Data.Index: Hashable, Data.Indices: RandomAccessCollection {
        self.init(ListSelection(several: selection), ForEach(data, content: rowContent))
    }
    nonisolated public init<Data: MutableCollection & RandomAccessCollection, ID: Hashable, Row: View>(_ data: Binding<Data>, id: KeyPath<Data.Element, ID>, selection: Binding<SelectionValue?>?,
                                                                                                       @ViewBuilder rowContent: @escaping (Binding<Data.Element>) -> Row)
    where Content == ForEach<LazyMapSequence<Data.Indices, (Data.Index, ID)>, ID, Row>, Data.Index: Hashable, Data.Indices: RandomAccessCollection { self.init(ListSelection(one: selection), ForEach(data, id: id, content: rowContent)) }
    nonisolated public init<Data: MutableCollection & RandomAccessCollection, ID: Hashable, Row: View>(_ data: Binding<Data>, id: KeyPath<Data.Element, ID>, selection: Binding<Set<SelectionValue>>?,
                                                                                                       @ViewBuilder rowContent: @escaping (Binding<Data.Element>) -> Row)
    where Content == ForEach<LazyMapSequence<Data.Indices, (Data.Index, ID)>, ID, Row>, Data.Index: Hashable, Data.Indices: RandomAccessCollection { self.init(ListSelection(several: selection), ForEach(data, id: id, content: rowContent)) }
    nonisolated public init<Data: MutableCollection & RandomAccessCollection, Row: View>(_ data: Binding<Data>, editActions: EditActions<Data>, selection: Binding<SelectionValue?>?,
                                                                                         @ViewBuilder rowContent: @escaping (Binding<Data.Element>) -> Row)
    where Content == ForEach<IndexedIdentifierCollection<Data, Data.Element.ID>, Data.Element.ID, EditableCollectionContent<Row, Data>>, Data.Element: Identifiable, Data.Index: Hashable {
        self.init(ListSelection(one: selection), ForEach(data, editActions: editActions, content: rowContent))
    }
    nonisolated public init<Data: MutableCollection & RandomAccessCollection, Row: View>(_ data: Binding<Data>, editActions: EditActions<Data>, selection: Binding<Set<SelectionValue>>?,
                                                                                         @ViewBuilder rowContent: @escaping (Binding<Data.Element>) -> Row)
    where Content == ForEach<IndexedIdentifierCollection<Data, Data.Element.ID>, Data.Element.ID, EditableCollectionContent<Row, Data>>, Data.Element: Identifiable, Data.Index: Hashable {
        self.init(ListSelection(several: selection), ForEach(data, editActions: editActions, content: rowContent))
    }

    // MARK: Of a tree
    nonisolated public init<Data: RandomAccessCollection, Row: View>(_ data: Data, children: KeyPath<Data.Element, Data?>, selection: Binding<SelectionValue?>?, @ViewBuilder rowContent: @escaping (Data.Element) -> Row)
    where Content == OutlineGroup<Data, Data.Element.ID, Row, Row, DisclosureGroup<Row, OutlineSubgroupChildren>>, Data.Element: Identifiable { self.init(ListSelection(one: selection), OutlineGroup(data, children: children, content: rowContent)) }
    nonisolated public init<Data: RandomAccessCollection, Row: View>(_ data: Data, children: KeyPath<Data.Element, Data?>, selection: Binding<Set<SelectionValue>>?, @ViewBuilder rowContent: @escaping (Data.Element) -> Row)
    where Content == OutlineGroup<Data, Data.Element.ID, Row, Row, DisclosureGroup<Row, OutlineSubgroupChildren>>, Data.Element: Identifiable { self.init(ListSelection(several: selection), OutlineGroup(data, children: children, content: rowContent)) }
    nonisolated public init<Data: RandomAccessCollection, ID: Hashable, Row: View>(_ data: Data, id: KeyPath<Data.Element, ID>, children: KeyPath<Data.Element, Data?>, selection: Binding<SelectionValue?>?,
                                                                                   @ViewBuilder rowContent: @escaping (Data.Element) -> Row)
    where Content == OutlineGroup<Data, ID, Row, Row, DisclosureGroup<Row, OutlineSubgroupChildren>> { self.init(ListSelection(one: selection), OutlineGroup(data, id: id, children: children, content: rowContent)) }
    nonisolated public init<Data: RandomAccessCollection, ID: Hashable, Row: View>(_ data: Data, id: KeyPath<Data.Element, ID>, children: KeyPath<Data.Element, Data?>, selection: Binding<Set<SelectionValue>>?,
                                                                                   @ViewBuilder rowContent: @escaping (Data.Element) -> Row)
    where Content == OutlineGroup<Data, ID, Row, Row, DisclosureGroup<Row, OutlineSubgroupChildren>> { self.init(ListSelection(several: selection), OutlineGroup(data, id: id, children: children, content: rowContent)) }
}
extension List where SelectionValue == Never {
    nonisolated public init(@ViewBuilder content: () -> Content) { self.init(nil, content()) }
    nonisolated public init<Data: RandomAccessCollection, Row: View>(_ data: Data, @ViewBuilder rowContent: @escaping (Data.Element) -> Row)
    where Data.Element: Identifiable, Content == ForEach<Data, Data.Element.ID, Row> { self.init(nil, ForEach(data, content: rowContent)) }
    nonisolated public init<Data: RandomAccessCollection, ID: Hashable, Row: View>(_ data: Data, id: KeyPath<Data.Element, ID>, @ViewBuilder rowContent: @escaping (Data.Element) -> Row)
    where Content == ForEach<Data, ID, Row> { self.init(nil, ForEach(data, id: id, content: rowContent)) }
    nonisolated public init<Row: View>(_ data: Range<Int>, @ViewBuilder rowContent: @escaping (Int) -> Row) where Content == ForEach<Range<Int>, Int, Row> { self.init(nil, ForEach(data, content: rowContent)) }
    nonisolated public init<Data: MutableCollection & RandomAccessCollection, Row: View>(_ data: Binding<Data>, @ViewBuilder rowContent: @escaping (Binding<Data.Element>) -> Row)
    where Content == ForEach<LazyMapSequence<Data.Indices, (Data.Index, Data.Element.ID)>, Data.Element.ID, Row>, Data.Element: Identifiable, Data.Index: Hashable, Data.Indices: RandomAccessCollection {
        self.init(nil, ForEach(data, content: rowContent))
    }
    nonisolated public init<Data: MutableCollection & RandomAccessCollection, ID: Hashable, Row: View>(_ data: Binding<Data>, id: KeyPath<Data.Element, ID>, @ViewBuilder rowContent: @escaping (Binding<Data.Element>) -> Row)
    where Content == ForEach<LazyMapSequence<Data.Indices, (Data.Index, ID)>, ID, Row>, Data.Index: Hashable, Data.Indices: RandomAccessCollection { self.init(nil, ForEach(data, id: id, content: rowContent)) }
    nonisolated public init<Data: MutableCollection & RandomAccessCollection, Row: View>(_ data: Binding<Data>, editActions: EditActions<Data>, @ViewBuilder rowContent: @escaping (Binding<Data.Element>) -> Row)
    where Content == ForEach<IndexedIdentifierCollection<Data, Data.Element.ID>, Data.Element.ID, EditableCollectionContent<Row, Data>>, Data.Element: Identifiable, Data.Index: Hashable {
        self.init(nil, ForEach(data, editActions: editActions, content: rowContent))
    }
    nonisolated public init<Data: MutableCollection & RandomAccessCollection, ID: Hashable, Row: View>(_ data: Binding<Data>, id: KeyPath<Data.Element, ID>, editActions: EditActions<Data>,
                                                                                                       @ViewBuilder rowContent: @escaping (Binding<Data.Element>) -> Row)
    where Content == ForEach<IndexedIdentifierCollection<Data, ID>, ID, EditableCollectionContent<Row, Data>>, Data.Index: Hashable { self.init(nil, ForEach(data, id: id, editActions: editActions, content: rowContent)) }
    nonisolated public init<Data: RandomAccessCollection, Row: View>(_ data: Data, children: KeyPath<Data.Element, Data?>, @ViewBuilder rowContent: @escaping (Data.Element) -> Row)
    where Content == OutlineGroup<Data, Data.Element.ID, Row, Row, DisclosureGroup<Row, OutlineSubgroupChildren>>, Data.Element: Identifiable { self.init(nil, OutlineGroup(data, children: children, content: rowContent)) }
    nonisolated public init<Data: RandomAccessCollection, ID: Hashable, Row: View>(_ data: Data, id: KeyPath<Data.Element, ID>, children: KeyPath<Data.Element, Data?>, @ViewBuilder rowContent: @escaping (Data.Element) -> Row)
    where Content == OutlineGroup<Data, ID, Row, Row, DisclosureGroup<Row, OutlineSubgroupChildren>> { self.init(nil, OutlineGroup(data, id: id, children: children, content: rowContent)) }
}

// MARK: Editing

public enum EditMode: Hashable, Sendable {
    case inactive, transient, active
    public var isEditing: Bool { self != .inactive }
}
private enum EditModeKey: EnvironmentKey { static var defaultValue: Binding<EditMode>? { nil } }
private enum EditScopeKey: EnvironmentKey { static var defaultValue: Binding<EditMode>? { nil } }
extension EnvironmentValues {
    /// That of the page, unless the app gives another.
    public var editMode: Binding<EditMode>? { get { self[EditModeKey.self] ?? self[EditScopeKey.self] } set { self[EditModeKey.self] = newValue } }
    fileprivate var editScope: Binding<EditMode>? { get { self[EditScopeKey.self] } set { self[EditScopeKey.self] = newValue } }
}
/// What the views of a window, of a page or of what is presented share: the lists and the buttons in the bars the editing, and what lies over a page what is searched for on it.
struct PageScope: ViewModifier {
    @State private var mode = EditMode.inactive
    @State private var search = ""
    func body(content: Content) -> some View { content.modifier(EnvironmentModifier(value: ($mode, $search)) { ($0.editScope, $0.searchScope) = $1 }) }
}
/// Begins and ends the editing of the lists around it.
public struct EditButton: View {
    nonisolated public init() {}
    @Environment(\.editMode) private var mode
    @Environment(\.locale) private var locale
    public var body: some View {
        let isEditing = mode?.wrappedValue.isEditing == true, isChinese = locale.identifier.hasPrefix("zh")
        Button(isEditing ? (isChinese ? "完成" : "Done") : isChinese ? "编辑" : "Edit") { withAnimation(.snappy(duration: 0.3)) { mode?.wrappedValue = isEditing ? .inactive : .active } }.disabled(mode == nil)
    }
}

public struct EditActions<Data>: OptionSet, Sendable {
    public let rawValue: Int
    public init(rawValue: Int) { self.rawValue = rawValue }
    public static var move: EditActions<Data> { EditActions(rawValue: 1) }
    public static var delete: EditActions<Data> { EditActions(rawValue: 2) }
    public static var all: EditActions<Data> { [move, delete] }
}
/// The elements of a collection as their indices and identities.
public struct IndexedIdentifierCollection<Base: Collection, ID: Hashable>: Collection {
    public struct Element { let index: Base.Index; let id: ID }
    public typealias Index = Base.Index
    let base: Base
    let id: (Base.Element) -> ID
    public var startIndex: Base.Index { base.startIndex }
    public var endIndex: Base.Index { base.endIndex }
    public func index(after i: Base.Index) -> Base.Index { base.index(after: i) }
    public subscript(position: Base.Index) -> Element { Element(index: position, id: id(base[position])) }
}
extension IndexedIdentifierCollection: BidirectionalCollection where Base: BidirectionalCollection { public func index(before i: Base.Index) -> Base.Index { base.index(before: i) } }
extension IndexedIdentifierCollection: RandomAccessCollection where Base: RandomAccessCollection {
    public func index(_ i: Base.Index, offsetBy distance: Int) -> Base.Index { base.index(i, offsetBy: distance) }
    public func distance(from start: Base.Index, to end: Base.Index) -> Int { base.distance(from: start, to: end) }
}
public struct EditableCollectionContent<Content, Data> { let content: Content }
extension EditableCollectionContent: View where Content: View { public var body: some View { content } }

extension ForEach where Content: View {
    nonisolated public init<C: MutableCollection & RandomAccessCollection, R: View>(_ data: Binding<C>, editActions: EditActions<C>, @ViewBuilder content: @escaping (Binding<C.Element>) -> R)
    where Data == IndexedIdentifierCollection<C, ID>, ID == C.Element.ID, Content == EditableCollectionContent<R, C>, C.Element: Identifiable, C.Index: Hashable { self.init(data, id: \.id, editActions: editActions, content: content) }
    nonisolated public init<C: MutableCollection & RandomAccessCollection, R: View>(_ data: Binding<C>, id: KeyPath<C.Element, ID>, editActions: EditActions<C>, @ViewBuilder content: @escaping (Binding<C.Element>) -> R)
    where Data == IndexedIdentifierCollection<C, ID>, Content == EditableCollectionContent<R, C>, C.Index: Hashable {
        self.init(data: IndexedIdentifierCollection(base: data.wrappedValue) { $0[keyPath: id] }, content: { EditableCollectionContent(content: content(data[$0.index])) }) { $0.id }
        // Only a collection that can also be made shorter can be deleted from; one that is just mutable can be put into another order.
        if editActions.contains(.delete), let remove = Self.removal(data) { delete = remove }
        if editActions.contains(.move) {
            move = { source, destination in
                var elements = Array(data.wrappedValue), values = data.wrappedValue
                elements.move(fromOffsets: source, toOffset: destination)
                for (index, element) in zip(values.indices, elements) { values[index] = element }
                data.wrappedValue = values
            }
        }
    }
    nonisolated private static func removal<C: Collection>(_ data: Binding<C>) -> ((IndexSet) -> Void)? {
        func remove<R: RangeReplaceableCollection>(_ type: R.Type) -> ((IndexSet) -> Void)? {
            { offsets in
                guard let values = data.wrappedValue as? R else { return }
                if let left = R(values.enumerated().filter { !offsets.contains($0.offset) }.map(\.element)) as? C { data.wrappedValue = left }
            }
        }
        return (C.self as? any RangeReplaceableCollection.Type).flatMap { remove($0) }
    }
}

// MARK: Trees

/// The rows below a row that opens.
public struct OutlineSubgroupChildren: View { let view: AnyView; public var body: some View { view } }
/// A tree: a row with children opens them below it.
public struct OutlineGroup<Data: RandomAccessCollection, ID: Hashable, Parent, Leaf, Subgroup> {
    let rows: AnyView
}
extension OutlineGroup: View where Parent: View, Leaf: View, Subgroup: View { public var body: some View { rows } }
extension OutlineGroup where Parent: View, Parent == Leaf, Subgroup == DisclosureGroup<Parent, OutlineSubgroupChildren> {
    nonisolated public init<DataElement: Identifiable>(_ data: Data, children: KeyPath<DataElement, Data?>, @ViewBuilder content: @escaping (DataElement) -> Leaf) where ID == DataElement.ID, DataElement == Data.Element {
        self.init(data, id: \.id, children: children, content: content)
    }
    nonisolated public init<DataElement>(_ data: Data, id: KeyPath<DataElement, ID>, children: KeyPath<DataElement, Data?>, @ViewBuilder content: @escaping (DataElement) -> Leaf) where DataElement == Data.Element {
        rows = AnyView(ForEach(data, id: id) { element in Self.row(element, id, children, content) })
    }
    /// The tree below one element, that one first.
    nonisolated public init<DataElement: Identifiable>(_ root: DataElement, children: KeyPath<DataElement, Data?>, @ViewBuilder content: @escaping (DataElement) -> Leaf) where ID == DataElement.ID, DataElement == Data.Element {
        rows = AnyView(OutlineRow(element: root, id: \.id, children: children, content: content))
    }
    nonisolated public init<DataElement>(_ root: DataElement, id: KeyPath<DataElement, ID>, children: KeyPath<DataElement, Data?>, @ViewBuilder content: @escaping (DataElement) -> Leaf) where DataElement == Data.Element {
        rows = AnyView(OutlineRow(element: root, id: id, children: children, content: content))
    }
    nonisolated private static func row(_ element: Data.Element, _ id: KeyPath<Data.Element, ID>, _ children: KeyPath<Data.Element, Data?>, _ content: @escaping (Data.Element) -> Leaf) -> some View {
        OutlineRow(element: element, id: id, children: children, content: content)
    }
}
private struct OutlineRow<Data: RandomAccessCollection, ID: Hashable, Leaf: View>: View {
    nonisolated(unsafe) let element: Data.Element
    nonisolated(unsafe) let id: KeyPath<Data.Element, ID>
    nonisolated(unsafe) let children: KeyPath<Data.Element, Data?>
    nonisolated(unsafe) let content: (Data.Element) -> Leaf
    nonisolated init(element: Data.Element, id: KeyPath<Data.Element, ID>, children: KeyPath<Data.Element, Data?>, content: @escaping (Data.Element) -> Leaf) {
        (self.element, self.id, self.children, self.content) = (element, id, children, content)
    }
    var body: some View {
        if let inside = element[keyPath: children] {
            // Made when it opens: a tree may be deep.
            DisclosureGroup { OutlineSubgroupChildren(view: AnyView(ForEach(inside, id: id) { AnyView(OutlineRow(element: $0, id: id, children: children, content: content)) })) } label: { content(element) }
        } else { content(element) }
    }
}
