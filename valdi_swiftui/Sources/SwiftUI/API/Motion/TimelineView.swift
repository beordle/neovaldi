import Foundation

public enum TimelineScheduleMode: Hashable, Sendable { case normal, lowFrequency }

/// The dates that a view is to be made anew at.
public protocol TimelineSchedule {
    typealias Mode = TimelineScheduleMode
    associatedtype Entries: Sequence where Entries.Element == Date
    func entries(from startDate: Date, mode: Mode) -> Entries
}

public struct PeriodicTimelineSchedule: TimelineSchedule, Sendable, Equatable {
    private let start: Date, interval: TimeInterval
    public init(from startDate: Date, by interval: TimeInterval) { (start, self.interval) = (startDate, max(interval, 0.001)) }
    public func entries(from startDate: Date, mode: Mode) -> Entries {
        // The last one that has passed is the one that counts first.
        Entries(start: start, interval: interval, index: (startDate.timeIntervalSince(start) / interval).rounded(.down))
    }
    public struct Entries: Sequence, IteratorProtocol, Sendable {
        fileprivate let start: Date, interval: TimeInterval
        fileprivate var index: Double
        public mutating func next() -> Date? {
            defer { index += 1 }
            return start.addingTimeInterval(index * interval)
        }
    }
}
public struct EveryMinuteTimelineSchedule: TimelineSchedule, Sendable, Equatable {
    public init() {}
    public func entries(from startDate: Date, mode: Mode) -> Entries { Entries(periodic: PeriodicTimelineSchedule(from: Date(timeIntervalSinceReferenceDate: 0), by: 60).entries(from: startDate, mode: mode)) }
    public struct Entries: Sequence, IteratorProtocol, Sendable {
        fileprivate var periodic: PeriodicTimelineSchedule.Entries
        public mutating func next() -> Date? { periodic.next() }
    }
}
public struct ExplicitTimelineSchedule<Entries: Sequence>: TimelineSchedule where Entries.Element == Date {
    private let dates: Entries
    public init(_ dates: Entries) { self.dates = dates }
    public func entries(from startDate: Date, mode: Mode) -> Entries { dates }
}
extension ExplicitTimelineSchedule: Sendable where Entries: Sendable {}
extension ExplicitTimelineSchedule: Equatable where Entries: Equatable {}
public struct AnimationTimelineSchedule: TimelineSchedule, Sendable, Equatable {
    private let minimumInterval: Double?, paused: Bool
    public init(minimumInterval: Double? = nil, paused: Bool = false) { (self.minimumInterval, self.paused) = (minimumInterval, paused) }
    public func entries(from startDate: Date, mode: Mode) -> Entries { Entries(date: startDate, interval: max(minimumInterval ?? 0, 1 / 120), isPaused: paused) }
    public struct Entries: Sequence, IteratorProtocol, Sendable {
        fileprivate var date: Date?
        fileprivate let interval: TimeInterval, isPaused: Bool
        public mutating func next() -> Date? {
            defer { date = isPaused ? nil : date?.addingTimeInterval(interval) }
            return date
        }
    }
}
extension TimelineSchedule where Self == PeriodicTimelineSchedule {
    public static func periodic(from startDate: Date, by interval: TimeInterval) -> PeriodicTimelineSchedule { PeriodicTimelineSchedule(from: startDate, by: interval) }
}
extension TimelineSchedule where Self == EveryMinuteTimelineSchedule { public static var everyMinute: EveryMinuteTimelineSchedule { EveryMinuteTimelineSchedule() } }
extension TimelineSchedule { public static func explicit<S>(_ dates: S) -> ExplicitTimelineSchedule<S> where Self == ExplicitTimelineSchedule<S>, S: Sequence, S.Element == Date { ExplicitTimelineSchedule(dates) } }
extension TimelineSchedule where Self == AnimationTimelineSchedule {
    public static var animation: AnimationTimelineSchedule { AnimationTimelineSchedule() }
    public static func animation(minimumInterval: Double? = nil, paused: Bool = false) -> AnimationTimelineSchedule { AnimationTimelineSchedule(minimumInterval: minimumInterval, paused: paused) }
}

/// Shows its content anew at each date of a schedule.
public struct TimelineView<Schedule: TimelineSchedule, Content> {
    public struct Context {
        /// How often the view is made anew. An app that is in front of the user gets every date of its schedule.
        public enum Cadence: Hashable, Comparable, Sendable { case live, seconds, minutes }
        public let date: Date
        public let cadence: Cadence
    }
    nonisolated(unsafe) private let schedule: Schedule
    nonisolated(unsafe) private let content: (TimelineViewDefaultContext) -> Content
    @State private var date = Date()
    @State private var runner = Kept<TimelineRunner<Schedule>>()
}
public typealias TimelineViewDefaultContext = TimelineView<EveryMinuteTimelineSchedule, Never>.Context

extension TimelineView: View where Content: View {
    nonisolated public init(_ schedule: Schedule, @ViewBuilder content: @escaping (TimelineViewDefaultContext) -> Content) {
        self.schedule = schedule
        self.content = content
    }
    public var body: some View {
        let runner = runner { TimelineRunner<Schedule>() }
        let isOther = runner.schedule.map { !isSameValue($0, schedule) } ?? false
        (runner.schedule, runner.date) = (schedule, $date)
        if isOther { runner.changes += 1 }
        return content(TimelineViewDefaultContext(date: date, cadence: .live)).modifier(RunnerModifier(runner: runner, trigger: runner.changes))
    }
}
@MainActor private final class TimelineRunner<Schedule: TimelineSchedule>: Runner {
    var schedule: Schedule?
    var date = Binding.constant(Date())
    /// How often the schedule became another one.
    var changes = 0
    private weak var graph: ViewGraph?
    private var entries: Schedule.Entries.Iterator?
    private var next: Date?
    /// What day and hour it was when the window's clock stood at this.
    private var began = (date: Date(), time: 0.0)

    func start(_ graph: ViewGraph) {
        if self.graph == nil { began = (Date(), graph.clock.time) }
        self.graph = graph
        begin()
    }
    func trigger(_ graph: ViewGraph) { start(graph) }
    func stop() { graph?.clock.leave(self) }
    private var now: Date { began.date.addingTimeInterval((graph?.clock.time ?? began.time) - began.time) }
    private func begin() {
        entries = schedule?.entries(from: now, mode: .normal).makeIterator()
        next = entries?.next()
        advance()
    }
    private func advance() {
        guard let graph else { return }
        let now = now
        var due: Date?, passed = 0
        while let date = next, date.timeIntervalSince(now) < 0.0005 {
            due = date
            passed += 1
            // After a long time away: from here, and not through all that was missed.
            if passed > 10_000 { return begin() }
            next = entries?.next()
        }
        if let due { date.wrappedValue = due }
        guard let next else { return }
        graph.clock.call(self, at: graph.clock.time + next.timeIntervalSince(now), isEndless: true) { [weak self] in self?.advance() }
    }
}
