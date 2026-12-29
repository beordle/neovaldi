import Foundation

/// A mark along a slider, with a text below it.
public struct SliderTick<V: BinaryFloatingPoint>: SliderTickContent, Identifiable {
    /// Its value: two at one place are one.
    public struct ID: Hashable { let value: V }
    public typealias Value = V
    let value: V
    let label: AnyView?
    public var id: ID { ID(value: value) }
    public var body: CollectionOfOne<SliderTick<V>> { CollectionOfOne(self) }
    public init(_ value: V) { (self.value, label) = (value, nil) }
    public init(_ titleKey: LocalizedStringKey, _ value: V) { (self.value, label) = (value, AnyView(Text(titleKey))) }
    @_disfavoredOverload
    public init<S: StringProtocol>(_ title: S, _ value: V) { (self.value, label) = (value, AnyView(Text(title))) }
    public init(_ value: V, @ViewBuilder label: () -> some View) { (self.value, self.label) = (value, AnyView(label())) }
}
public protocol SliderTickContent<Value> {
    associatedtype Value: BinaryFloatingPoint
    associatedtype Body: RandomAccessCollection where Body.Element == SliderTick<Value>
    var body: Body { get }
}
struct SliderTicks<V: BinaryFloatingPoint>: SliderTickContent {
    typealias Value = V
    var body: [SliderTick<V>]
    /// A generic function cannot say of two contents that their values are the same but by a list of what each of them has.
    init(_ parts: [any SliderTickContent<V>]) { body = parts.flatMap { Self.list($0) } }
    private static func list<C: SliderTickContent>(_ content: C) -> [SliderTick<V>] where C.Value == V { Array(content.body) }
}
extension _ConditionalContent: SliderTickContent where TrueContent: SliderTickContent, FalseContent: SliderTickContent, TrueContent.Body == FalseContent.Body {
    public typealias Value = TrueContent.Value
    public var body: TrueContent.Body { switch storage { case .yes(let content): content.body; case .no(let content): content.body } }
}
public struct SliderTickContentForEach<Data: RandomAccessCollection, ID: Hashable, Content: SliderTickContent>: SliderTickContent {
    public typealias Value = Content.Value
    private let data: Data
    private let content: (Data.Element) -> Content
    public var body: [SliderTick<Content.Value>] { data.flatMap { content($0).body } }
    nonisolated public init<V>(_ data: Data, @SliderTickBuilder<V> content: @escaping (Data.Element) -> Content) where ID == V.ID, V: Identifiable, V == Data.Element, Data.Element == Content.Value {
        (self.data, self.content) = (data, content)
    }
    nonisolated public init<V>(_ data: Range<Int>, @SliderTickBuilder<V> content: @escaping (Range<Int>.Element) -> Content) where Data == Range<Int>, V == Content.Value, ID == Int {
        (self.data, self.content) = (data, content)
    }
    nonisolated public init<V>(_ data: Data, id: KeyPath<Data.Element, ID>, @SliderTickBuilder<V> content: @escaping (Data.Element) -> Content) where V == Data.Element, Data.Element == Content.Value {
        (self.data, self.content) = (data, content)
    }
}

@resultBuilder public struct SliderTickBuilder<V: BinaryFloatingPoint> {
    public static func buildExpression(_ content: some SliderTickContent<V>) -> some SliderTickContent<V> { content }
    public static func buildIf(_ content: (some SliderTickContent<V>)?) -> some SliderTickContent<V> { SliderTicks<V>(content.map { [$0] } ?? []) }
    public static func buildEither<T, F>(first: T) -> _ConditionalContent<T, F> where V == T.Value, T: SliderTickContent, F: SliderTickContent, T.Body == F.Body { _ConditionalContent(.yes(first)) }
    public static func buildEither<T, F>(second: F) -> _ConditionalContent<T, F> where V == T.Value, T: SliderTickContent, F: SliderTickContent, T.Body == F.Body { _ConditionalContent(.no(second)) }
    public static func buildBlock() -> some SliderTickContent<V> { SliderTicks<V>([]) }
    public static func buildBlock(_ content: some SliderTickContent<V>) -> some SliderTickContent<V> { content }
    public static func buildBlock<C0: SliderTickContent, C1: SliderTickContent>(_ c0: C0, _ c1: C1) -> some SliderTickContent<V>
    where V == C0.Value, C0.Value == C1.Value { SliderTicks<V>([c0, c1]) }
    public static func buildBlock<C0: SliderTickContent, C1: SliderTickContent, C2: SliderTickContent>(_ c0: C0, _ c1: C1, _ c2: C2) -> some SliderTickContent<V>
    where V == C0.Value, C0.Value == C1.Value, C1.Value == C2.Value { SliderTicks<V>([c0, c1, c2]) }
    public static func buildBlock<C0: SliderTickContent, C1: SliderTickContent, C2: SliderTickContent, C3: SliderTickContent>(_ c0: C0, _ c1: C1, _ c2: C2, _ c3: C3) -> some SliderTickContent<V>
    where V == C0.Value, C0.Value == C1.Value, C1.Value == C2.Value, C2.Value == C3.Value { SliderTicks<V>([c0, c1, c2, c3]) }
    public static func buildBlock<C0: SliderTickContent, C1: SliderTickContent, C2: SliderTickContent, C3: SliderTickContent, C4: SliderTickContent>(_ c0: C0, _ c1: C1, _ c2: C2, _ c3: C3, _ c4: C4) -> some SliderTickContent<V>
    where V == C0.Value, C0.Value == C1.Value, C1.Value == C2.Value, C2.Value == C3.Value, C3.Value == C4.Value { SliderTicks<V>([c0, c1, c2, c3, c4]) }
    public static func buildBlock<C0: SliderTickContent, C1: SliderTickContent, C2: SliderTickContent, C3: SliderTickContent, C4: SliderTickContent, C5: SliderTickContent>(_ c0: C0, _ c1: C1, _ c2: C2, _ c3: C3, _ c4: C4, _ c5: C5) -> some SliderTickContent<V>
    where V == C0.Value, C0.Value == C1.Value, C1.Value == C2.Value, C2.Value == C3.Value, C3.Value == C4.Value, C4.Value == C5.Value { SliderTicks<V>([c0, c1, c2, c3, c4, c5]) }
    public static func buildBlock<C0: SliderTickContent, C1: SliderTickContent, C2: SliderTickContent, C3: SliderTickContent, C4: SliderTickContent, C5: SliderTickContent, C6: SliderTickContent>(_ c0: C0, _ c1: C1, _ c2: C2, _ c3: C3, _ c4: C4, _ c5: C5, _ c6: C6) -> some SliderTickContent<V>
    where V == C0.Value, C0.Value == C1.Value, C1.Value == C2.Value, C2.Value == C3.Value, C3.Value == C4.Value, C4.Value == C5.Value, C5.Value == C6.Value { SliderTicks<V>([c0, c1, c2, c3, c4, c5, c6]) }
    public static func buildBlock<C0: SliderTickContent, C1: SliderTickContent, C2: SliderTickContent, C3: SliderTickContent, C4: SliderTickContent, C5: SliderTickContent, C6: SliderTickContent, C7: SliderTickContent>(_ c0: C0, _ c1: C1, _ c2: C2, _ c3: C3, _ c4: C4, _ c5: C5, _ c6: C6, _ c7: C7) -> some SliderTickContent<V>
    where V == C0.Value, C0.Value == C1.Value, C1.Value == C2.Value, C2.Value == C3.Value, C3.Value == C4.Value, C4.Value == C5.Value, C5.Value == C6.Value, C6.Value == C7.Value { SliderTicks<V>([c0, c1, c2, c3, c4, c5, c6, c7]) }
    public static func buildBlock<C0: SliderTickContent, C1: SliderTickContent, C2: SliderTickContent, C3: SliderTickContent, C4: SliderTickContent, C5: SliderTickContent, C6: SliderTickContent, C7: SliderTickContent, C8: SliderTickContent>(_ c0: C0, _ c1: C1, _ c2: C2, _ c3: C3, _ c4: C4, _ c5: C5, _ c6: C6, _ c7: C7, _ c8: C8) -> some SliderTickContent<V>
    where V == C0.Value, C0.Value == C1.Value, C1.Value == C2.Value, C2.Value == C3.Value, C3.Value == C4.Value, C4.Value == C5.Value, C5.Value == C6.Value, C6.Value == C7.Value, C7.Value == C8.Value { SliderTicks<V>([c0, c1, c2, c3, c4, c5, c6, c7, c8]) }
    public static func buildBlock<C0: SliderTickContent, C1: SliderTickContent, C2: SliderTickContent, C3: SliderTickContent, C4: SliderTickContent, C5: SliderTickContent, C6: SliderTickContent, C7: SliderTickContent, C8: SliderTickContent, C9: SliderTickContent>(_ c0: C0, _ c1: C1, _ c2: C2, _ c3: C3, _ c4: C4, _ c5: C5, _ c6: C6, _ c7: C7, _ c8: C8, _ c9: C9) -> some SliderTickContent<V>
    where V == C0.Value, C0.Value == C1.Value, C1.Value == C2.Value, C2.Value == C3.Value, C3.Value == C4.Value, C4.Value == C5.Value, C5.Value == C6.Value, C6.Value == C7.Value, C7.Value == C8.Value, C8.Value == C9.Value { SliderTicks<V>([c0, c1, c2, c3, c4, c5, c6, c7, c8, c9]) }
}
