import SwiftUI

/// What a chart shows: marks, and what is made of them.
@MainActor @preconcurrency public protocol ChartContent {
    associatedtype Body: ChartContent
    @ChartContentBuilder var body: Self.Body { get }
    func _collect(into marks: _MarkCollector)
}
extension ChartContent {
    public func _collect(into marks: _MarkCollector) { body._collect(into: marks) }
}
extension Never: ChartContent {
    public func _collect(into marks: _MarkCollector) {}
}
/// Content that brings its marks itself.
protocol MarkSource: ChartContent where Body == Never {}
extension MarkSource { public var body: Never { fatalError() } }

@resultBuilder public struct ChartContentBuilder {
    public static func buildExpression<Content: ChartContent>(_ content: Content) -> Content { content }
    public static func buildBlock() -> some ChartContent { SeveralContents([]) }
    public static func buildBlock<C: ChartContent>(_ content: C) -> C { content }
    @_disfavoredOverload public static func buildBlock<each C: ChartContent>(_ content: repeat each C) -> some ChartContent {
        var all: [any ChartContent] = []
        repeat all.append(each content)
        return SeveralContents(all)
    }
    public static func buildIf<T: ChartContent>(_ content: T?) -> T? { content }
    public static func buildEither<T1: ChartContent, T2: ChartContent>(first: T1) -> BuilderConditional<T1, T2> { BuilderConditional(.yes(first)) }
    public static func buildEither<T1: ChartContent, T2: ChartContent>(second: T2) -> BuilderConditional<T1, T2> { BuilderConditional(.no(second)) }
    public static func buildLimitedAvailability(_ content: some ChartContent) -> AnyChartContent { AnyChartContent(erasing: content) }
}
struct SeveralContents: MarkSource {
    nonisolated(unsafe) let contents: [any ChartContent]
    nonisolated init(_ contents: [any ChartContent]) { self.contents = contents }
    func _collect(into marks: _MarkCollector) { for content in contents { content._collect(into: marks) } }
}
/// One of two contents, whichever a condition chose.
public struct BuilderConditional<TrueContent, FalseContent> {
    enum Storage { case yes(TrueContent), no(FalseContent) }
    let storage: Storage
    nonisolated init(_ storage: Storage) { self.storage = storage }
}
extension BuilderConditional: ChartContent where TrueContent: ChartContent, FalseContent: ChartContent {
    public typealias Body = Never
    public var body: Never { fatalError() }
    public func _collect(into marks: _MarkCollector) {
        switch storage {
        case .yes(let content): content._collect(into: marks)
        case .no(let content): content._collect(into: marks)
        }
    }
}
extension Optional: ChartContent where Wrapped: ChartContent {
    public typealias Body = Never
    public var body: Never { fatalError() }
    public func _collect(into marks: _MarkCollector) { self?._collect(into: marks) }
}
@MainActor @preconcurrency public struct AnyChartContent: ChartContent {
    nonisolated(unsafe) let content: any ChartContent
    nonisolated public init(_ content: any ChartContent) { self.content = (content as? AnyChartContent)?.content ?? content }
    nonisolated public init(erasing content: some ChartContent) { self.init(content) }
    public var body: Never { fatalError() }
    public func _collect(into marks: _MarkCollector) { content._collect(into: marks) }
}
/// Several contents that are changed as one.
@MainActor @preconcurrency public struct Plot<Content: ChartContent>: ChartContent {
    nonisolated(unsafe) let content: Content
    nonisolated public init(@ChartContentBuilder content: () -> Content) { self.content = content() }
    public var body: Never { fatalError() }
    public func _collect(into marks: _MarkCollector) { content._collect(into: marks) }
}

extension ForEach: ChartContent where Content: ChartContent {
    public typealias Body = Never
    public var body: Never { fatalError() }
    public func _collect(into marks: _MarkCollector) { for element in data { content(element)._collect(into: marks) } }

    nonisolated public init(_ data: Data, @ChartContentBuilder content: @escaping (Data.Element) -> Content) where Data.Element: Identifiable, ID == Data.Element.ID { self.init(data: data, content: content) { $0.id } }
    nonisolated public init(_ data: Data, id: KeyPath<Data.Element, ID>, @ChartContentBuilder content: @escaping (Data.Element) -> Content) { self.init(data: data, content: content) { $0[keyPath: id] } }
    nonisolated public init(_ data: Range<Int>, @ChartContentBuilder content: @escaping (Int) -> Content) where Data == Range<Int>, ID == Int { self.init(data: data, content: content) { $0 } }
}

/// Content with something done to each of its marks.
struct ChangedContent<Content: ChartContent>: MarkSource {
    nonisolated(unsafe) let content: Content
    nonisolated(unsafe) let change: (inout Mark) -> Void
    nonisolated init(_ content: Content, _ change: @escaping (inout Mark) -> Void) { (self.content, self.change) = (content, change) }
    func _collect(into marks: _MarkCollector) { marks.change(content, change) }
}
/// Content with an effect on all of its marks together.
struct LayeredContent<Content: ChartContent>: MarkSource {
    nonisolated(unsafe) let content: Content
    nonisolated(unsafe) let effect: @MainActor (_MarkCollector) -> Layer.Effect
    nonisolated init(_ content: Content, _ effect: @escaping @MainActor (_MarkCollector) -> Layer.Effect) { (self.content, self.effect) = (content, effect) }
    func _collect(into marks: _MarkCollector) { marks.surround(content, effect) }
}
