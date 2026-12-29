internal import CWebSystem
@_spi(ExperimentalCustomExecutors) @_spi(ExperimentalScheduling) import _Concurrency

/// Swift's tasks on a page. A Wasm module has one thread, which belongs to the browser: the executor that Swift brings
/// waits on it, which no page allows, so the page runs the tasks in turns of its event loop. Those that are ready run in
/// the order in which they became so.
final class WebExecutor: MainExecutor, TaskExecutor, SchedulingExecutor, @unchecked Sendable {
    static let shared = WebExecutor()

    private struct Sleeping {
        let job: UnownedJob, time, number: UInt64
        func comesBefore(_ other: Sleeping) -> Bool { time != other.time ? time < other.time : number < other.number }
    }
    private var ready: [UnownedJob] = [], firstReady = 0
    /// A heap, with the one that is next at its top.
    private var sleeping: [Sleeping] = [], lastNumber: UInt64 = 0
    /// What the page was asked for.
    private var wakesAt = UInt64.max
    private var isRunning = false

    private func wake(at time: UInt64) {
        guard !isRunning, time < wakesAt else { return }
        wakesAt = time
        let now = web_system_uptime()
        web_system_wake(time > now ? Double(time - now) / 1e6 : 0)
    }

    func enqueue(_ job: consuming ExecutorJob) {
        ready.append(UnownedJob(job))
        wake(at: 0)
    }
    func enqueue<C: Clock>(_ job: consuming ExecutorJob, after delay: C.Duration, tolerance: C.Duration?, clock: C) {
        guard let delay = delay as? Swift.Duration else { fatalError("A clock that counts in something other than time") }
        let (seconds, attoseconds) = delay.components
        let most: Int64 = 100 * 365 * 86400
        let wait = seconds < 0 ? 0 : UInt64(min(seconds, most)) * 1_000_000_000 + UInt64(max(attoseconds, 0) / 1_000_000_000)
        lastNumber += 1
        let added = Sleeping(job: UnownedJob(job), time: web_system_uptime() + wait, number: lastNumber)
        var at = sleeping.count
        sleeping.append(added)
        while at > 0, added.comesBefore(sleeping[(at - 1) / 2]) {
            sleeping[at] = sleeping[(at - 1) / 2]
            at = (at - 1) / 2
        }
        sleeping[at] = added
        wake(at: added.time)
    }
    func enqueue<C: Clock>(_ job: consuming ExecutorJob, at instant: C.Instant, tolerance: C.Duration?, clock: C) {
        enqueue(job, after: clock.now.duration(to: instant), tolerance: tolerance, clock: clock)
    }

    private func takeSleeping() -> UnownedJob {
        let job = sleeping[0].job, last = sleeping.removeLast()
        guard !sleeping.isEmpty else { return job }
        var at = 0
        while var child = Optional(at * 2 + 1), child < sleeping.count {
            if child + 1 < sleeping.count, sleeping[child + 1].comesBefore(sleeping[child]) { child += 1 }
            guard sleeping[child].comesBefore(last) else { break }
            sleeping[at] = sleeping[child]
            at = child
        }
        sleeping[at] = last
        return job
    }

    /// Runs what is ready, for as long as leaves the page time to draw.
    func turn() {
        let most: UInt64 = 6_000_000
        let start = web_system_uptime()
        var now = start
        wakesAt = .max
        isRunning = true
        repeat {
            while let next = sleeping.first, next.time <= now { ready.append(takeSleeping()) }
            guard firstReady < ready.count else { break }
            let job = ready[firstReady]
            firstReady += 1
            // Now and then, so that a long line costs no more for each.
            if firstReady == ready.count || firstReady > 500 { ready.removeFirst(firstReady); firstReady = 0 }
            job.runSynchronously(on: asUnownedSerialExecutor())
            now = web_system_uptime()
        } while now - start < most
        isRunning = false
        if firstReady < ready.count { wake(at: 0) } else if let next = sleeping.first { wake(at: next.time) }
    }

    // What an asynchronous `main` asks for: to wait on the thread. An app for the web returns from its `main`.
    func run() throws { fatalError("Nothing can wait on the thread of a page: `main` must not be `async`") }
    func runUntil(_ condition: () -> Bool) throws { try run() }
    func stop() {}

    var isMainExecutor: Bool { true }
    func checkIsolated() {}
    func isIsolatingCurrentContext() -> Bool? { true }
}

private struct WebExecutors: ExecutorFactory {
    static var mainExecutor: any MainExecutor { WebExecutor.shared }
    static var defaultExecutor: any TaskExecutor { WebExecutor.shared }
}

// What the page calls.

/// Before the app's `main`, and so before the first task is made.
@_expose(wasm, "web_tasks_install") @_cdecl("web_tasks_install")
public func webTasksInstall() { _createExecutors(factory: WebExecutors.self) }

@_expose(wasm, "web_tasks_run") @_cdecl("web_tasks_run")
public func webTasksRun() { WebExecutor.shared.turn() }
