import SwiftUI

// MARK: What stands at one value

/// A line, a tick or a label at one value of an axis.
@preconcurrency public protocol AxisMark { func _parts() -> [_AxisPart] }
public struct _AxisPart {
    struct Label {
        enum Content { case value, format((_Datum, Locale) -> String?), view(AnyView) }
        var content = Content.value
        var isCentered: Bool?, anchor: UnitPoint?, alignment: Alignment?, collision = AxisValueLabelCollisionResolution.automatic
        var takesRoom = true, orientation = AxisValueLabelOrientation.automatic, horizontalSpacing: CGFloat?, verticalSpacing: CGFloat?
    }
    enum Kind { case grid(isCentered: Bool, StrokeStyle?), tick(isCentered: Bool, AxisTick.Length, StrokeStyle?), label(Label) }
    var kind: Kind
    var style: StyleBox?, font: Font?
    var offset = CGSize.zero
    init(_ kind: Kind) { self.kind = kind }
}
extension Never: AxisMark { public func _parts() -> [_AxisPart] { [] } }

struct ChangedAxisMark<Content: AxisMark>: AxisMark {
    let content: Content
    let change: (inout _AxisPart) -> Void
    func _parts() -> [_AxisPart] { content._parts().map { var part = $0; change(&part); return part } }
}
extension AxisMark {
    /// For all in it that has no font of its own.
    public func font(_ font: Font?) -> some AxisMark { ChangedAxisMark(content: self) { $0.font = $0.font ?? font } }
    public func foregroundStyle<S: ShapeStyle>(_ style: S) -> some AxisMark {
        let box = StyleBox(style)
        return ChangedAxisMark(content: self) { if $0.style == nil { $0.style = box } }
    }
    public func offset(_ offset: CGSize) -> some AxisMark { ChangedAxisMark(content: self) { $0.offset = CGSize(width: $0.offset.width + offset.width, height: $0.offset.height + offset.height) } }
    public func offset(x: CGFloat = 0, y: CGFloat = 0) -> some AxisMark { offset(CGSize(width: x, height: y)) }
}

/// Across the plot.
public struct AxisGridLine: AxisMark {
    let isCentered: Bool, stroke: StrokeStyle?
    public init(centered: Bool? = nil, stroke: StrokeStyle? = nil) { (isCentered, self.stroke) = (centered ?? false, stroke) }
    public func _parts() -> [_AxisPart] { [.init(.grid(isCentered: isCentered, stroke))] }
}
/// From the plot towards the label.
public struct AxisTick: AxisMark {
    public struct Length: Hashable, Sendable, CustomStringConvertible {
        enum Kind: Hashable { case automatic, fixed(CGFloat), label(CGFloat), longestLabel(CGFloat) }
        let kind: Kind
        public static var automatic: Length { Self(kind: .automatic) }
        public static var label: Length { label() }
        public static func label(extendPastBy: CGFloat = 0) -> Length { Self(kind: .label(extendPastBy)) }
        public static var longestLabel: Length { longestLabel() }
        public static func longestLabel(extendPastBy: CGFloat = 0) -> Length { Self(kind: .longestLabel(extendPastBy)) }
        public var description: String { "\(kind)" }
    }
    let isCentered: Bool, length: Length, stroke: StrokeStyle?
    public init(centered: Bool? = nil, length: AxisTick.Length = .automatic, stroke: StrokeStyle? = nil) { (isCentered, self.length, self.stroke) = (centered ?? false, length, stroke) }
    public init(centered: Bool? = nil, length: CGFloat, stroke: StrokeStyle? = nil) { self.init(centered: centered, length: Length(kind: .fixed(length)), stroke: stroke) }
    public func _parts() -> [_AxisPart] { [.init(.tick(isCentered: isCentered, length, stroke))] }
}

public struct AxisValueLabelOrientation: Hashable, Sendable, CustomStringConvertible {
    enum Way { case automatic, horizontal, vertical, verticalReversed }
    let way: Way
    public static var automatic: Self { Self(way: .automatic) }
    public static var horizontal: Self { Self(way: .horizontal) }
    /// Read from top to bottom.
    public static var vertical: Self { Self(way: .vertical) }
    /// Read from bottom to top.
    public static var verticalReversed: Self { Self(way: .verticalReversed) }
    public var description: String { "\(way)" }
}
/// What is done with labels that have no room beside each other.
public struct AxisValueLabelCollisionResolution: Hashable, Sendable, CustomStringConvertible {
    enum Way: Hashable { case automatic, greedy(priority: Double, spacing: CGFloat?), truncate, disabled }
    let way: Way
    public static var automatic: Self { Self(way: .automatic) }
    public static var greedy: Self { greedy() }
    /// Those are shown that do not overlap one that is shown already, the most important first.
    public static func greedy(priority: Double = 0, minimumSpacing: CGFloat? = nil) -> Self { Self(way: .greedy(priority: priority, spacing: minimumSpacing)) }
    public static var truncate: Self { Self(way: .truncate) }
    public static var disabled: Self { Self(way: .disabled) }
    public var description: String { "\(way)" }
}
public struct AxisValueLabel<Content: View>: AxisMark {
    var label: _AxisPart.Label
    public func _parts() -> [_AxisPart] { [.init(.label(label))] }
    private init(_ content: _AxisPart.Label.Content, _ centered: Bool?, _ anchor: UnitPoint?, _ alignment: Alignment?, _ collision: AxisValueLabelCollisionResolution, _ offsetsMarks: Bool?,
                 _ orientation: AxisValueLabelOrientation, _ horizontal: CGFloat?, _ vertical: CGFloat?) {
        label = .init(content: content, isCentered: centered, anchor: anchor, alignment: alignment, collision: collision, takesRoom: offsetsMarks ?? true, orientation: orientation,
                      horizontalSpacing: horizontal, verticalSpacing: vertical)
    }
    public init(centered: Bool? = nil, anchor: UnitPoint? = nil, multiLabelAlignment: Alignment? = nil, collisionResolution: AxisValueLabelCollisionResolution = .automatic, offsetsMarks: Bool? = nil,
                orientation: AxisValueLabelOrientation = .automatic, horizontalSpacing: CGFloat? = nil, verticalSpacing: CGFloat? = nil, @ViewBuilder content: () -> Content) {
        self.init(.view(AnyView(content())), centered, anchor, multiLabelAlignment, collisionResolution, offsetsMarks, orientation, horizontalSpacing, verticalSpacing)
    }
}
extension AxisValueLabel where Content == Never {
    public init(centered: Bool? = nil, anchor: UnitPoint? = nil, multiLabelAlignment: Alignment? = nil, collisionResolution: AxisValueLabelCollisionResolution = .automatic, offsetsMarks: Bool? = nil,
                orientation: AxisValueLabelOrientation = .automatic, horizontalSpacing: CGFloat? = nil, verticalSpacing: CGFloat? = nil) {
        self.init(.value, centered, anchor, multiLabelAlignment, collisionResolution, offsetsMarks, orientation, horizontalSpacing, verticalSpacing)
    }
    public init<Format: FormatStyle>(format: Format, centered: Bool? = nil, anchor: UnitPoint? = nil, multiLabelAlignment: Alignment? = nil, collisionResolution: AxisValueLabelCollisionResolution = .automatic,
                                     offsetsMarks: Bool? = nil, orientation: AxisValueLabelOrientation = .automatic, horizontalSpacing: CGFloat? = nil, verticalSpacing: CGFloat? = nil)
    where Format.FormatInput: Plottable, Format.FormatOutput == String {
        self.init(.format(format.text), centered, anchor, multiLabelAlignment, collisionResolution, offsetsMarks, orientation, horizontalSpacing, verticalSpacing)
    }
}
extension AxisValueLabel where Content == Text {
    public init(_ titleKey: LocalizedStringKey, centered: Bool? = nil, anchor: UnitPoint? = nil, multiLabelAlignment: Alignment? = nil, collisionResolution: AxisValueLabelCollisionResolution = .automatic,
                offsetsMarks: Bool? = nil, orientation: AxisValueLabelOrientation = .automatic, horizontalSpacing: CGFloat? = nil, verticalSpacing: CGFloat? = nil) {
        self.init(.view(AnyView(Text(titleKey))), centered, anchor, multiLabelAlignment, collisionResolution, offsetsMarks, orientation, horizontalSpacing, verticalSpacing)
    }
    @_disfavoredOverload public init(_ titleResource: LocalizedStringResource, centered: Bool? = nil, anchor: UnitPoint? = nil, multiLabelAlignment: Alignment? = nil,
                                     collisionResolution: AxisValueLabelCollisionResolution = .automatic, offsetsMarks: Bool? = nil, orientation: AxisValueLabelOrientation = .automatic,
                                     horizontalSpacing: CGFloat? = nil, verticalSpacing: CGFloat? = nil) {
        self.init(.view(AnyView(Text(titleResource))), centered, anchor, multiLabelAlignment, collisionResolution, offsetsMarks, orientation, horizontalSpacing, verticalSpacing)
    }
    @_disfavoredOverload public init<S: StringProtocol>(_ title: S, centered: Bool? = nil, anchor: UnitPoint? = nil, multiLabelAlignment: Alignment? = nil,
                                                        collisionResolution: AxisValueLabelCollisionResolution = .automatic, offsetsMarks: Bool? = nil, orientation: AxisValueLabelOrientation = .automatic,
                                                        horizontalSpacing: CGFloat? = nil, verticalSpacing: CGFloat? = nil) {
        self.init(.view(AnyView(Text(title))), centered, anchor, multiLabelAlignment, collisionResolution, offsetsMarks, orientation, horizontalSpacing, verticalSpacing)
    }
}
extension FormatStyle where FormatInput: Plottable, FormatOutput == String {
    /// A whole number may be asked of a scale that has others: those have no label.
    func text(_ datum: _Datum, _ locale: Locale) -> String? { FormatInput(datum).map(self.locale(locale).format) }
}

public struct AnyAxisMark: AxisMark {
    let content: any AxisMark
    public init(_ content: any AxisMark) { self.content = content }
    public init(erasing content: some AxisMark) { self.content = content }
    public func _parts() -> [_AxisPart] { content._parts() }
}
struct SeveralAxisMarks: AxisMark {
    let contents: [any AxisMark]
    func _parts() -> [_AxisPart] { contents.flatMap { $0._parts() } }
}
extension BuilderConditional: AxisMark where TrueContent: AxisMark, FalseContent: AxisMark {
    public func _parts() -> [_AxisPart] { switch storage { case .yes(let content): content._parts(); case .no(let content): content._parts() } }
}
extension Optional: AxisMark where Wrapped: AxisMark { public func _parts() -> [_AxisPart] { self?._parts() ?? [] } }
@resultBuilder public struct AxisMarkBuilder {
    public static func buildExpression<Content: AxisMark>(_ content: Content) -> Content { content }
    public static func buildBlock() -> some AxisMark { SeveralAxisMarks(contents: []) }
    public static func buildBlock<T: AxisMark>(_ content: T) -> T { content }
    @_disfavoredOverload public static func buildBlock<each T: AxisMark>(_ content: repeat each T) -> some AxisMark {
        var all: [any AxisMark] = []
        repeat all.append(each content)
        return SeveralAxisMarks(contents: all)
    }
    public static func buildIf<T: AxisMark>(_ content: T?) -> T? { content }
    public static func buildEither<T1: AxisMark, T2: AxisMark>(first: T1) -> BuilderConditional<T1, T2> { BuilderConditional(.yes(first)) }
    public static func buildEither<T1: AxisMark, T2: AxisMark>(second: T2) -> BuilderConditional<T1, T2> { BuilderConditional(.no(second)) }
    public static func buildLimitedAvailability<Content: AxisMark>(_ content: Content) -> AnyAxisMark { AnyAxisMark(erasing: content) }
}

// MARK: The marks of an axis

public struct AxisValue: Sendable {
    let datum: _Datum
    public let index: Int
    public let count: Int
    /// Of a number a type without fractions gets the whole part.
    public func `as`<P: Plottable>(_ type: P.Type) -> P? {
        if let value = P(datum) { return value }
        if case .number(let number) = datum { return P(.number(number.rounded(.towardZero))) }
        return nil
    }
}
/// Which values an axis marks.
public struct AxisMarkValues: Sendable, CustomStringConvertible {
    enum Kind: Sendable {
        case automatic(minimumStride: Double?, desiredCount: Int?)
        case stride(Double)
        case units(Calendar.Component, Int, Calendar?)
        case values([_Datum])
    }
    let kind: Kind
    var roundsLower: Bool?, roundsUpper: Bool?
    public var description: String { "\(kind)" }
    public static var automatic: AxisMarkValues { automatic() }
    public static func automatic(desiredCount: Int? = nil, roundLowerBound: Bool? = nil, roundUpperBound: Bool? = nil) -> AxisMarkValues {
        Self(kind: .automatic(minimumStride: nil, desiredCount: desiredCount), roundsLower: roundLowerBound, roundsUpper: roundUpperBound)
    }
    public static func automatic<P: BinaryFloatingPoint>(minimumStride: P, desiredCount: Int? = nil, roundLowerBound: Bool? = nil, roundUpperBound: Bool? = nil) -> AxisMarkValues {
        Self(kind: .automatic(minimumStride: Double(minimumStride), desiredCount: desiredCount), roundsLower: roundLowerBound, roundsUpper: roundUpperBound)
    }
    public static func stride<P: BinaryFloatingPoint>(by stepSize: P, roundLowerBound: Bool? = nil, roundUpperBound: Bool? = nil) -> AxisMarkValues {
        Self(kind: .stride(Double(stepSize)), roundsLower: roundLowerBound, roundsUpper: roundUpperBound)
    }
    public static func stride(by component: Calendar.Component, count: Int = 1, roundLowerBound: Bool? = nil, roundUpperBound: Bool? = nil, calendar: Calendar? = nil) -> AxisMarkValues {
        Self(kind: .units(component, count, calendar), roundsLower: roundLowerBound, roundsUpper: roundUpperBound)
    }
}
public struct AxisMarkPosition: Hashable, Sendable, CustomStringConvertible {
    enum Place { case automatic, leading, trailing, top, bottom }
    let place: Place
    public static var automatic: Self { Self(place: .automatic) }
    public static var leading: Self { Self(place: .leading) }
    public static var trailing: Self { Self(place: .trailing) }
    public static var top: Self { Self(place: .top) }
    public static var bottom: Self { Self(place: .bottom) }
    public var description: String { "\(place)" }
}
public struct AxisMarkPreset: Hashable, Sendable, CustomStringConvertible {
    enum Look { case automatic, extended, aligned, inset }
    let look: Look
    public static var automatic: Self { Self(look: .automatic) }
    /// The ticks go on beside the labels.
    public static var extended: Self { Self(look: .extended) }
    /// The first and the last label do not go beyond the plot.
    public static var aligned: Self { Self(look: .aligned) }
    /// The labels stand in the plot.
    public static var inset: Self { Self(look: .inset) }
    public var description: String { "\(look)" }
}

@preconcurrency public protocol AxisContent { func _groups() -> [_AxisGroup] }
public struct _AxisGroup {
    var preset: AxisMarkPreset, position: AxisMarkPosition, values: AxisMarkValues
    /// Nil for the usual ones.
    var content: ((AxisValue) -> [_AxisPart])?
    var format: ((_Datum, Locale) -> String?)?, stroke: StrokeStyle?
    var effects: [@MainActor (AnyView) -> AnyView] = []
}
public struct AxisMarks<Content: AxisMark>: AxisContent {
    let group: _AxisGroup
    public func _groups() -> [_AxisGroup] { [group] }
    public init(preset: AxisMarkPreset = .automatic, position: AxisMarkPosition = .automatic, values: AxisMarkValues = .automatic, @AxisMarkBuilder content: @escaping (AxisValue) -> Content) {
        group = .init(preset: preset, position: position, values: values, content: { content($0)._parts() })
    }
    public init(preset: AxisMarkPreset = .automatic, position: AxisMarkPosition = .automatic, values: AxisMarkValues = .automatic, @AxisMarkBuilder content: @escaping () -> Content) {
        self.init(preset: preset, position: position, values: values) { _ in content() }
    }
    public init<Value: Plottable>(preset: AxisMarkPreset = .automatic, position: AxisMarkPosition = .automatic, values: [Value], @AxisMarkBuilder content: @escaping (AxisValue) -> Content) {
        self.init(preset: preset, position: position, values: AxisMarkValues(kind: .values(values.map(\.datum))), content: content)
    }
    public init<Value: Plottable>(preset: AxisMarkPreset = .automatic, position: AxisMarkPosition = .automatic, values: [Value], @AxisMarkBuilder content: @escaping () -> Content) {
        self.init(preset: preset, position: position, values: values) { _ in content() }
    }
}
extension AxisMarks where Content == Never {
    public init(preset: AxisMarkPreset = .automatic, position: AxisMarkPosition = .automatic, values: AxisMarkValues = .automatic, stroke: StrokeStyle? = nil) {
        group = .init(preset: preset, position: position, values: values, stroke: stroke)
    }
    public init<Value: Plottable>(preset: AxisMarkPreset = .automatic, position: AxisMarkPosition = .automatic, values: [Value], stroke: StrokeStyle? = nil) {
        self.init(preset: preset, position: position, values: AxisMarkValues(kind: .values(values.map(\.datum))), stroke: stroke)
    }
    public init<Format: FormatStyle>(format: Format, preset: AxisMarkPreset = .automatic, position: AxisMarkPosition = .automatic, values: AxisMarkValues = .automatic, stroke: StrokeStyle? = nil)
    where Format.FormatInput: Plottable, Format.FormatOutput == String {
        group = .init(preset: preset, position: position, values: values, format: format.text, stroke: stroke)
    }
    public init<Value: Plottable, Format: FormatStyle>(format: Format, preset: AxisMarkPreset = .automatic, position: AxisMarkPosition = .automatic, values: [Value], stroke: StrokeStyle? = nil)
    where Value == Format.FormatInput, Format.FormatOutput == String {
        self.init(format: format, preset: preset, position: position, values: AxisMarkValues(kind: .values(values.map(\.datum))), stroke: stroke)
    }
}
public struct AnyAxisContent: AxisContent {
    let content: any AxisContent
    public init(_ content: any AxisContent) { self.content = content }
    public init(erasing content: some AxisContent) { self.content = content }
    public func _groups() -> [_AxisGroup] { content._groups() }
}
struct SeveralAxisContents: AxisContent {
    let contents: [any AxisContent]
    func _groups() -> [_AxisGroup] { contents.flatMap { $0._groups() } }
}
struct LayeredAxisContent<Content: AxisContent>: AxisContent {
    let content: Content
    let effect: @MainActor (AnyView) -> AnyView
    func _groups() -> [_AxisGroup] { content._groups().map { var group = $0; group.effects.append(effect); return group } }
}
extension AxisContent {
    public func compositingLayer() -> some AxisContent { LayeredAxisContent(content: self) { AnyView($0.compositingGroup()) } }
    public func compositingLayer<V: View>(@ViewBuilder style: (PlaceholderContentView<Self>) -> V) -> some AxisContent {
        let styled = style(PlaceholderContentView(standingFor: LayerPicture()))
        return LayeredAxisContent(content: self) { AnyView(styled.environment(\.layerPicture, LayerPicture.Box(view: AnyView($0.compositingGroup())))) }
    }
}
extension BuilderConditional: AxisContent where TrueContent: AxisContent, FalseContent: AxisContent {
    public func _groups() -> [_AxisGroup] { switch storage { case .yes(let content): content._groups(); case .no(let content): content._groups() } }
}
extension Optional: AxisContent where Wrapped: AxisContent { public func _groups() -> [_AxisGroup] { self?._groups() ?? [] } }
@resultBuilder public struct AxisContentBuilder {
    public static func buildExpression<Content: AxisContent>(_ content: Content) -> Content { content }
    public static func buildBlock() -> some AxisContent { SeveralAxisContents(contents: []) }
    public static func buildBlock<T: AxisContent>(_ content: T) -> T { content }
    @_disfavoredOverload public static func buildBlock<each T: AxisContent>(_ content: repeat each T) -> some AxisContent {
        var all: [any AxisContent] = []
        repeat all.append(each content)
        return SeveralAxisContents(contents: all)
    }
    public static func buildIf<T: AxisContent>(_ content: T?) -> T? { content }
    public static func buildEither<T1: AxisContent, T2: AxisContent>(first: T1) -> BuilderConditional<T1, T2> { BuilderConditional(.yes(first)) }
    public static func buildEither<T1: AxisContent, T2: AxisContent>(second: T2) -> BuilderConditional<T1, T2> { BuilderConditional(.no(second)) }
    public static func buildLimitedAvailability<Content: AxisContent>(_ content: Content) -> AnyAxisContent { AnyAxisContent(erasing: content) }
}
