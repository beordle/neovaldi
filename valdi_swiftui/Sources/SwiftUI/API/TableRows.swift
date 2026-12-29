import Foundation

@MainActor @preconcurrency public protocol TableRowContent<TableRowValue> {
    associatedtype TableRowValue: Identifiable = Self.TableRowBody.TableRowValue
    associatedtype TableRowBody: TableRowContent
    var tableRowBody: TableRowBody { get }
    /// The rows of the list that shows them.
    func _rows(_ columns: _TableColumns<TableRowValue>) -> AnyView
}
extension TableRowContent where TableRowBody.TableRowValue == TableRowValue { public func _rows(_ columns: _TableColumns<TableRowValue>) -> AnyView { AnyView(PartView(part: self) { $0.tableRowBody._rows(columns) }) } }
extension TableRowContent where TableRowBody == Never { public var tableRowBody: Never { fatalError() } }
extension Never: TableRowContent {
    public typealias TableRowBody = Never
    public func _rows(_ columns: _TableColumns<Never>) -> AnyView { fatalError() }
}
public struct TableRow<Value: Identifiable>: TableRowContent {
    public typealias TableRowValue = Value
    public typealias TableRowBody = Never
    nonisolated(unsafe) private let value: Value
    nonisolated public init(_ value: Value) { self.value = value }
    public func _rows(_ columns: _TableColumns<Value>) -> AnyView { AnyView(TableRowView(value: value, columns: columns).tag(value.id)) }
}
public struct TableForEachContent<Data: RandomAccessCollection>: TableRowContent where Data.Element: Identifiable {
    public typealias TableRowValue = Data.Element
    public typealias TableRowBody = Never
    nonisolated(unsafe) private let data: Data
    nonisolated init(_ data: Data) { self.data = data }
    public func _rows(_ columns: _TableColumns<Data.Element>) -> AnyView { AnyView(ForEach(data) { TableRowView(value: $0, columns: columns) }) }
}
/// Rows that others can be uncovered below.
public struct TableOutlineGroupContent<Data: RandomAccessCollection>: TableRowContent where Data.Element: Identifiable {
    public typealias TableRowValue = Data.Element
    public typealias TableRowBody = Never
    nonisolated(unsafe) private let data: Data, children: KeyPath<Data.Element, Data?>
    nonisolated init(_ data: Data, _ children: KeyPath<Data.Element, Data?>) { (self.data, self.children) = (data, children) }
    public func _rows(_ columns: _TableColumns<Data.Element>) -> AnyView { AnyView(OutlineGroup(data, children: children) { TableRowView(value: $0, columns: columns) }) }
}
public struct EmptyTableRowContent<Value: Identifiable>: TableRowContent {
    public typealias TableRowValue = Value
    public typealias TableRowBody = Never
    nonisolated init() {}
    public func _rows(_ columns: _TableColumns<Value>) -> AnyView { AnyView(EmptyView()) }
}
public struct DisclosureTableRow<Label: TableRowContent, Content: TableRowContent>: TableRowContent where Label.TableRowValue == Content.TableRowValue {
    public typealias TableRowValue = Label.TableRowValue
    public typealias TableRowBody = Never
    nonisolated(unsafe) private let label: Label, content: () -> Content
    private let isExpanded: Binding<Bool>?
    nonisolated public init<Value>(_ value: Value, isExpanded: Binding<Bool>? = nil, @TableRowBuilder<Value> content: @escaping () -> Content) where Label == TableRow<Value>, Value == Content.TableRowValue {
        (label, self.isExpanded, self.content) = (TableRow(value), isExpanded, content)
    }
    public func _rows(_ columns: _TableColumns<Label.TableRowValue>) -> AnyView {
        func rows() -> AnyView { content()._rows(columns) }
        return if let isExpanded { AnyView(DisclosureGroup(isExpanded: isExpanded, content: rows) { label._rows(columns) }) } else { AnyView(DisclosureGroup(content: rows) { label._rows(columns) }) }
    }
}

// MARK: Rows of other content

extension Group: TableRowContent where Content: TableRowContent {
    public typealias TableRowBody = Never
    public func _rows(_ columns: _TableColumns<Content.TableRowValue>) -> AnyView { content._rows(columns) }
    nonisolated public init<R>(@TableRowBuilder<R> content: () -> Content) where R == Content.TableRowValue { self.init(content: content()) }
}
extension ForEach: TableRowContent where Content: TableRowContent {
    public typealias TableRowValue = Content.TableRowValue
    public typealias TableRowBody = Never
    public func _rows(_ columns: _TableColumns<Content.TableRowValue>) -> AnyView {
        AnyView(ForEach<Data, ID, AnyView>(data: data, content: { content($0)._rows(columns) }, id: id)._editing(delete: delete, move: move))
    }
    nonisolated public init<V>(_ data: Data, @TableRowBuilder<V> content: @escaping (Data.Element) -> Content) where ID == Data.Element.ID, V == Content.TableRowValue, Data.Element: Identifiable { self.init(data: data, content: content) { $0.id } }
    nonisolated public init<V>(_ data: Data, id: KeyPath<Data.Element, ID>, @TableRowBuilder<V> content: @escaping (Data.Element) -> Content) where V == Content.TableRowValue { self.init(data: data, content: content) { $0[keyPath: id] } }
    nonisolated public init<V>(_ data: Range<Int>, @TableRowBuilder<V> content: @escaping (Int) -> Content) where Data == Range<Int>, ID == Int, V == Content.TableRowValue { self.init(data: data, content: content) { $0 } }
    nonisolated public init(_ data: Data) where ID == Data.Element.ID, Content == TableRow<Data.Element>, Data.Element: Identifiable { self.init(data: data, content: { TableRow($0) }) { $0.id } }
}
public struct TableHeaderRowContent<Value: Identifiable, Content: View>: TableRowContent {
    public typealias TableRowValue = Value
    public typealias TableRowBody = Never
    nonisolated(unsafe) let content: Content
    nonisolated init(_ content: Content) { self.content = content }
    public func _rows(_ columns: _TableColumns<Value>) -> AnyView { AnyView(content) }
}
extension Section: TableRowContent where Parent: TableRowContent, Content: TableRowContent, Footer: TableRowContent, Parent.TableRowValue == Content.TableRowValue, Parent.TableRowValue == Footer.TableRowValue {
    public typealias TableRowValue = Content.TableRowValue
    public typealias TableRowBody = Never
    public func _rows(_ columns: _TableColumns<Content.TableRowValue>) -> AnyView {
        AnyView(Section<AnyView, AnyView, EmptyView>(content: { content._rows(columns) }, header: { header._rows(columns) }))
    }
}
extension Section {
    nonisolated public init<V, H: View>(@TableRowBuilder<V> content: () -> Content, @ViewBuilder header: () -> H) where Parent == TableHeaderRowContent<V, H>, Footer == EmptyTableRowContent<V>, V == Content.TableRowValue, Content: TableRowContent {
        self.init(parts: TableHeaderRowContent(header()), content(), EmptyTableRowContent())
    }
    nonisolated public init<V>(_ titleKey: LocalizedStringKey, @TableRowBuilder<V> content: () -> Content) where Parent == TableHeaderRowContent<V, Text>, Footer == EmptyTableRowContent<V>, V == Content.TableRowValue, Content: TableRowContent {
        self.init(parts: TableHeaderRowContent(Text(titleKey)), content(), EmptyTableRowContent())
    }
    @_disfavoredOverload
    nonisolated public init<V, S: StringProtocol>(_ title: S, @TableRowBuilder<V> content: () -> Content) where Parent == TableHeaderRowContent<V, Text>, Footer == EmptyTableRowContent<V>, V == Content.TableRowValue, Content: TableRowContent {
        self.init(parts: TableHeaderRowContent(Text(title)), content(), EmptyTableRowContent())
    }
    nonisolated public init<V>(@TableRowBuilder<V> content: () -> Content) where Parent == EmptyTableRowContent<V>, Footer == EmptyTableRowContent<V>, V == Content.TableRowValue, Content: TableRowContent {
        self.init(parts: EmptyTableRowContent(), content(), EmptyTableRowContent())
    }
}
extension Optional: TableRowContent where Wrapped: TableRowContent {
    public typealias TableRowBody = Never
    public func _rows(_ columns: _TableColumns<Wrapped.TableRowValue>) -> AnyView { self?._rows(columns) ?? AnyView(EmptyView()) }
}
extension _ConditionalContent: TableRowContent where TrueContent: TableRowContent, FalseContent: TableRowContent, TrueContent.TableRowValue == FalseContent.TableRowValue {
    public typealias TableRowBody = Never
    public func _rows(_ columns: _TableColumns<TrueContent.TableRowValue>) -> AnyView { switch storage { case .yes(let content): content._rows(columns); case .no(let content): content._rows(columns) } }
}
private struct ChangedRow<Base: TableRowContent, Changed: View>: TableRowContent {
    typealias TableRowValue = Base.TableRowValue
    typealias TableRowBody = Never
    let base: Base
    let change: (AnyView) -> Changed
    func _rows(_ columns: _TableColumns<Base.TableRowValue>) -> AnyView { AnyView(change(base._rows(columns))) }
}
extension TableRowContent {
    public func contextMenu<M: View>(@ViewBuilder menuItems: @escaping () -> M) -> some TableRowContent<TableRowValue> { ChangedRow(base: self) { $0.contextMenu(menuItems: menuItems) } }
    public func selectionDisabled(_ isDisabled: Bool = true) -> some TableRowContent<TableRowValue> { ChangedRow(base: self) { $0.selectionDisabled(isDisabled) } }
}
public protocol DynamicTableRowContent: TableRowContent {
    associatedtype Data: Collection
    var data: Data { get }
}
extension ForEach: DynamicTableRowContent where Content: TableRowContent {}
