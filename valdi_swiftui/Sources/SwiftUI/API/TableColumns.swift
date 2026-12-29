import Foundation

@MainActor @preconcurrency public protocol TableColumnContent<TableRowValue, TableColumnSortComparator> {
    associatedtype TableRowValue: Identifiable = Self.TableColumnBody.TableRowValue
    associatedtype TableColumnSortComparator: SortComparator = Self.TableColumnBody.TableColumnSortComparator
    associatedtype TableColumnBody: TableColumnContent
    var tableColumnBody: TableColumnBody { get }
    var _parts: [_TableColumnPart<TableRowValue>] { get }
}
extension TableColumnContent where TableColumnBody.TableRowValue == TableRowValue { public var _parts: [_TableColumnPart<TableRowValue>] { PartStorage.installed(self).tableColumnBody._parts } }
extension TableColumnContent where TableColumnBody == Never { public var tableColumnBody: Never { fatalError() } }
extension Never: TableColumnContent {
    public typealias TableRowValue = Never
    public typealias TableColumnSortComparator = Never
    public typealias TableColumnBody = Never
    public var _parts: [_TableColumnPart<Never>] { [] }
}
public struct TableColumn<RowValue: Identifiable, Sort: SortComparator, Content: View, Label: View>: TableColumnContent {
    public typealias TableRowValue = RowValue
    public typealias TableColumnSortComparator = Sort
    public typealias TableColumnBody = Never
    nonisolated(unsafe) private let label: Label, content: (RowValue) -> Content
    private let comparator: Sort?
    private var least: CGFloat?, ideal: CGFloat?, most: CGFloat?
    nonisolated fileprivate init(label: Label, comparator: Sort?, content: @escaping (RowValue) -> Content) { (self.label, self.comparator, self.content) = (label, comparator, content) }
    public var _parts: [_TableColumnPart<RowValue>] { [_TableColumnPart(label: AnyView(label), cell: { AnyView(content($0)) }, comparator: comparator, least: least, ideal: ideal, most: most)] }

    nonisolated public func width(_ width: CGFloat? = nil) -> TableColumn { self.width(min: width, max: width) }
    @_alwaysEmitIntoClient nonisolated public func width() -> TableColumn { width(nil) }
    /// The columns share the room that there is, each within its limits; one with an ideal width leaves what is over to those without.
    nonisolated public func width(min: CGFloat? = nil, ideal: CGFloat? = nil, max: CGFloat? = nil) -> TableColumn {
        var column = self
        (column.least, column.ideal, column.most) = (min, ideal, max)
        return column
    }
}

// MARK: Columns in no order

extension TableColumn where Sort == Never, Label == Text {
    nonisolated public init(_ titleKey: LocalizedStringKey, value: KeyPath<RowValue, String>) where Content == Text { self.init(label: Text(titleKey), comparator: nil) { Text(verbatim: $0[keyPath: value]) } }
    nonisolated public init(_ titleKey: LocalizedStringKey, @ViewBuilder content: @escaping (RowValue) -> Content) { self.init(label: Text(titleKey), comparator: nil, content: content) }
    @_disfavoredOverload
    nonisolated public init<S: StringProtocol>(_ title: S, value: KeyPath<RowValue, String>) where Content == Text { self.init(label: Text(title), comparator: nil) { Text(verbatim: $0[keyPath: value]) } }
    @_disfavoredOverload
    nonisolated public init<S: StringProtocol>(_ title: S, @ViewBuilder content: @escaping (RowValue) -> Content) { self.init(label: Text(title), comparator: nil, content: content) }
    nonisolated public init(_ text: Text, value: KeyPath<RowValue, String>) where Content == Text { self.init(label: text, comparator: nil) { Text(verbatim: $0[keyPath: value]) } }
    nonisolated public init(_ text: Text, @ViewBuilder content: @escaping (RowValue) -> Content) { self.init(label: text, comparator: nil, content: content) }
}

// MARK: Columns that the rows can be put in the order of

extension TableColumn where Label == Text {
    nonisolated public init(_ titleKey: LocalizedStringKey, sortUsing comparator: Sort, @ViewBuilder content: @escaping (RowValue) -> Content) { self.init(label: Text(titleKey), comparator: comparator, content: content) }
    @_disfavoredOverload
    nonisolated public init<S: StringProtocol>(_ title: S, sortUsing comparator: Sort, @ViewBuilder content: @escaping (RowValue) -> Content) { self.init(label: Text(title), comparator: comparator, content: content) }
    nonisolated public init(_ text: Text, sortUsing comparator: Sort, @ViewBuilder content: @escaping (RowValue) -> Content) { self.init(label: text, comparator: comparator, content: content) }
}
extension TableColumn where Sort == KeyPathComparator<RowValue>, Label == Text {
    nonisolated public init(_ titleKey: LocalizedStringKey, value: KeyPath<RowValue, String>, comparator: String.StandardComparator = .lexical) where Content == Text {
        self.init(label: Text(titleKey), comparator: KeyPathComparator(value, comparator: comparator)) { Text(verbatim: $0[keyPath: value]) }
    }
    nonisolated public init(_ titleKey: LocalizedStringKey, value: KeyPath<RowValue, String>, comparator: String.StandardComparator = .lexical, @ViewBuilder content: @escaping (RowValue) -> Content) {
        self.init(label: Text(titleKey), comparator: KeyPathComparator(value, comparator: comparator), content: content)
    }
    nonisolated public init(_ titleKey: LocalizedStringKey, value: KeyPath<RowValue, String?>, comparator: String.StandardComparator = .lexical, @ViewBuilder content: @escaping (RowValue) -> Content) {
        self.init(label: Text(titleKey), comparator: KeyPathComparator(value, comparator: comparator), content: content)
    }
    nonisolated public init<V, C: SortComparator>(_ titleKey: LocalizedStringKey, value: KeyPath<RowValue, V>, comparator: C, @ViewBuilder content: @escaping (RowValue) -> Content) where V == C.Compared {
        self.init(label: Text(titleKey), comparator: KeyPathComparator(value, comparator: comparator), content: content)
    }
    nonisolated public init<V: Comparable>(_ titleKey: LocalizedStringKey, value: KeyPath<RowValue, V>, @ViewBuilder content: @escaping (RowValue) -> Content) { self.init(label: Text(titleKey), comparator: KeyPathComparator(value), content: content) }
    nonisolated public init(_ titleKey: LocalizedStringKey, value: KeyPath<RowValue, Bool>, @ViewBuilder content: @escaping (RowValue) -> Content) { self.init(label: Text(titleKey), comparator: KeyPathComparator(value, comparator: FalseFirst()), content: content) }
    nonisolated public init(_ titleKey: LocalizedStringKey, value: KeyPath<RowValue, Bool?>, @ViewBuilder content: @escaping (RowValue) -> Content) { self.init(label: Text(titleKey), comparator: KeyPathComparator(value, comparator: NothingFirst(base: FalseFirst())), content: content) }
    nonisolated public init(_ titleKey: LocalizedStringKey, value: KeyPath<RowValue, Date?>, @ViewBuilder content: @escaping (RowValue) -> Content) { self.init(label: Text(titleKey), comparator: KeyPathComparator(value), content: content) }
    nonisolated public init(_ titleKey: LocalizedStringKey, value: KeyPath<RowValue, Double?>, @ViewBuilder content: @escaping (RowValue) -> Content) { self.init(label: Text(titleKey), comparator: KeyPathComparator(value), content: content) }
    nonisolated public init(_ titleKey: LocalizedStringKey, value: KeyPath<RowValue, Float?>, @ViewBuilder content: @escaping (RowValue) -> Content) { self.init(label: Text(titleKey), comparator: KeyPathComparator(value), content: content) }
    nonisolated public init(_ titleKey: LocalizedStringKey, value: KeyPath<RowValue, Int?>, @ViewBuilder content: @escaping (RowValue) -> Content) { self.init(label: Text(titleKey), comparator: KeyPathComparator(value), content: content) }
    nonisolated public init(_ titleKey: LocalizedStringKey, value: KeyPath<RowValue, Int8?>, @ViewBuilder content: @escaping (RowValue) -> Content) { self.init(label: Text(titleKey), comparator: KeyPathComparator(value), content: content) }
    nonisolated public init(_ titleKey: LocalizedStringKey, value: KeyPath<RowValue, Int16?>, @ViewBuilder content: @escaping (RowValue) -> Content) { self.init(label: Text(titleKey), comparator: KeyPathComparator(value), content: content) }
    nonisolated public init(_ titleKey: LocalizedStringKey, value: KeyPath<RowValue, Int32?>, @ViewBuilder content: @escaping (RowValue) -> Content) { self.init(label: Text(titleKey), comparator: KeyPathComparator(value), content: content) }
    nonisolated public init(_ titleKey: LocalizedStringKey, value: KeyPath<RowValue, Int64?>, @ViewBuilder content: @escaping (RowValue) -> Content) { self.init(label: Text(titleKey), comparator: KeyPathComparator(value), content: content) }
    nonisolated public init(_ titleKey: LocalizedStringKey, value: KeyPath<RowValue, UInt?>, @ViewBuilder content: @escaping (RowValue) -> Content) { self.init(label: Text(titleKey), comparator: KeyPathComparator(value), content: content) }
    nonisolated public init(_ titleKey: LocalizedStringKey, value: KeyPath<RowValue, UInt8?>, @ViewBuilder content: @escaping (RowValue) -> Content) { self.init(label: Text(titleKey), comparator: KeyPathComparator(value), content: content) }
    nonisolated public init(_ titleKey: LocalizedStringKey, value: KeyPath<RowValue, UInt16?>, @ViewBuilder content: @escaping (RowValue) -> Content) { self.init(label: Text(titleKey), comparator: KeyPathComparator(value), content: content) }
    nonisolated public init(_ titleKey: LocalizedStringKey, value: KeyPath<RowValue, UInt32?>, @ViewBuilder content: @escaping (RowValue) -> Content) { self.init(label: Text(titleKey), comparator: KeyPathComparator(value), content: content) }
    nonisolated public init(_ titleKey: LocalizedStringKey, value: KeyPath<RowValue, UInt64?>, @ViewBuilder content: @escaping (RowValue) -> Content) { self.init(label: Text(titleKey), comparator: KeyPathComparator(value), content: content) }
    nonisolated public init(_ titleKey: LocalizedStringKey, value: KeyPath<RowValue, UUID?>, @ViewBuilder content: @escaping (RowValue) -> Content) { self.init(label: Text(titleKey), comparator: KeyPathComparator(value), content: content) }
    @_disfavoredOverload
    nonisolated public init<S: StringProtocol>(_ title: S, value: KeyPath<RowValue, String>, comparator: String.StandardComparator = .lexical) where Content == Text {
        self.init(label: Text(title), comparator: KeyPathComparator(value, comparator: comparator)) { Text(verbatim: $0[keyPath: value]) }
    }
    @_disfavoredOverload
    nonisolated public init<S: StringProtocol>(_ title: S, value: KeyPath<RowValue, String>, comparator: String.StandardComparator = .lexical, @ViewBuilder content: @escaping (RowValue) -> Content) {
        self.init(label: Text(title), comparator: KeyPathComparator(value, comparator: comparator), content: content)
    }
    @_disfavoredOverload
    nonisolated public init<S: StringProtocol>(_ title: S, value: KeyPath<RowValue, String?>, comparator: String.StandardComparator = .lexical, @ViewBuilder content: @escaping (RowValue) -> Content) {
        self.init(label: Text(title), comparator: KeyPathComparator(value, comparator: comparator), content: content)
    }
    @_disfavoredOverload
    nonisolated public init<S: StringProtocol, V, C: SortComparator>(_ title: S, value: KeyPath<RowValue, V>, comparator: C, @ViewBuilder content: @escaping (RowValue) -> Content) where V == C.Compared {
        self.init(label: Text(title), comparator: KeyPathComparator(value, comparator: comparator), content: content)
    }
    @_disfavoredOverload
    nonisolated public init<S: StringProtocol, V: Comparable>(_ title: S, value: KeyPath<RowValue, V>, @ViewBuilder content: @escaping (RowValue) -> Content) { self.init(label: Text(title), comparator: KeyPathComparator(value), content: content) }
    @_disfavoredOverload
    nonisolated public init<S: StringProtocol>(_ title: S, value: KeyPath<RowValue, Bool>, @ViewBuilder content: @escaping (RowValue) -> Content) { self.init(label: Text(title), comparator: KeyPathComparator(value, comparator: FalseFirst()), content: content) }
    @_disfavoredOverload
    nonisolated public init<S: StringProtocol>(_ title: S, value: KeyPath<RowValue, Bool?>, @ViewBuilder content: @escaping (RowValue) -> Content) { self.init(label: Text(title), comparator: KeyPathComparator(value, comparator: NothingFirst(base: FalseFirst())), content: content) }
    @_disfavoredOverload
    nonisolated public init<S: StringProtocol>(_ title: S, value: KeyPath<RowValue, Date?>, @ViewBuilder content: @escaping (RowValue) -> Content) { self.init(label: Text(title), comparator: KeyPathComparator(value), content: content) }
    @_disfavoredOverload
    nonisolated public init<S: StringProtocol>(_ title: S, value: KeyPath<RowValue, Double?>, @ViewBuilder content: @escaping (RowValue) -> Content) { self.init(label: Text(title), comparator: KeyPathComparator(value), content: content) }
    @_disfavoredOverload
    nonisolated public init<S: StringProtocol>(_ title: S, value: KeyPath<RowValue, Float?>, @ViewBuilder content: @escaping (RowValue) -> Content) { self.init(label: Text(title), comparator: KeyPathComparator(value), content: content) }
    @_disfavoredOverload
    nonisolated public init<S: StringProtocol>(_ title: S, value: KeyPath<RowValue, Int?>, @ViewBuilder content: @escaping (RowValue) -> Content) { self.init(label: Text(title), comparator: KeyPathComparator(value), content: content) }
    @_disfavoredOverload
    nonisolated public init<S: StringProtocol>(_ title: S, value: KeyPath<RowValue, Int8?>, @ViewBuilder content: @escaping (RowValue) -> Content) { self.init(label: Text(title), comparator: KeyPathComparator(value), content: content) }
    @_disfavoredOverload
    nonisolated public init<S: StringProtocol>(_ title: S, value: KeyPath<RowValue, Int16?>, @ViewBuilder content: @escaping (RowValue) -> Content) { self.init(label: Text(title), comparator: KeyPathComparator(value), content: content) }
    @_disfavoredOverload
    nonisolated public init<S: StringProtocol>(_ title: S, value: KeyPath<RowValue, Int32?>, @ViewBuilder content: @escaping (RowValue) -> Content) { self.init(label: Text(title), comparator: KeyPathComparator(value), content: content) }
    @_disfavoredOverload
    nonisolated public init<S: StringProtocol>(_ title: S, value: KeyPath<RowValue, Int64?>, @ViewBuilder content: @escaping (RowValue) -> Content) { self.init(label: Text(title), comparator: KeyPathComparator(value), content: content) }
    @_disfavoredOverload
    nonisolated public init<S: StringProtocol>(_ title: S, value: KeyPath<RowValue, UInt?>, @ViewBuilder content: @escaping (RowValue) -> Content) { self.init(label: Text(title), comparator: KeyPathComparator(value), content: content) }
    @_disfavoredOverload
    nonisolated public init<S: StringProtocol>(_ title: S, value: KeyPath<RowValue, UInt8?>, @ViewBuilder content: @escaping (RowValue) -> Content) { self.init(label: Text(title), comparator: KeyPathComparator(value), content: content) }
    @_disfavoredOverload
    nonisolated public init<S: StringProtocol>(_ title: S, value: KeyPath<RowValue, UInt16?>, @ViewBuilder content: @escaping (RowValue) -> Content) { self.init(label: Text(title), comparator: KeyPathComparator(value), content: content) }
    @_disfavoredOverload
    nonisolated public init<S: StringProtocol>(_ title: S, value: KeyPath<RowValue, UInt32?>, @ViewBuilder content: @escaping (RowValue) -> Content) { self.init(label: Text(title), comparator: KeyPathComparator(value), content: content) }
    @_disfavoredOverload
    nonisolated public init<S: StringProtocol>(_ title: S, value: KeyPath<RowValue, UInt64?>, @ViewBuilder content: @escaping (RowValue) -> Content) { self.init(label: Text(title), comparator: KeyPathComparator(value), content: content) }
    @_disfavoredOverload
    nonisolated public init<S: StringProtocol>(_ title: S, value: KeyPath<RowValue, UUID?>, @ViewBuilder content: @escaping (RowValue) -> Content) { self.init(label: Text(title), comparator: KeyPathComparator(value), content: content) }
    nonisolated public init(_ text: Text, value: KeyPath<RowValue, String>, comparator: String.StandardComparator = .lexical) where Content == Text {
        self.init(label: text, comparator: KeyPathComparator(value, comparator: comparator)) { Text(verbatim: $0[keyPath: value]) }
    }
    nonisolated public init(_ text: Text, value: KeyPath<RowValue, String>, comparator: String.StandardComparator = .lexical, @ViewBuilder content: @escaping (RowValue) -> Content) {
        self.init(label: text, comparator: KeyPathComparator(value, comparator: comparator), content: content)
    }
    nonisolated public init(_ text: Text, value: KeyPath<RowValue, String?>, comparator: String.StandardComparator = .lexical, @ViewBuilder content: @escaping (RowValue) -> Content) {
        self.init(label: text, comparator: KeyPathComparator(value, comparator: comparator), content: content)
    }
    nonisolated public init<V, C: SortComparator>(_ text: Text, value: KeyPath<RowValue, V>, comparator: C, @ViewBuilder content: @escaping (RowValue) -> Content) where V == C.Compared {
        self.init(label: text, comparator: KeyPathComparator(value, comparator: comparator), content: content)
    }
    nonisolated public init<V: Comparable>(_ text: Text, value: KeyPath<RowValue, V>, @ViewBuilder content: @escaping (RowValue) -> Content) { self.init(label: text, comparator: KeyPathComparator(value), content: content) }
    nonisolated public init(_ text: Text, value: KeyPath<RowValue, Bool>, @ViewBuilder content: @escaping (RowValue) -> Content) { self.init(label: text, comparator: KeyPathComparator(value, comparator: FalseFirst()), content: content) }
    nonisolated public init(_ text: Text, value: KeyPath<RowValue, Bool?>, @ViewBuilder content: @escaping (RowValue) -> Content) { self.init(label: text, comparator: KeyPathComparator(value, comparator: NothingFirst(base: FalseFirst())), content: content) }
    nonisolated public init(_ text: Text, value: KeyPath<RowValue, Date?>, @ViewBuilder content: @escaping (RowValue) -> Content) { self.init(label: text, comparator: KeyPathComparator(value), content: content) }
    nonisolated public init(_ text: Text, value: KeyPath<RowValue, Double?>, @ViewBuilder content: @escaping (RowValue) -> Content) { self.init(label: text, comparator: KeyPathComparator(value), content: content) }
    nonisolated public init(_ text: Text, value: KeyPath<RowValue, Float?>, @ViewBuilder content: @escaping (RowValue) -> Content) { self.init(label: text, comparator: KeyPathComparator(value), content: content) }
    nonisolated public init(_ text: Text, value: KeyPath<RowValue, Int?>, @ViewBuilder content: @escaping (RowValue) -> Content) { self.init(label: text, comparator: KeyPathComparator(value), content: content) }
    nonisolated public init(_ text: Text, value: KeyPath<RowValue, Int8?>, @ViewBuilder content: @escaping (RowValue) -> Content) { self.init(label: text, comparator: KeyPathComparator(value), content: content) }
    nonisolated public init(_ text: Text, value: KeyPath<RowValue, Int16?>, @ViewBuilder content: @escaping (RowValue) -> Content) { self.init(label: text, comparator: KeyPathComparator(value), content: content) }
    nonisolated public init(_ text: Text, value: KeyPath<RowValue, Int32?>, @ViewBuilder content: @escaping (RowValue) -> Content) { self.init(label: text, comparator: KeyPathComparator(value), content: content) }
    nonisolated public init(_ text: Text, value: KeyPath<RowValue, Int64?>, @ViewBuilder content: @escaping (RowValue) -> Content) { self.init(label: text, comparator: KeyPathComparator(value), content: content) }
    nonisolated public init(_ text: Text, value: KeyPath<RowValue, UInt?>, @ViewBuilder content: @escaping (RowValue) -> Content) { self.init(label: text, comparator: KeyPathComparator(value), content: content) }
    nonisolated public init(_ text: Text, value: KeyPath<RowValue, UInt8?>, @ViewBuilder content: @escaping (RowValue) -> Content) { self.init(label: text, comparator: KeyPathComparator(value), content: content) }
    nonisolated public init(_ text: Text, value: KeyPath<RowValue, UInt16?>, @ViewBuilder content: @escaping (RowValue) -> Content) { self.init(label: text, comparator: KeyPathComparator(value), content: content) }
    nonisolated public init(_ text: Text, value: KeyPath<RowValue, UInt32?>, @ViewBuilder content: @escaping (RowValue) -> Content) { self.init(label: text, comparator: KeyPathComparator(value), content: content) }
    nonisolated public init(_ text: Text, value: KeyPath<RowValue, UInt64?>, @ViewBuilder content: @escaping (RowValue) -> Content) { self.init(label: text, comparator: KeyPathComparator(value), content: content) }
    nonisolated public init(_ text: Text, value: KeyPath<RowValue, UUID?>, @ViewBuilder content: @escaping (RowValue) -> Content) { self.init(label: text, comparator: KeyPathComparator(value), content: content) }
}
private struct FalseFirst: SortComparator {
    var order = SortOrder.forward
    func compare(_ lhs: Bool, _ rhs: Bool) -> ComparisonResult { lhs == rhs ? .orderedSame : lhs == (order == .forward) ? .orderedDescending : .orderedAscending }
}
private struct NothingFirst<Base: SortComparator>: SortComparator {
    var base: Base
    var order: SortOrder { get { base.order } set { base.order = newValue } }
    func compare(_ lhs: Base.Compared?, _ rhs: Base.Compared?) -> ComparisonResult {
        guard let lhs, let rhs else { return (lhs == nil) == (rhs == nil) ? .orderedSame : (lhs == nil) == (order == .forward) ? .orderedAscending : .orderedDescending }
        return base.compare(lhs, rhs)
    }
}

// MARK: What stands around a column

public struct TableColumnAlignment: Hashable, Sendable {
    enum Kind: Hashable { case automatic, leading, center, trailing }
    let kind: Kind
    public static var automatic: Self { Self(kind: .automatic) }
    public static var leading: Self { Self(kind: .leading) }
    public static var center: Self { Self(kind: .center) }
    public static var trailing: Self { Self(kind: .trailing) }
    /// The ends of numbers stand below each other.
    public static var numeric: Self { Self(kind: .trailing) }
    /// Where the ends of numbers stand as they are written in this system.
    public static func numeric(_ numberingSystem: Locale.NumberingSystem) -> TableColumnAlignment {
        // Those that are written from the right to the left.
        Self(kind: ["adlm", "nkoo", "rohg", "mand"].contains(numberingSystem.identifier) ? .leading : .trailing)
    }
    var alignment: Alignment { kind == .center ? .center : kind == .trailing ? .trailing : .leading }
}
private struct ChangedColumn<Base: TableColumnContent>: TableColumnContent {
    typealias TableRowValue = Base.TableRowValue
    typealias TableColumnSortComparator = Base.TableColumnSortComparator
    typealias TableColumnBody = Never
    let base: Base
    let change: (inout _TableColumnPart<TableRowValue>) -> Void
    var _parts: [_TableColumnPart<TableRowValue>] { base._parts.map { var part = $0; change(&part); return part } }
}
extension TableColumnContent {
    public func alignment(_ alignment: TableColumnAlignment) -> some TableColumnContent<TableRowValue, TableColumnSortComparator> { ChangedColumn(base: self) { $0.alignment = alignment } }
    /// The name of the column in a `TableColumnCustomization`.
    public func customizationID(_ id: String) -> some TableColumnContent<TableRowValue, TableColumnSortComparator> { ChangedColumn(base: self) { $0.id = id } }
    /// One that is hidden only shows when a `TableColumnCustomization` says so.
    public func defaultVisibility(_ visibility: Visibility) -> some TableColumnContent<TableRowValue, TableColumnSortComparator> { ChangedColumn(base: self) { $0.visibility = visibility } }
}
extension Group: TableColumnContent where Content: TableColumnContent {
    public typealias TableColumnSortComparator = Content.TableColumnSortComparator
    public typealias TableColumnBody = Never
    public var _parts: [_TableColumnPart<Content.TableRowValue>] { content._parts }
    nonisolated public init<R, C>(@TableColumnBuilder<R, C> content: () -> Content) where R == Content.TableRowValue, C == Content.TableColumnSortComparator { self.init(content: content()) }
}
public struct TableColumnForEach<Data: RandomAccessCollection, ID: Hashable, RowValue, Sort, Content: TableColumnContent>: TableColumnContent where RowValue == Content.TableRowValue, Sort == Content.TableColumnSortComparator {
    public typealias TableRowValue = RowValue
    public typealias TableColumnSortComparator = Sort
    public typealias TableColumnBody = Never
    nonisolated(unsafe) public var data: Data
    nonisolated(unsafe) public var content: (Data.Element) -> Content
    nonisolated(unsafe) private let id: (Data.Element) -> ID
    nonisolated public init(_ data: Data, @TableColumnBuilder<TableRowValue, TableColumnSortComparator> content: @escaping (Data.Element) -> Content) where ID == Data.Element.ID, Data.Element: Identifiable { (self.data, self.content, id) = (data, content, { $0.id }) }
    nonisolated public init(_ data: Data, id: KeyPath<Data.Element, ID>, @TableColumnBuilder<TableRowValue, TableColumnSortComparator> content: @escaping (Data.Element) -> Content) { (self.data, self.content, self.id) = (data, content, { $0[keyPath: id] }) }
    public var _parts: [_TableColumnPart<RowValue>] { data.flatMap { element in PartStorage.within(id(element)) { content(element)._parts } } }
}
extension Optional: TableColumnContent where Wrapped: TableColumnContent {
    public typealias TableRowValue = Wrapped.TableRowValue
    public typealias TableColumnSortComparator = Wrapped.TableColumnSortComparator
    public typealias TableColumnBody = Never
    public var _parts: [_TableColumnPart<Wrapped.TableRowValue>] { self?._parts ?? [] }
}
extension _ConditionalContent: TableColumnContent where TrueContent: TableColumnContent, FalseContent: TableColumnContent, TrueContent.TableRowValue == FalseContent.TableRowValue, TrueContent.TableColumnSortComparator == FalseContent.TableColumnSortComparator {
    public typealias TableRowValue = TrueContent.TableRowValue
    public typealias TableColumnSortComparator = TrueContent.TableColumnSortComparator
    public typealias TableColumnBody = Never
    public var _parts: [_TableColumnPart<TrueContent.TableRowValue>] { switch storage { case .yes(let content): content._parts; case .no(let content): content._parts } }
}
