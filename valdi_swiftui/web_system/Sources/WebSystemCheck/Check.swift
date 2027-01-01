import Dispatch
import Foundation
import FoundationNetworking
import RunLoops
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

/// With the packs of `tools/web_system_host.mjs`.
@MainActor func checkLanguages() {
    let date = Date(timeIntervalSince1970: 1_800_000_000)
    func month(_ language: String) -> String { date.formatted(Date.FormatStyle(locale: Locale(identifier: language), timeZone: .gmt).month(.wide)) }
    log = ["en_US", "fr_FR", "nb_NO", "zh_CN", "de_DE"].map(month)
    expect("languages come in packs", ["January", "janvier", "januar", "一月", "January"])
    log = ["李", "王", "陈"].sorted { $0.compare($1, locale: Locale(identifier: "zh_CN")) == .orderedAscending }
    expect("an order of a language", ["陈", "李", "王"])
    let big5 = String.Encoding(rawValue: 0x8000_0A03) // As `CFStringConvertEncodingToNSStringEncoding` has it.
    log = ["汉字".applyingTransform(.toLatin, reverse: false) ?? "none", String(data: Data([0xA4, 0xA4]), encoding: big5) ?? "none"]
    expect("scripts and encodings", ["hàn zì", "中"])
}

@MainActor func check() async {
    checkLanguages()

    let serial = DispatchQueue(label: "serial")
    serial.async { log.append("1") }
    serial.async { log.append("2"); DispatchQueue.main.async { log.append("4") } }
    serial.async { log.append("3") }
    await pause(20)
    expect("work runs in order", ["1", "2", "3", "4"])

    // Whoever leaves the screen waits so for what is being saved.
    serial.async { log.append("1"); serial.async { log.append("4") } }
    serial.async { log.append("2") }
    DispatchQueue.main.async { log.append("main") }
    serial.sync { log.append("3") }
    expect("what came before runs first when a queue is waited for", ["1", "2", "3"])
    serial.async { log.append("5") }
    serial.async { serial.sync { log.append("6") } }
    await wait(for: 4)
    expect("the rest keeps its order", ["main", "4", "5", "6"])
    let many = DispatchQueue(label: "many", attributes: .concurrent)
    many.async { log.append("1") }
    many.async(flags: .barrier) { log.append("2") }
    many.async { log.append("4") }
    many.sync { log.append("3") }
    many.sync(flags: .barrier) { log.append("5") }
    expect("a concurrent queue is waited for up to its last barrier", ["1", "2", "3", "4", "5"])

    let name = Notification.Name("happened"), one = NSObject()
    let listeners = [NotificationCenter.default.addObserver(forName: name, object: nil, queue: nil) { log.append("any \($0.userInfo?["n"] ?? "none")") },
                     NotificationCenter.default.addObserver(forName: name, object: one, queue: nil) { _ in log.append("one") },
                     NotificationCenter.default.addObserver(forName: nil, object: nil, queue: .main) { _ in log.append("queue") }]
    NotificationCenter.default.post(name: name, object: one, userInfo: ["n": 1])
    NotificationCenter.default.post(name: name, object: NSObject())
    NotificationCenter.default.post(name: Notification.Name("other"), object: one)
    await wait(for: 6)
    listeners.forEach(NotificationCenter.default.removeObserver)
    NotificationCenter.default.post(name: name, object: one)
    expect("notifications go to who listens", ["any 1", "one", "any none", "queue", "queue", "queue"])

    let hearing = Task { @MainActor in
        for await notification in NotificationCenter.default.notifications(named: name, object: one) { log.append("heard \(notification.userInfo?["n"] ?? "none")") }
        log.append("over")
    }
    await pause(5)
    for n in 1...2 { NotificationCenter.default.post(name: name, object: one, userInfo: ["n": n]) }
    NotificationCenter.default.post(name: name, object: NSObject())
    await wait(for: 2)
    hearing.cancel()
    await wait(for: 3)
    NotificationCenter.default.post(name: name, object: one)
    await pause(5)
    expect("notifications one after the other", ["heard 1", "heard 2", "over"])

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

    let begun = Date()
    let repeating = Timer(timeInterval: 0.02, repeats: true) { log.append($0.isValid ? "tick" : "late") }
    await pause(50)
    expect("Foundation's timer waits for a run loop", [])
    RunLoop.main.add(repeating, forMode: .common)
    await wait(for: 3)
    repeating.invalidate()
    precondition(Date().timeIntervalSince(begun) >= 0.079 && !repeating.isValid)
    await pause(50)
    expect("Foundation's timer", ["tick", "tick", "tick"])
    let once = scheduled(after: 0.02, "once"), moved = scheduled(after: 60, "moved")
    precondition(abs(moved.fireDate.timeIntervalSinceNow - 60) < 5 && moved.timeInterval == 0)
    moved.fireDate = Date(timeIntervalSinceNow: 0.06)
    RunLoop.main.perform { log.append("performed") }
    await wait(for: 3)
    await pause(30)
    precondition(!once.isValid && !moved.isValid)
    expect("timers that fire once", ["performed", "once", "moved"])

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
    await pause(20)
    expect("what a queue knows", ["7", "0"])
    onTop.async { log.append("given before") }
    onTop.suspend()
    onTop.async { log.append("given then") }
    await pause(20)
    expect("a suspended queue begins nothing", [])
    onTop.resume()
    onTop.async { log.append("given after") }
    await pause(20)
    expect("a suspended queue holds its work", ["given before", "given then", "given after"])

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
    try! await checkNetwork(URL(string: ProcessInfo.processInfo.environment["SERVER"]!)!)
    print("all passed")
}

func scheduled(after time: TimeInterval, _ name: String) -> Timer { .scheduledTimer(withTimeInterval: time, repeats: false) { _ in log.append(name) } }

final class NoRedirect: NSObject, URLSessionTaskDelegate {
    func urlSession(_ session: URLSession, task: URLSessionTask, willPerformHTTPRedirection response: HTTPURLResponse, newRequest request: URLRequest,
                    completionHandler: @escaping (URLRequest?) -> Void) { completionHandler(nil) }
}
final class Download: NSObject, URLSessionDownloadDelegate {
    nonisolated(unsafe) var content: Data?, steps = 0
    let done: CheckedContinuation<Void, Never>
    init(_ done: CheckedContinuation<Void, Never>) { self.done = done }
    func urlSession(_ session: URLSession, downloadTask: URLSessionDownloadTask, didWriteData bytesWritten: Int64, totalBytesWritten: Int64, totalBytesExpectedToWrite: Int64) {
        precondition(totalBytesExpectedToWrite == 300_000)
        steps += 1
    }
    func urlSession(_ session: URLSession, downloadTask: URLSessionDownloadTask, didFinishDownloadingTo location: URL) { content = try? Data(contentsOf: location) }
    func urlSession(_ session: URLSession, task: URLSessionTask, didCompleteWithError error: Error?) {
        precondition(error == nil && content?.count == 300_000 && steps > 0)
        done.resume()
    }
}

/// With the server of `tools/check_web_system.sh`.
@MainActor func checkNetwork(_ server: URL) async throws {
    let session = URLSession(configuration: .ephemeral)
    var request = URLRequest(url: server.appendingPathComponent("echo"))
    request.httpMethod = "POST"
    request.httpBody = Data("好".utf8)
    request.setValue("secret", forHTTPHeaderField: "X-Api-Key")
    let (data, response) = try await session.data(for: request)
    log = [String(decoding: data, as: UTF8.self), "\((response as! HTTPURLResponse).statusCode)", (response as! HTTPURLResponse).value(forHTTPHeaderField: "x-kind") ?? "none"]
    expect("a request", ["POST secret 好", "201", "echo"])

    let (moved, _) = try await session.data(from: server.appendingPathComponent("moved"))
    precondition(String(decoding: moved, as: UTF8.self) == "GET undefined ")
    let strict = URLSession(configuration: .ephemeral, delegate: NoRedirect(), delegateQueue: nil)
    do {
        // A browser fails it. Outside of one the answer comes as it is.
        let (_, stays) = try await strict.data(from: server.appendingPathComponent("moved"))
        precondition((stays as! HTTPURLResponse).statusCode == 302, "It went along with a redirect")
    } catch {}
    print("passed: redirects")

    var slow = URLRequest(url: server.appendingPathComponent("slow"))
    slow.timeoutInterval = 0.2
    do {
        _ = try await session.data(for: slow)
        fatalError("It did not time out")
    } catch { precondition((error as? URLError)?.code == .timedOut, "\(error)") }
    let cancelled = Task { try await session.data(from: server.appendingPathComponent("slow")) }
    await pause(50)
    cancelled.cancel()
    if case .success = await cancelled.result { fatalError("It was not cancelled") }
    do {
        _ = try await session.data(from: URL(string: "http://127.0.0.1:1/")!)
        fatalError("Nobody is there")
    } catch { precondition((error as? URLError)?.code == .cannotConnectToHost, "\(error)") }
    print("passed: transfers that fail")

    await withCheckedContinuation { done in
        URLSession(configuration: .ephemeral, delegate: Download(done), delegateQueue: nil).downloadTask(with: server.appendingPathComponent("large")).resume()
    }
    print("passed: a download")

    let socket = session.webSocketTask(with: URL(string: "ws" + server.absoluteString.dropFirst(4) + "/socket")!)
    socket.resume()
    try await socket.send(.string("你好"))
    guard case .string("你好") = try await socket.receive() else { fatalError("Not what was sent") }
    try await socket.send(.string("close"))
    do {
        _ = try await socket.receive()
        fatalError("The socket is closed")
    } catch {}
    precondition(socket.closeCode == .goingAway)
    print("passed: a socket")
}
