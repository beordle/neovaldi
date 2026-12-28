import Dispatch
import WASILibc
import WebTasks

nonisolated(unsafe) var log: [String] = []
@MainActor func expect(_ what: String, _ expected: [String]) {
    guard log == expected else { fatalError("\(what): \(log), not \(expected)") }
    print("passed:", what)
    log = []
}
/// However slow the machine is.
@MainActor func wait(for count: Int) async { for _ in 0..<2000 where log.count < count { await pause(5) } }
@MainActor func pause(_ ms: UInt64) async { try! await Task.sleep(nanoseconds: ms * 1_000_000) }

/// `tools/check_web_system.sh` runs it, and turns the event loop.
@main enum Check {
    static func main() {
        setvbuf(stdout, nil, _IONBF, 0)
        Task { @MainActor in await check() }
    }
}

@MainActor func check() async {
    let serial = DispatchQueue(label: "serial")
    serial.async { log.append("1") }
    serial.async { log.append("2"); DispatchQueue.main.async { log.append("4") } }
    serial.async { log.append("3") }
    serial.sync { log.append("at once") }
    await pause(20)
    expect("work runs in order", ["at once", "1", "2", "3", "4"])

    serial.asyncAfter(deadline: .now() + .milliseconds(60)) { log.append("later") }
    serial.asyncAfter(deadline: .now() + 0.02) { log.append("sooner") }
    let given = DispatchWorkItem { log.append("cancelled") }
    serial.asyncAfter(deadline: .now() + 0.03, execute: given)
    given.cancel()
    await wait(for: 2)
    expect("delays", ["sooner", "later"])

    let timer = DispatchSource.makeTimerSource(queue: serial)
    timer.setEventHandler { log.append("tick") }
    timer.setCancelHandler { log.append("over") }
    timer.schedule(deadline: .now() + 0.01, repeating: .milliseconds(20))
    await pause(50)
    expect("a timer waits for resume", [])
    timer.resume()
    await wait(for: 3)
    timer.cancel()
    await pause(80)
    expect("a timer ticks until cancelled", ["tick", "tick", "tick", "over"])

    let group = DispatchGroup()
    for i in 0..<3 { serial.async(group: group) { log.append("\(i)") } }
    group.notify(queue: .main) { log.append("all") }
    await pause(20)
    expect("a group", ["0", "1", "2", "all"])

    let key = DispatchSpecificKey<Int>()
    serial.setSpecific(key: key, value: 7)
    let onTop = DispatchQueue(label: "on top", target: serial)
    onTop.async { log.append("\(DispatchQueue.getSpecific(key: key) ?? 0)") }
    DispatchQueue.main.async { log.append("\(DispatchQueue.getSpecific(key: key) ?? 0)") }
    onTop.suspend()
    onTop.async { log.append("held") }
    await pause(20)
    expect("what a queue knows", ["7", "0"])
    onTop.resume()
    await pause(20)
    expect("a suspended queue holds its work", ["held"])

    precondition(DispatchTime.now() + .seconds(100_000) > .now() + 99_999)
    precondition(DispatchTime(uptimeNanoseconds: 1).distance(to: DispatchTime(uptimeNanoseconds: 10_000_000_001)) == .seconds(10))
    precondition(DispatchTime.now() + .never == .distantFuture)
    precondition(DispatchSemaphore(value: 1).wait(timeout: .now()) == .success && DispatchSemaphore(value: 0).wait(timeout: .now() + 9) == .timedOut)
    print("passed: times")

    // Tasks that take turns, and one that sleeps while others are busy.
    let first = Task { for i in 0..<3 { log.append("a\(i)"); await Task.yield() } }
    let second = Task { for i in 0..<3 { log.append("b\(i)"); await Task.yield() } }
    await (first.value, second.value)
    expect("tasks take turns", ["a0", "b0", "a1", "b1", "a2", "b2"])
    let busy = Task { while !Task.isCancelled { await Task.yield() } }
    let slept = ContinuousClock.now
    await pause(30)
    busy.cancel()
    precondition(ContinuousClock.now - slept < .seconds(5))
    print("passed: a sleeper is not forgotten")
    let elsewhere = await Task.detached { (0..<10).reduce(0, +) }.value
    MainActor.assertIsolated()
    precondition(elsewhere == 45)
    print("all passed")
}
