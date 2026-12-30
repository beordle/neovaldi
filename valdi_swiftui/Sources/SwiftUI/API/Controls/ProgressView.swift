import Foundation

public struct ProgressView<Label: View, CurrentValueLabel: View>: View {
    private enum Source { case fraction(Double?), told(Teller), time(ClosedRange<Date>, countsDown: Bool), made(ProgressViewStyleConfiguration) }
    /// Something that is asked how far it is.
    private struct Teller { let id: ObjectIdentifier; let read: () -> Double?, isOver: () -> Bool, name: () -> String }
    private nonisolated(unsafe) let source: Source
    private nonisolated(unsafe) let label: Label?
    private nonisolated(unsafe) let current: CurrentValueLabel?
    @Environment(\.progressViewStyle) private var style

    nonisolated private init(_ source: Source, _ label: Label?, _ current: CurrentValueLabel?) { (self.source, self.label, self.current) = (source, label, current) }
    @MainActor @preconcurrency public var body: some View {
        switch source {
        case .fraction(let fraction): styled(style, fraction)
        case .made(let configuration): styled(style, configuration)
        case .told(let teller):
            Followed(id: teller.id, read: teller.read, isOver: teller.isOver, pause: { 0.1 }) { styled(style, $0, name: teller.name()) }
        case .time(let range, let countsDown):
            let span = range.upperBound.timeIntervalSince(range.lowerBound)
            // As often as a line of a few hundred points can show.
            Followed(id: range, read: { span > 0 ? pinned(Date().timeIntervalSince(range.lowerBound) / span) : 1 }, isOver: { Date() >= range.upperBound }, pause: { min(max(span / 400, 1 / 30), 1) }) { passed in
                styled(style, passed.map { countsDown ? 1 - $0 : $0 })
            }
        }
    }
    private func styled(_ style: any ProgressViewStyle, _ fraction: Double?, name: String? = nil) -> AnyView {
        let label = label.flatMap { $0 is EmptyView ? nil : AnyView($0) } ?? name.flatMap { $0.isEmpty ? nil : AnyView(Text(verbatim: $0)) }
        return styled(style, ProgressViewStyleConfiguration(fractionCompleted: fraction, label: label.map { .init(view: $0) },
                                                            currentValueLabel: current.flatMap { $0 is EmptyView ? nil : .init(view: AnyView($0)) }))
    }
    private func styled(_ style: any ProgressViewStyle, _ configuration: ProgressViewStyleConfiguration) -> AnyView { made(style, configuration) }
    private func made<S: ProgressViewStyle>(_ style: S, _ configuration: ProgressViewStyleConfiguration) -> AnyView {
        AnyView(StyledControl.erased(style) { $0.makeBody(configuration: configuration) }.outside(ProgressViewStyleKey.self))
    }
}
/// Reads a fraction again and again while it is on the screen, from what tells nobody that it has changed.
private struct Followed<Content: View>: View {
    /// Of the source: another one is followed anew.
    let id: AnyHashable
    let read: () -> Double?
    let isOver: () -> Bool
    let pause: () -> Double
    @ViewBuilder let content: (Double?) -> Content
    @State private var turn = 0
    var body: some View {
        let _ = turn
        content(read()).task(id: id) {
            var last = read()
            while !isOver() {
                try? await Task.sleep(nanoseconds: UInt64(pause() * 1e9))
                if Task.isCancelled { return }
                let now = read()
                if now != last { (last, turn) = (now, turn + 1) }
            }
            turn += 1
        }
    }
}

extension ProgressView {
    nonisolated private static func part<V: BinaryFloatingPoint>(_ value: V?, _ total: V) -> Source { .fraction(value.map { pinned(Double($0 / total)) }) }
    nonisolated public init<V: BinaryFloatingPoint>(value: V?, total: V = 1.0) where Label == EmptyView, CurrentValueLabel == EmptyView { self.init(Self.part(value, total), nil, nil) }
    nonisolated public init<V: BinaryFloatingPoint>(value: V?, total: V = 1.0, @ViewBuilder label: () -> Label) where CurrentValueLabel == EmptyView { self.init(Self.part(value, total), label(), nil) }
    nonisolated public init<V: BinaryFloatingPoint>(value: V?, total: V = 1.0, @ViewBuilder label: () -> Label, @ViewBuilder currentValueLabel: () -> CurrentValueLabel) {
        self.init(Self.part(value, total), label(), currentValueLabel())
    }
    nonisolated public init<V: BinaryFloatingPoint>(_ titleKey: LocalizedStringKey, value: V?, total: V = 1.0) where Label == Text, CurrentValueLabel == EmptyView {
        self.init(Self.part(value, total), Text(titleKey), nil)
    }
    @_disfavoredOverload
    nonisolated public init<S: StringProtocol, V: BinaryFloatingPoint>(_ title: S, value: V?, total: V = 1.0) where Label == Text, CurrentValueLabel == EmptyView {
        self.init(Self.part(value, total), Text(title), nil)
    }
    // Foundation has no `Progress` on a web page.
    #if !os(WASI)
    nonisolated public init(_ progress: Progress) where Label == EmptyView, CurrentValueLabel == EmptyView {
        self.init(.told(Teller(id: ObjectIdentifier(progress), read: { progress.isIndeterminate ? nil : pinned(progress.fractionCompleted) },
                               isOver: { progress.isFinished || progress.isCancelled }, name: { progress.localizedDescription })), nil, nil)
    }
    #endif
    nonisolated public init(_ configuration: ProgressViewStyleConfiguration) where Label == ProgressViewStyleConfiguration.Label, CurrentValueLabel == ProgressViewStyleConfiguration.CurrentValueLabel {
        self.init(.made(configuration), nil, nil)
    }
}
extension ProgressView where CurrentValueLabel == EmptyView {
    nonisolated public init() where Label == EmptyView { self.init(.fraction(nil), nil, nil) }
    nonisolated public init(@ViewBuilder label: () -> Label) { self.init(.fraction(nil), label(), nil) }
    nonisolated public init(_ titleKey: LocalizedStringKey) where Label == Text { self.init(.fraction(nil), Text(titleKey), nil) }
    @_disfavoredOverload
    nonisolated public init<S: StringProtocol>(_ title: S) where Label == Text { self.init(.fraction(nil), Text(title), nil) }
}
/// The time that passes, going down to nothing unless told otherwise.
extension ProgressView {
    nonisolated public init(timerInterval: ClosedRange<Date>, countsDown: Bool = true, @ViewBuilder label: () -> Label, @ViewBuilder currentValueLabel: () -> CurrentValueLabel) {
        self.init(.time(timerInterval, countsDown: countsDown), label(), currentValueLabel())
    }
}
extension ProgressView where CurrentValueLabel == DefaultDateProgressLabel {
    nonisolated public init(timerInterval: ClosedRange<Date>, countsDown: Bool = true, @ViewBuilder label: () -> Label) {
        self.init(.time(timerInterval, countsDown: countsDown), label(), DefaultDateProgressLabel(range: timerInterval, countsDown: countsDown))
    }
    nonisolated public init(timerInterval: ClosedRange<Date>, countsDown: Bool = true) where Label == EmptyView {
        self.init(.time(timerInterval, countsDown: countsDown), nil, DefaultDateProgressLabel(range: timerInterval, countsDown: countsDown))
    }
}
/// The time that is left, or that has passed.
public struct DefaultDateProgressLabel: View {
    let range: ClosedRange<Date>
    let countsDown: Bool
    @MainActor @preconcurrency public var body: some View {
        // Whole seconds: the last one ends when nothing is left.
        Followed(id: range, read: { let passed = max(Date().timeIntervalSince(range.lowerBound), 0), span = range.upperBound.timeIntervalSince(range.lowerBound); return countsDown ? max(span - passed, 0).rounded(.up) : min(passed, span).rounded(.down) },
                 isOver: { Date() >= range.upperBound }, pause: { 0.1 }) { Text(verbatim: Self.text($0 ?? 0)).monospacedDigit() }
    }
    /// The seconds up to a date far away are more than 32 bits hold.
    static func text(_ seconds: Double) -> String {
        let all = Int64(seconds), parts = [all / 3600, all / 60 % 60, all % 60].map { $0 < 10 ? "0\($0)" : "\($0)" }
        return all >= 3600 ? "\(all / 3600):\(parts[1]):\(parts[2])" : "\(all / 60):\(parts[2])"
    }
}

// MARK: Styles

@MainActor @preconcurrency public protocol ProgressViewStyle {
    associatedtype Body: View
    typealias Configuration = ProgressViewStyleConfiguration
    @ViewBuilder @MainActor @preconcurrency func makeBody(configuration: Configuration) -> Body
}
public struct ProgressViewStyleConfiguration {
    @MainActor @preconcurrency public struct Label: View, ErasedLabel { nonisolated let view: AnyView; public var body: some View { view } }
    @MainActor @preconcurrency public struct CurrentValueLabel: View, ErasedLabel { nonisolated let view: AnyView; public var body: some View { view } }
    /// None while nobody knows how long it takes.
    public let fractionCompleted: Double?
    public var label: Label?
    public var currentValueLabel: CurrentValueLabel?
}
private enum ProgressViewStyleKey: StyleKey { typealias Style = any ProgressViewStyle; static var defaultValue: StyleChain<any ProgressViewStyle> { StyleChain(DefaultProgressViewStyle()) } }
extension EnvironmentValues { fileprivate var progressViewStyle: any ProgressViewStyle { self[ProgressViewStyleKey.self].style } }
extension View { nonisolated public func progressViewStyle<S: ProgressViewStyle>(_ style: S) -> some View { styled(ProgressViewStyleKey.self, style) } }

public struct DefaultProgressViewStyle: ProgressViewStyle {
    nonisolated public init() {}
    public func makeBody(configuration: Configuration) -> some View { ProgressLook(configuration: configuration, isCircular: configuration.fractionCompleted == nil, tint: nil) }
}
public struct LinearProgressViewStyle: ProgressViewStyle {
    private let tint: Color?
    nonisolated public init() { tint = nil }
    nonisolated public init(tint: Color) { self.tint = tint }
    public func makeBody(configuration: Configuration) -> some View { ProgressLook(configuration: configuration, isCircular: configuration.fractionCompleted == nil, tint: tint) }
}
public struct CircularProgressViewStyle: ProgressViewStyle {
    private let tint: Color?
    nonisolated public init() { tint = nil }
    nonisolated public init(tint: Color) { self.tint = tint }
    public func makeBody(configuration: Configuration) -> some View { ProgressLook(configuration: configuration, isCircular: true, tint: tint) }
}
extension ProgressViewStyle where Self == DefaultProgressViewStyle { @MainActor @preconcurrency public static var automatic: DefaultProgressViewStyle { DefaultProgressViewStyle() } }
extension ProgressViewStyle where Self == LinearProgressViewStyle { nonisolated public static var linear: LinearProgressViewStyle { LinearProgressViewStyle() } }
extension ProgressViewStyle where Self == CircularProgressViewStyle { nonisolated public static var circular: CircularProgressViewStyle { CircularProgressViewStyle() } }

private struct ProgressLook: View {
    let configuration: ProgressViewStyleConfiguration
    let isCircular: Bool
    let tint: Color?
    @Environment(\.labelsAreHidden) private var labelsAreHidden
    @Environment(\.controlSize) private var size
    var body: some View {
        Named(configuration.label ?? .init(view: AnyView(EmptyView()))) { name in if let tint { parts(name).tint(tint) } else { parts(name) } }
    }
    @ViewBuilder private func parts(_ name: String?) -> some View {
        let shape = shape.accessibility(["accessibilityCategory": .string("view"), "accessibilityLabel": .string(name ?? ""),
                                         "accessibilityValue": .string(configuration.fractionCompleted.map { "\(Int((pinned($0) * 100).rounded()))%" } ?? "")])
        // A line has its label above it and the value below; a wheel or a ring has the label below.
        if labelsAreHidden || configuration.label == nil && configuration.currentValueLabel == nil { shape } else if !isCircular {
            VStack(alignment: .leading, spacing: 4) { configuration.label; shape; configuration.currentValueLabel.font(.caption).foregroundStyle(Color.secondary) }
        } else {
            VStack(spacing: 6) { shape; configuration.label.foregroundStyle(Color.secondary); configuration.currentValueLabel.font(.caption).foregroundStyle(Color.secondary) }
        }
    }
    @ViewBuilder private var shape: some View {
        if let fraction = configuration.fractionCompleted {
            if isCircular {
                let side: CGFloat = size.isSmall ? 20 : size == .regular ? 28 : 40, line = side / 7
                ZStack {
                    Circle().inset(by: line / 2).stroke(Color.fill, lineWidth: line)
                    Circle().inset(by: line / 2).trim(from: 0, to: CGFloat(fraction)).stroke(.tint, style: StrokeStyle(lineWidth: line, lineCap: .round)).rotationEffect(.degrees(-90))
                }.frame(width: side, height: side)
            } else { CapacityBar(fraction: fraction) }
        } else {
            let side: CGFloat = switch size { case .mini: 14; case .small: 16; case .regular: 20; case .large, .extraLarge: 36 }
            _Spinner().frame(width: side, height: side)
        }
    }
}
/// Eight spokes, each fainter than the one that comes after it, which goes on by one spoke at a time.
struct _Spinner: View {
    static let turn = 0.96
    @Environment(\.tint) private var tint
    var body: some View {
        let style = tint ?? AnyShapeStyle(Color.secondary)
        TimelineView(.periodic(from: Date(timeIntervalSinceReferenceDate: 0), by: Self.turn / 8)) { time in
            let step = Int((time.date.timeIntervalSinceReferenceDate / Self.turn).truncatingRemainder(dividingBy: 1) * 8 + 0.5) % 8
            GeometryReader { place in
                let side = min(place.size.width, place.size.height)
                ZStack {
                    ForEach(0..<8, id: \.self) { spoke in
                        Capsule().fill(style).opacity(1 - Double(7 - spoke) * 0.11).frame(width: side * 0.115, height: side * 0.27).offset(y: side * -0.36)
                            .rotationEffect(.degrees(Double(spoke) * 45))
                    }
                }
                .frame(width: place.size.width, height: place.size.height)
                .rotationEffect(.degrees(Double(step) * 45))
            }
        }
    }
}
