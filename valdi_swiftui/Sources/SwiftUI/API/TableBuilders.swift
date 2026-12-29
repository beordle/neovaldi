/// The builders of a table; a table has as many columns as they take.
@resultBuilder public struct TableColumnBuilder<RowValue: Identifiable, Sort: SortComparator> {
    public static func buildExpression<Column: TableColumnContent>(_ column: Column) -> Column where RowValue == Column.TableRowValue, Sort == Column.TableColumnSortComparator { column }
    @_disfavoredOverload
    public static func buildExpression<Column: TableColumnContent>(_ column: Column) -> Column where RowValue == Column.TableRowValue, Column.TableColumnSortComparator == Never { column }
    public static func buildBlock<Column: TableColumnContent>(_ column: Column) -> Column where RowValue == Column.TableRowValue, Sort == Column.TableColumnSortComparator { column }
    @_disfavoredOverload
    public static func buildBlock<Column: TableColumnContent>(_ column: Column) -> Column where RowValue == Column.TableRowValue, Column.TableColumnSortComparator == Never { column }
    public static func buildIf<C: TableColumnContent>(_ content: C?) -> C? where RowValue == C.TableRowValue, Sort == C.TableColumnSortComparator { content }
    @_disfavoredOverload
    public static func buildIf<C: TableColumnContent>(_ content: C?) -> C? where RowValue == C.TableRowValue, C.TableColumnSortComparator == Never { content }
    public static func buildEither<T: TableColumnContent, F: TableColumnContent>(first: T) -> _ConditionalContent<T, F>
    where RowValue == T.TableRowValue, Sort == T.TableColumnSortComparator, T.TableColumnSortComparator == F.TableColumnSortComparator, T.TableRowValue == F.TableRowValue { _ConditionalContent(.yes(first)) }
    @_disfavoredOverload
    public static func buildEither<T: TableColumnContent, F: TableColumnContent>(first: T) -> _ConditionalContent<T, F>
    where RowValue == T.TableRowValue, T.TableColumnSortComparator == Never, F.TableColumnSortComparator == Never, T.TableRowValue == F.TableRowValue { _ConditionalContent(.yes(first)) }
    public static func buildEither<T: TableColumnContent, F: TableColumnContent>(second: F) -> _ConditionalContent<T, F>
    where RowValue == T.TableRowValue, Sort == T.TableColumnSortComparator, T.TableColumnSortComparator == F.TableColumnSortComparator, T.TableRowValue == F.TableRowValue { _ConditionalContent(.no(second)) }
    @_disfavoredOverload
    public static func buildEither<T: TableColumnContent, F: TableColumnContent>(second: F) -> _ConditionalContent<T, F>
    where RowValue == T.TableRowValue, T.TableColumnSortComparator == Never, F.TableColumnSortComparator == Never, T.TableRowValue == F.TableRowValue { _ConditionalContent(.no(second)) }
    public static func buildBlock<C0: TableColumnContent, C1: TableColumnContent>(_ c0: C0, _ c1: C1) -> TupleTableColumnContent<RowValue, Sort, (C0, C1)>
    where RowValue == C0.TableRowValue, C0.TableRowValue == C1.TableRowValue { .init(value: (c0, c1), parts: { [c0._parts, c1._parts].flatMap(\.self) }) }
    public static func buildBlock<C0: TableColumnContent, C1: TableColumnContent, C2: TableColumnContent>(_ c0: C0, _ c1: C1, _ c2: C2) -> TupleTableColumnContent<RowValue, Sort, (C0, C1, C2)>
    where RowValue == C0.TableRowValue, C0.TableRowValue == C1.TableRowValue, C0.TableRowValue == C2.TableRowValue { .init(value: (c0, c1, c2), parts: { [c0._parts, c1._parts, c2._parts].flatMap(\.self) }) }
    public static func buildBlock<C0: TableColumnContent, C1: TableColumnContent, C2: TableColumnContent, C3: TableColumnContent>(_ c0: C0, _ c1: C1, _ c2: C2, _ c3: C3) -> TupleTableColumnContent<RowValue, Sort, (C0, C1, C2, C3)>
    where RowValue == C0.TableRowValue, C0.TableRowValue == C1.TableRowValue, C0.TableRowValue == C2.TableRowValue, C0.TableRowValue == C3.TableRowValue { .init(value: (c0, c1, c2, c3), parts: { [c0._parts, c1._parts, c2._parts, c3._parts].flatMap(\.self) }) }
    public static func buildBlock<C0: TableColumnContent, C1: TableColumnContent, C2: TableColumnContent, C3: TableColumnContent, C4: TableColumnContent>(_ c0: C0, _ c1: C1, _ c2: C2, _ c3: C3, _ c4: C4) -> TupleTableColumnContent<RowValue, Sort, (C0, C1, C2, C3, C4)>
    where RowValue == C0.TableRowValue, C0.TableRowValue == C1.TableRowValue, C0.TableRowValue == C2.TableRowValue, C0.TableRowValue == C3.TableRowValue, C0.TableRowValue == C4.TableRowValue { .init(value: (c0, c1, c2, c3, c4), parts: { [c0._parts, c1._parts, c2._parts, c3._parts, c4._parts].flatMap(\.self) }) }
    public static func buildBlock<C0: TableColumnContent, C1: TableColumnContent, C2: TableColumnContent, C3: TableColumnContent, C4: TableColumnContent, C5: TableColumnContent>(_ c0: C0, _ c1: C1, _ c2: C2, _ c3: C3, _ c4: C4, _ c5: C5) -> TupleTableColumnContent<RowValue, Sort, (C0, C1, C2, C3, C4, C5)>
    where RowValue == C0.TableRowValue, C0.TableRowValue == C1.TableRowValue, C0.TableRowValue == C2.TableRowValue, C0.TableRowValue == C3.TableRowValue, C0.TableRowValue == C4.TableRowValue, C0.TableRowValue == C5.TableRowValue { .init(value: (c0, c1, c2, c3, c4, c5), parts: { [c0._parts, c1._parts, c2._parts, c3._parts, c4._parts, c5._parts].flatMap(\.self) }) }
    public static func buildBlock<C0: TableColumnContent, C1: TableColumnContent, C2: TableColumnContent, C3: TableColumnContent, C4: TableColumnContent, C5: TableColumnContent, C6: TableColumnContent>(_ c0: C0, _ c1: C1, _ c2: C2, _ c3: C3, _ c4: C4, _ c5: C5, _ c6: C6) -> TupleTableColumnContent<RowValue, Sort, (C0, C1, C2, C3, C4, C5, C6)>
    where RowValue == C0.TableRowValue, C0.TableRowValue == C1.TableRowValue, C0.TableRowValue == C2.TableRowValue, C0.TableRowValue == C3.TableRowValue, C0.TableRowValue == C4.TableRowValue, C0.TableRowValue == C5.TableRowValue, C0.TableRowValue == C6.TableRowValue { .init(value: (c0, c1, c2, c3, c4, c5, c6), parts: { [c0._parts, c1._parts, c2._parts, c3._parts, c4._parts, c5._parts, c6._parts].flatMap(\.self) }) }
    public static func buildBlock<C0: TableColumnContent, C1: TableColumnContent, C2: TableColumnContent, C3: TableColumnContent, C4: TableColumnContent, C5: TableColumnContent, C6: TableColumnContent, C7: TableColumnContent>(_ c0: C0, _ c1: C1, _ c2: C2, _ c3: C3, _ c4: C4, _ c5: C5, _ c6: C6, _ c7: C7) -> TupleTableColumnContent<RowValue, Sort, (C0, C1, C2, C3, C4, C5, C6, C7)>
    where RowValue == C0.TableRowValue, C0.TableRowValue == C1.TableRowValue, C0.TableRowValue == C2.TableRowValue, C0.TableRowValue == C3.TableRowValue, C0.TableRowValue == C4.TableRowValue, C0.TableRowValue == C5.TableRowValue, C0.TableRowValue == C6.TableRowValue, C0.TableRowValue == C7.TableRowValue { .init(value: (c0, c1, c2, c3, c4, c5, c6, c7), parts: { [c0._parts, c1._parts, c2._parts, c3._parts, c4._parts, c5._parts, c6._parts, c7._parts].flatMap(\.self) }) }
    public static func buildBlock<C0: TableColumnContent, C1: TableColumnContent, C2: TableColumnContent, C3: TableColumnContent, C4: TableColumnContent, C5: TableColumnContent, C6: TableColumnContent, C7: TableColumnContent, C8: TableColumnContent>(_ c0: C0, _ c1: C1, _ c2: C2, _ c3: C3, _ c4: C4, _ c5: C5, _ c6: C6, _ c7: C7, _ c8: C8) -> TupleTableColumnContent<RowValue, Sort, (C0, C1, C2, C3, C4, C5, C6, C7, C8)>
    where RowValue == C0.TableRowValue, C0.TableRowValue == C1.TableRowValue, C0.TableRowValue == C2.TableRowValue, C0.TableRowValue == C3.TableRowValue, C0.TableRowValue == C4.TableRowValue, C0.TableRowValue == C5.TableRowValue, C0.TableRowValue == C6.TableRowValue, C0.TableRowValue == C7.TableRowValue, C0.TableRowValue == C8.TableRowValue { .init(value: (c0, c1, c2, c3, c4, c5, c6, c7, c8), parts: { [c0._parts, c1._parts, c2._parts, c3._parts, c4._parts, c5._parts, c6._parts, c7._parts, c8._parts].flatMap(\.self) }) }
    public static func buildBlock<C0: TableColumnContent, C1: TableColumnContent, C2: TableColumnContent, C3: TableColumnContent, C4: TableColumnContent, C5: TableColumnContent, C6: TableColumnContent, C7: TableColumnContent, C8: TableColumnContent, C9: TableColumnContent>(_ c0: C0, _ c1: C1, _ c2: C2, _ c3: C3, _ c4: C4, _ c5: C5, _ c6: C6, _ c7: C7, _ c8: C8, _ c9: C9) -> TupleTableColumnContent<RowValue, Sort, (C0, C1, C2, C3, C4, C5, C6, C7, C8, C9)>
    where RowValue == C0.TableRowValue, C0.TableRowValue == C1.TableRowValue, C0.TableRowValue == C2.TableRowValue, C0.TableRowValue == C3.TableRowValue, C0.TableRowValue == C4.TableRowValue, C0.TableRowValue == C5.TableRowValue, C0.TableRowValue == C6.TableRowValue, C0.TableRowValue == C7.TableRowValue, C0.TableRowValue == C8.TableRowValue, C0.TableRowValue == C9.TableRowValue { .init(value: (c0, c1, c2, c3, c4, c5, c6, c7, c8, c9), parts: { [c0._parts, c1._parts, c2._parts, c3._parts, c4._parts, c5._parts, c6._parts, c7._parts, c8._parts, c9._parts].flatMap(\.self) }) }
}
public struct TupleTableColumnContent<RowValue: Identifiable, Sort: SortComparator, T>: TableColumnContent {
    public typealias TableRowValue = RowValue
    public typealias TableColumnSortComparator = Sort
    public typealias TableColumnBody = Never
    nonisolated(unsafe) public var value: T
    nonisolated(unsafe) fileprivate let parts: @MainActor () -> [_TableColumnPart<RowValue>]
    nonisolated fileprivate init(value: T, parts: @escaping @MainActor () -> [_TableColumnPart<RowValue>]) { (self.value, self.parts) = (value, parts) }
    public var _parts: [_TableColumnPart<RowValue>] { parts() }
}

@resultBuilder public struct TableRowBuilder<Value: Identifiable> {
    public static func buildExpression<Content: TableRowContent>(_ content: Content) -> Content where Value == Content.TableRowValue { content }
    public static func buildBlock<C: TableRowContent>(_ content: C) -> C where Value == C.TableRowValue { content }
    public static func buildIf<C: TableRowContent>(_ content: C?) -> C? where Value == C.TableRowValue { content }
    public static func buildEither<T: TableRowContent, F: TableRowContent>(first: T) -> _ConditionalContent<T, F> where Value == T.TableRowValue, T.TableRowValue == F.TableRowValue { _ConditionalContent(.yes(first)) }
    public static func buildEither<T: TableRowContent, F: TableRowContent>(second: F) -> _ConditionalContent<T, F> where Value == T.TableRowValue, T.TableRowValue == F.TableRowValue { _ConditionalContent(.no(second)) }
    public static func buildBlock<C0: TableRowContent, C1: TableRowContent>(_ c0: C0, _ c1: C1) -> TupleTableRowContent<Value, (C0, C1)>
    where Value == C0.TableRowValue, C0.TableRowValue == C1.TableRowValue { .init(value: (c0, c1), parts: { columns in [c0._rows(columns), c1._rows(columns)] }) }
    public static func buildBlock<C0: TableRowContent, C1: TableRowContent, C2: TableRowContent>(_ c0: C0, _ c1: C1, _ c2: C2) -> TupleTableRowContent<Value, (C0, C1, C2)>
    where Value == C0.TableRowValue, C0.TableRowValue == C1.TableRowValue, C0.TableRowValue == C2.TableRowValue { .init(value: (c0, c1, c2), parts: { columns in [c0._rows(columns), c1._rows(columns), c2._rows(columns)] }) }
    public static func buildBlock<C0: TableRowContent, C1: TableRowContent, C2: TableRowContent, C3: TableRowContent>(_ c0: C0, _ c1: C1, _ c2: C2, _ c3: C3) -> TupleTableRowContent<Value, (C0, C1, C2, C3)>
    where Value == C0.TableRowValue, C0.TableRowValue == C1.TableRowValue, C0.TableRowValue == C2.TableRowValue, C0.TableRowValue == C3.TableRowValue { .init(value: (c0, c1, c2, c3), parts: { columns in [c0._rows(columns), c1._rows(columns), c2._rows(columns), c3._rows(columns)] }) }
    public static func buildBlock<C0: TableRowContent, C1: TableRowContent, C2: TableRowContent, C3: TableRowContent, C4: TableRowContent>(_ c0: C0, _ c1: C1, _ c2: C2, _ c3: C3, _ c4: C4) -> TupleTableRowContent<Value, (C0, C1, C2, C3, C4)>
    where Value == C0.TableRowValue, C0.TableRowValue == C1.TableRowValue, C0.TableRowValue == C2.TableRowValue, C0.TableRowValue == C3.TableRowValue, C0.TableRowValue == C4.TableRowValue { .init(value: (c0, c1, c2, c3, c4), parts: { columns in [c0._rows(columns), c1._rows(columns), c2._rows(columns), c3._rows(columns), c4._rows(columns)] }) }
    public static func buildBlock<C0: TableRowContent, C1: TableRowContent, C2: TableRowContent, C3: TableRowContent, C4: TableRowContent, C5: TableRowContent>(_ c0: C0, _ c1: C1, _ c2: C2, _ c3: C3, _ c4: C4, _ c5: C5) -> TupleTableRowContent<Value, (C0, C1, C2, C3, C4, C5)>
    where Value == C0.TableRowValue, C0.TableRowValue == C1.TableRowValue, C0.TableRowValue == C2.TableRowValue, C0.TableRowValue == C3.TableRowValue, C0.TableRowValue == C4.TableRowValue, C0.TableRowValue == C5.TableRowValue { .init(value: (c0, c1, c2, c3, c4, c5), parts: { columns in [c0._rows(columns), c1._rows(columns), c2._rows(columns), c3._rows(columns), c4._rows(columns), c5._rows(columns)] }) }
    public static func buildBlock<C0: TableRowContent, C1: TableRowContent, C2: TableRowContent, C3: TableRowContent, C4: TableRowContent, C5: TableRowContent, C6: TableRowContent>(_ c0: C0, _ c1: C1, _ c2: C2, _ c3: C3, _ c4: C4, _ c5: C5, _ c6: C6) -> TupleTableRowContent<Value, (C0, C1, C2, C3, C4, C5, C6)>
    where Value == C0.TableRowValue, C0.TableRowValue == C1.TableRowValue, C0.TableRowValue == C2.TableRowValue, C0.TableRowValue == C3.TableRowValue, C0.TableRowValue == C4.TableRowValue, C0.TableRowValue == C5.TableRowValue, C0.TableRowValue == C6.TableRowValue { .init(value: (c0, c1, c2, c3, c4, c5, c6), parts: { columns in [c0._rows(columns), c1._rows(columns), c2._rows(columns), c3._rows(columns), c4._rows(columns), c5._rows(columns), c6._rows(columns)] }) }
    public static func buildBlock<C0: TableRowContent, C1: TableRowContent, C2: TableRowContent, C3: TableRowContent, C4: TableRowContent, C5: TableRowContent, C6: TableRowContent, C7: TableRowContent>(_ c0: C0, _ c1: C1, _ c2: C2, _ c3: C3, _ c4: C4, _ c5: C5, _ c6: C6, _ c7: C7) -> TupleTableRowContent<Value, (C0, C1, C2, C3, C4, C5, C6, C7)>
    where Value == C0.TableRowValue, C0.TableRowValue == C1.TableRowValue, C0.TableRowValue == C2.TableRowValue, C0.TableRowValue == C3.TableRowValue, C0.TableRowValue == C4.TableRowValue, C0.TableRowValue == C5.TableRowValue, C0.TableRowValue == C6.TableRowValue, C0.TableRowValue == C7.TableRowValue { .init(value: (c0, c1, c2, c3, c4, c5, c6, c7), parts: { columns in [c0._rows(columns), c1._rows(columns), c2._rows(columns), c3._rows(columns), c4._rows(columns), c5._rows(columns), c6._rows(columns), c7._rows(columns)] }) }
    public static func buildBlock<C0: TableRowContent, C1: TableRowContent, C2: TableRowContent, C3: TableRowContent, C4: TableRowContent, C5: TableRowContent, C6: TableRowContent, C7: TableRowContent, C8: TableRowContent>(_ c0: C0, _ c1: C1, _ c2: C2, _ c3: C3, _ c4: C4, _ c5: C5, _ c6: C6, _ c7: C7, _ c8: C8) -> TupleTableRowContent<Value, (C0, C1, C2, C3, C4, C5, C6, C7, C8)>
    where Value == C0.TableRowValue, C0.TableRowValue == C1.TableRowValue, C0.TableRowValue == C2.TableRowValue, C0.TableRowValue == C3.TableRowValue, C0.TableRowValue == C4.TableRowValue, C0.TableRowValue == C5.TableRowValue, C0.TableRowValue == C6.TableRowValue, C0.TableRowValue == C7.TableRowValue, C0.TableRowValue == C8.TableRowValue { .init(value: (c0, c1, c2, c3, c4, c5, c6, c7, c8), parts: { columns in [c0._rows(columns), c1._rows(columns), c2._rows(columns), c3._rows(columns), c4._rows(columns), c5._rows(columns), c6._rows(columns), c7._rows(columns), c8._rows(columns)] }) }
    public static func buildBlock<C0: TableRowContent, C1: TableRowContent, C2: TableRowContent, C3: TableRowContent, C4: TableRowContent, C5: TableRowContent, C6: TableRowContent, C7: TableRowContent, C8: TableRowContent, C9: TableRowContent>(_ c0: C0, _ c1: C1, _ c2: C2, _ c3: C3, _ c4: C4, _ c5: C5, _ c6: C6, _ c7: C7, _ c8: C8, _ c9: C9) -> TupleTableRowContent<Value, (C0, C1, C2, C3, C4, C5, C6, C7, C8, C9)>
    where Value == C0.TableRowValue, C0.TableRowValue == C1.TableRowValue, C0.TableRowValue == C2.TableRowValue, C0.TableRowValue == C3.TableRowValue, C0.TableRowValue == C4.TableRowValue, C0.TableRowValue == C5.TableRowValue, C0.TableRowValue == C6.TableRowValue, C0.TableRowValue == C7.TableRowValue, C0.TableRowValue == C8.TableRowValue, C0.TableRowValue == C9.TableRowValue { .init(value: (c0, c1, c2, c3, c4, c5, c6, c7, c8, c9), parts: { columns in [c0._rows(columns), c1._rows(columns), c2._rows(columns), c3._rows(columns), c4._rows(columns), c5._rows(columns), c6._rows(columns), c7._rows(columns), c8._rows(columns), c9._rows(columns)] }) }
}
public struct TupleTableRowContent<Value: Identifiable, T>: TableRowContent {
    public typealias TableRowValue = Value
    public typealias TableRowBody = Never
    nonisolated(unsafe) public var value: T
    nonisolated(unsafe) fileprivate let parts: @MainActor (_TableColumns<Value>) -> [AnyView]
    nonisolated fileprivate init(value: T, parts: @escaping @MainActor (_TableColumns<Value>) -> [AnyView]) { (self.value, self.parts) = (value, parts) }
    public func _rows(_ columns: _TableColumns<Value>) -> AnyView {
        let rows = parts(columns)
        return AnyView(ForEach(rows.indices, id: \.self) { rows[$0] })
    }
}
