import Foundation

/// Rows with a column for each thing that is to be seen of them. A narrow window shows the first column, a wide one all of them below their names.
public struct Table<Value, Rows: TableRowContent, Columns: TableColumnContent>: View where Value == Rows.TableRowValue, Rows.TableRowValue == Columns.TableRowValue {
    nonisolated(unsafe) private let rows: Rows, columns: Columns
    private let customization: TableColumnCustomization<Value>?
    private let selection: ListSelection?
    private nonisolated(unsafe) let sort: ((_TableColumnPart<Value>) -> TableSort?)?
    @Environment(\.horizontalSizeClass) private var width
    @Environment(\.tableHeaders) private var headers
    @Environment(\.tableIsInset) private var isInset

    nonisolated private init(_ rows: Rows, _ columns: Columns, _ selection: ListSelection? = nil, _ customization: Binding<TableColumnCustomization<Value>>? = nil) {
        (self.rows, self.columns, self.selection, self.customization, sort) = (rows, columns, selection, customization?.wrappedValue, nil)
    }
    nonisolated private init<Sort: SortComparator>(_ rows: Rows, _ columns: Columns, _ selection: ListSelection? = nil, _ order: Binding<[Sort]>, _ customization: Binding<TableColumnCustomization<Value>>? = nil) {
        (self.rows, self.columns, self.selection, self.customization) = (rows, columns, selection, customization?.wrappedValue)
        sort = { part in
            guard var own = part.comparator as? Sort else { return nil }
            func isOwn(_ other: Sort) -> Bool {
                var other = other
                other.order = own.order
                return other == own
            }
            let now = order.wrappedValue.first.flatMap { isOwn($0) ? $0.order : nil }
            return TableSort(order: now) {
                // The other way round, if the rows are in its order already; what they were in before decides between equal ones.
                let rest = order.wrappedValue.filter { !isOwn($0) }
                if let now { own.order = now == .forward ? .reverse : .forward }
                order.wrappedValue = [own] + rest
            }
        }
    }
    public var body: some View {
        let isWide = width == .regular, all = columns._parts.filter { part in
            let given = part.id.flatMap { customization?[visibility: $0] } ?? .automatic
            return (given == .automatic ? part.visibility : given) != .hidden
        }
        let shown = _TableColumns(parts: isWide ? all : Array(all.prefix(1)))
        let inset: CGFloat = isInset && isWide ? 16 : 0
        VStack(spacing: 0) {
            if isWide, headers != .hidden { TableHeader(columns: shown, sort: sort, inset: inset) }
            List<AnyHashable, AnyView>(selection, rows._rows(shown)).listStyle(PlainListStyle()).padding(.horizontal, inset)
        }
    }
}
/// The order that a column puts the rows in, if it does, and what a tap on its name does.
struct TableSort { let order: SortOrder?; let act: () -> Void }

private struct TableHeader<Value: Identifiable>: View {
    let columns: _TableColumns<Value>
    let sort: ((_TableColumnPart<Value>) -> TableSort?)?
    /// How much further in than usual the rows stand.
    let inset: CGFloat
    var body: some View {
        VStack(spacing: 0) {
            HStack(spacing: _TableColumns<Value>.gap) {
                ForEach(columns.parts.indices, id: \.self) { index in
                    let part = columns.parts[index]
                    if let sort = sort?(part) {
                        Button(action: sort.act) {
                            HStack(spacing: 4) {
                                part.label
                                if let order = sort.order { Image(systemName: order == .forward ? "chevron.up" : "chevron.down").font(.system(size: 10, weight: .semibold)) }
                            }.contentShape(Rectangle())
                        }.buttonStyle(.plain).accessibility(["accessibilityStateSelected": .bool(sort.order != nil)]).modifier(part.place(among: columns.parts))
                    } else { part.label.modifier(part.place(among: columns.parts)) }
                }
            }
            .font(.subheadline.weight(.semibold)).foregroundStyle(Color.secondary).lineLimit(1).padding(.horizontal, 16 + inset).frame(height: 36)
            Color.separator.frame(height: 0.5)
        }
    }
}

public struct _TableColumns<Value> {
    static var gap: CGFloat { 16 }
    let parts: [_TableColumnPart<Value>]
}
/// One column, whatever it was made of.
public struct _TableColumnPart<Value> {
    let label: AnyView
    let cell: (Value) -> AnyView
    var comparator: Any?
    var least: CGFloat?, ideal: CGFloat?, most: CGFloat?, alignment = TableColumnAlignment.automatic
    var id: String?, visibility = Visibility.automatic
    /// The same for its name and for each of its rows, whatever these hold: so they stand below each other.
    func place(among parts: [_TableColumnPart]) -> TableCell {
        let least = least ?? 10, most = most ?? .infinity, isShared = parts.contains { $0.ideal == nil && $0.most == nil }
        return TableCell(least: least, most: isShared ? min(ideal.map { max($0, least) } ?? most, most) : most, alignment: alignment.alignment)
    }
}
struct TableCell: ViewModifier {
    let least, most: CGFloat, alignment: Alignment
    // What a cell would have before its neighbours does not count: a column is as wide in each row.
    func body(content: Content) -> some View { content.frame(minWidth: least, maxWidth: most, alignment: alignment).layoutPriority(0) }
}
struct TableRowView<Value>: View {
    let value: Value
    let columns: _TableColumns<Value>
    var body: some View {
        HStack(spacing: _TableColumns<Value>.gap) {
            ForEach(columns.parts.indices, id: \.self) { index in columns.parts[index].cell(value).modifier(columns.parts[index].place(among: columns.parts)) }
        }
        // The line below a row goes under all its columns.
        .alignmentGuide(.listRowSeparatorLeading) { $0[.leading] }
    }
}

private enum HeadersKey: EnvironmentKey { static let defaultValue = Visibility.automatic }
private enum IsInsetKey: EnvironmentKey { static let defaultValue = false }
extension EnvironmentValues {
    fileprivate var tableHeaders: Visibility { get { self[HeadersKey.self] } set { self[HeadersKey.self] = newValue } }
    fileprivate var tableIsInset: Bool { get { self[IsInsetKey.self] } set { self[IsInsetKey.self] = newValue } }
}
extension View {
    /// The names of the columns, in a wide window.
    nonisolated public func tableColumnHeaders(_ visibility: Visibility) -> some View { environment(\.tableHeaders, visibility) }
    nonisolated public func tableStyle<S: TableStyle>(_ style: S) -> some View { environment(\.tableIsInset, style._isInset) }
}
@MainActor @preconcurrency public protocol TableStyle { nonisolated var _isInset: Bool { get } }
public struct AutomaticTableStyle: TableStyle { nonisolated public init() {}; nonisolated public var _isInset: Bool { false } }
public struct InsetTableStyle: TableStyle { nonisolated public init() {}; nonisolated public var _isInset: Bool { true } }
extension TableStyle where Self == AutomaticTableStyle { nonisolated public static var automatic: AutomaticTableStyle { AutomaticTableStyle() } }
extension TableStyle where Self == InsetTableStyle { nonisolated public static var inset: InsetTableStyle { InsetTableStyle() } }

/// Which columns the app shows and hides, to be kept from one time to the next.
public struct TableColumnCustomization<RowValue: Identifiable>: Equatable, Sendable, Codable {
    private var visible: [String: Bool] = [:]
    public init() {}
    public subscript(visibility id: String) -> Visibility {
        get { visible[id].map { $0 ? .visible : .hidden } ?? .automatic }
        set { visible[id] = newValue == .automatic ? nil : newValue == .visible }
    }
}

// MARK: Of a collection

extension Table {
    nonisolated public init<Data: RandomAccessCollection>(_ data: Data, @TableColumnBuilder<Value, Never> columns: () -> Columns)
    where Rows == TableForEachContent<Data>, Columns.TableRowValue == Data.Element { self.init(TableForEachContent(data), columns()) }
    nonisolated public init<Data: RandomAccessCollection>(_ data: Data, selection: Binding<Value.ID?>, @TableColumnBuilder<Value, Never> columns: () -> Columns)
    where Rows == TableForEachContent<Data>, Columns.TableRowValue == Data.Element { self.init(TableForEachContent(data), columns(), ListSelection(one: selection)) }
    nonisolated public init<Data: RandomAccessCollection>(_ data: Data, selection: Binding<Set<Value.ID>>, @TableColumnBuilder<Value, Never> columns: () -> Columns)
    where Rows == TableForEachContent<Data>, Columns.TableRowValue == Data.Element { self.init(TableForEachContent(data), columns(), ListSelection(several: selection)) }
    nonisolated public init<Data: RandomAccessCollection, Sort: SortComparator>(_ data: Data, sortOrder: Binding<[Sort]>, @TableColumnBuilder<Value, Sort> columns: () -> Columns)
    where Rows == TableForEachContent<Data>, Columns.TableRowValue == Data.Element, Data.Element == Sort.Compared { self.init(TableForEachContent(data), columns(), nil, sortOrder) }
    nonisolated public init<Data: RandomAccessCollection, Sort: SortComparator>(_ data: Data, selection: Binding<Value.ID?>, sortOrder: Binding<[Sort]>, @TableColumnBuilder<Value, Sort> columns: () -> Columns)
    where Rows == TableForEachContent<Data>, Columns.TableRowValue == Data.Element, Data.Element == Sort.Compared { self.init(TableForEachContent(data), columns(), ListSelection(one: selection), sortOrder) }
    nonisolated public init<Data: RandomAccessCollection, Sort: SortComparator>(_ data: Data, selection: Binding<Set<Value.ID>>, sortOrder: Binding<[Sort]>, @TableColumnBuilder<Value, Sort> columns: () -> Columns)
    where Rows == TableForEachContent<Data>, Columns.TableRowValue == Data.Element, Data.Element == Sort.Compared { self.init(TableForEachContent(data), columns(), ListSelection(several: selection), sortOrder) }
    nonisolated public init<Data: RandomAccessCollection>(_ data: Data, columnCustomization: Binding<TableColumnCustomization<Value>>, @TableColumnBuilder<Value, Never> columns: () -> Columns)
    where Rows == TableForEachContent<Data>, Columns.TableRowValue == Data.Element { self.init(TableForEachContent(data), columns(), nil, columnCustomization) }
    nonisolated public init<Data: RandomAccessCollection>(_ data: Data, selection: Binding<Value.ID?>, columnCustomization: Binding<TableColumnCustomization<Value>>, @TableColumnBuilder<Value, Never> columns: () -> Columns)
    where Rows == TableForEachContent<Data>, Columns.TableRowValue == Data.Element { self.init(TableForEachContent(data), columns(), ListSelection(one: selection), columnCustomization) }
    nonisolated public init<Data: RandomAccessCollection>(_ data: Data, selection: Binding<Set<Value.ID>>, columnCustomization: Binding<TableColumnCustomization<Value>>, @TableColumnBuilder<Value, Never> columns: () -> Columns)
    where Rows == TableForEachContent<Data>, Columns.TableRowValue == Data.Element { self.init(TableForEachContent(data), columns(), ListSelection(several: selection), columnCustomization) }
    nonisolated public init<Data: RandomAccessCollection, Sort: SortComparator>(_ data: Data, sortOrder: Binding<[Sort]>, columnCustomization: Binding<TableColumnCustomization<Value>>, @TableColumnBuilder<Value, Sort> columns: () -> Columns)
    where Rows == TableForEachContent<Data>, Columns.TableRowValue == Data.Element, Data.Element == Sort.Compared { self.init(TableForEachContent(data), columns(), nil, sortOrder, columnCustomization) }
    nonisolated public init<Data: RandomAccessCollection, Sort: SortComparator>(_ data: Data, selection: Binding<Value.ID?>, sortOrder: Binding<[Sort]>, columnCustomization: Binding<TableColumnCustomization<Value>>, @TableColumnBuilder<Value, Sort> columns: () -> Columns)
    where Rows == TableForEachContent<Data>, Columns.TableRowValue == Data.Element, Data.Element == Sort.Compared { self.init(TableForEachContent(data), columns(), ListSelection(one: selection), sortOrder, columnCustomization) }
    nonisolated public init<Data: RandomAccessCollection, Sort: SortComparator>(_ data: Data, selection: Binding<Set<Value.ID>>, sortOrder: Binding<[Sort]>, columnCustomization: Binding<TableColumnCustomization<Value>>, @TableColumnBuilder<Value, Sort> columns: () -> Columns)
    where Rows == TableForEachContent<Data>, Columns.TableRowValue == Data.Element, Data.Element == Sort.Compared { self.init(TableForEachContent(data), columns(), ListSelection(several: selection), sortOrder, columnCustomization) }
    nonisolated public init<Data: RandomAccessCollection>(_ data: Data, children: KeyPath<Value, Data?>, columnCustomization: Binding<TableColumnCustomization<Value>>? = nil, @TableColumnBuilder<Value, Never> columns: () -> Columns)
    where Rows == TableOutlineGroupContent<Data>, Columns.TableRowValue == Data.Element { self.init(TableOutlineGroupContent(data, children), columns(), nil, columnCustomization) }
    nonisolated public init<Data: RandomAccessCollection>(_ data: Data, children: KeyPath<Data.Element, Data?>, selection: Binding<Value.ID?>, columnCustomization: Binding<TableColumnCustomization<Value>>? = nil, @TableColumnBuilder<Value, Never> columns: () -> Columns)
    where Rows == TableOutlineGroupContent<Data>, Columns.TableRowValue == Data.Element { self.init(TableOutlineGroupContent(data, children), columns(), ListSelection(one: selection), columnCustomization) }
    nonisolated public init<Data: RandomAccessCollection>(_ data: Data, children: KeyPath<Data.Element, Data?>, selection: Binding<Set<Value.ID>>, columnCustomization: Binding<TableColumnCustomization<Value>>? = nil, @TableColumnBuilder<Value, Never> columns: () -> Columns)
    where Rows == TableOutlineGroupContent<Data>, Columns.TableRowValue == Data.Element { self.init(TableOutlineGroupContent(data, children), columns(), ListSelection(several: selection), columnCustomization) }
    nonisolated public init<Data: RandomAccessCollection, Sort: SortComparator>(_ data: Data, children: KeyPath<Data.Element, Data?>, sortOrder: Binding<[Sort]>, columnCustomization: Binding<TableColumnCustomization<Value>>? = nil, @TableColumnBuilder<Value, Sort> columns: () -> Columns)
    where Rows == TableOutlineGroupContent<Data>, Columns.TableRowValue == Data.Element, Data.Element == Sort.Compared { self.init(TableOutlineGroupContent(data, children), columns(), nil, sortOrder, columnCustomization) }
    nonisolated public init<Data: RandomAccessCollection, Sort: SortComparator>(_ data: Data, children: KeyPath<Data.Element, Data?>, selection: Binding<Value.ID?>, sortOrder: Binding<[Sort]>, columnCustomization: Binding<TableColumnCustomization<Value>>? = nil, @TableColumnBuilder<Value, Sort> columns: () -> Columns)
    where Rows == TableOutlineGroupContent<Data>, Columns.TableRowValue == Data.Element, Data.Element == Sort.Compared { self.init(TableOutlineGroupContent(data, children), columns(), ListSelection(one: selection), sortOrder, columnCustomization) }
    nonisolated public init<Data: RandomAccessCollection, Sort: SortComparator>(_ data: Data, children: KeyPath<Data.Element, Data?>, selection: Binding<Set<Value.ID>>, sortOrder: Binding<[Sort]>, columnCustomization: Binding<TableColumnCustomization<Value>>? = nil, @TableColumnBuilder<Value, Sort> columns: () -> Columns)
    where Rows == TableOutlineGroupContent<Data>, Columns.TableRowValue == Data.Element, Data.Element == Sort.Compared { self.init(TableOutlineGroupContent(data, children), columns(), ListSelection(several: selection), sortOrder, columnCustomization) }
}

// MARK: Of rows

extension Table {
    nonisolated public init(of valueType: Value.Type, @TableColumnBuilder<Value, Never> columns: () -> Columns, @TableRowBuilder<Value> rows: () -> Rows) { self.init(rows(), columns()) }
    nonisolated public init(of valueType: Value.Type, selection: Binding<Value.ID?>, @TableColumnBuilder<Value, Never> columns: () -> Columns, @TableRowBuilder<Value> rows: () -> Rows) { self.init(rows(), columns(), ListSelection(one: selection)) }
    nonisolated public init(of valueType: Value.Type, selection: Binding<Set<Value.ID>>, @TableColumnBuilder<Value, Never> columns: () -> Columns, @TableRowBuilder<Value> rows: () -> Rows) { self.init(rows(), columns(), ListSelection(several: selection)) }
    nonisolated public init<Sort: SortComparator>(of valueType: Value.Type, sortOrder: Binding<[Sort]>, @TableColumnBuilder<Value, Sort> columns: () -> Columns, @TableRowBuilder<Value> rows: () -> Rows) where Columns.TableRowValue == Sort.Compared { self.init(rows(), columns(), nil, sortOrder) }
    nonisolated public init<Sort: SortComparator>(sortOrder: Binding<[Sort]>, @TableColumnBuilder<Value, Sort> columns: () -> Columns, @TableRowBuilder<Value> rows: () -> Rows) where Columns.TableRowValue == Sort.Compared { self.init(rows(), columns(), nil, sortOrder) }
    nonisolated public init<Sort: SortComparator>(of valueType: Value.Type, selection: Binding<Value.ID?>, sortOrder: Binding<[Sort]>, @TableColumnBuilder<Value, Sort> columns: () -> Columns, @TableRowBuilder<Value> rows: () -> Rows) where Columns.TableRowValue == Sort.Compared { self.init(rows(), columns(), ListSelection(one: selection), sortOrder) }
    nonisolated public init<Sort: SortComparator>(selection: Binding<Value.ID?>, sortOrder: Binding<[Sort]>, @TableColumnBuilder<Value, Sort> columns: () -> Columns, @TableRowBuilder<Value> rows: () -> Rows) where Columns.TableRowValue == Sort.Compared { self.init(rows(), columns(), ListSelection(one: selection), sortOrder) }
    nonisolated public init<Sort: SortComparator>(of valueType: Value.Type, selection: Binding<Set<Value.ID>>, sortOrder: Binding<[Sort]>, @TableColumnBuilder<Value, Sort> columns: () -> Columns, @TableRowBuilder<Value> rows: () -> Rows) where Columns.TableRowValue == Sort.Compared { self.init(rows(), columns(), ListSelection(several: selection), sortOrder) }
    nonisolated public init<Sort: SortComparator>(selection: Binding<Set<Value.ID>>, sortOrder: Binding<[Sort]>, @TableColumnBuilder<Value, Sort> columns: () -> Columns, @TableRowBuilder<Value> rows: () -> Rows) where Columns.TableRowValue == Sort.Compared { self.init(rows(), columns(), ListSelection(several: selection), sortOrder) }
    nonisolated public init(of valueType: Value.Type, columnCustomization: Binding<TableColumnCustomization<Value>>, @TableColumnBuilder<Value, Never> columns: () -> Columns, @TableRowBuilder<Value> rows: () -> Rows) { self.init(rows(), columns(), nil, columnCustomization) }
    nonisolated public init(of valueType: Value.Type, selection: Binding<Value.ID?>, columnCustomization: Binding<TableColumnCustomization<Value>>, @TableColumnBuilder<Value, Never> columns: () -> Columns, @TableRowBuilder<Value> rows: () -> Rows) { self.init(rows(), columns(), ListSelection(one: selection), columnCustomization) }
    nonisolated public init(of valueType: Value.Type, selection: Binding<Set<Value.ID>>, columnCustomization: Binding<TableColumnCustomization<Value>>, @TableColumnBuilder<Value, Never> columns: () -> Columns, @TableRowBuilder<Value> rows: () -> Rows) { self.init(rows(), columns(), ListSelection(several: selection), columnCustomization) }
    nonisolated public init<Sort: SortComparator>(of valueType: Value.Type = Value.self, sortOrder: Binding<[Sort]>, columnCustomization: Binding<TableColumnCustomization<Value>>, @TableColumnBuilder<Value, Sort> columns: () -> Columns, @TableRowBuilder<Value> rows: () -> Rows) where Columns.TableRowValue == Sort.Compared { self.init(rows(), columns(), nil, sortOrder, columnCustomization) }
    nonisolated public init<Sort: SortComparator>(of valueType: Value.Type = Value.self, selection: Binding<Value.ID?>, sortOrder: Binding<[Sort]>, columnCustomization: Binding<TableColumnCustomization<Value>>, @TableColumnBuilder<Value, Sort> columns: () -> Columns, @TableRowBuilder<Value> rows: () -> Rows) where Columns.TableRowValue == Sort.Compared { self.init(rows(), columns(), ListSelection(one: selection), sortOrder, columnCustomization) }
    nonisolated public init<Sort: SortComparator>(of valueType: Value.Type = Value.self, selection: Binding<Set<Value.ID>>, sortOrder: Binding<[Sort]>, columnCustomization: Binding<TableColumnCustomization<Value>>, @TableColumnBuilder<Value, Sort> columns: () -> Columns, @TableRowBuilder<Value> rows: () -> Rows) where Columns.TableRowValue == Sort.Compared { self.init(rows(), columns(), ListSelection(several: selection), sortOrder, columnCustomization) }
}
