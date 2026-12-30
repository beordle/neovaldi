internal import CWebSystem
import Dispatch
import Foundation

// Foundation's `Timer` in a Wasm module is its own code, only the timers of a run loop that it stands on are missing.
// These are they, by the names that it calls, on the page's event loop. A page has one run loop, whose modes are all the same.

private final class PageTimer {
    var next: Double, tolerance: Double = 0
    let interval: Double
    private let fires: (PageTimer) -> Void
    private(set) var isValid = true
    private var isAdded = false
    /// Which arrangement a wake-up belongs to: it comes for nothing once the timer was given another.
    private var arrangement = 0

    init(next: Double, interval: Double, fires: @escaping (PageTimer) -> Void) {
        (self.next, self.interval, self.fires) = (next, max(interval, 0), fires)
    }
    func add() {
        isAdded = true
        arm()
    }
    func move(to time: Double) {
        next = time
        arm()
    }
    func invalidate() {
        isValid = false
        arrangement += 1
    }
    private func arm() {
        guard isAdded, isValid else { return }
        arrangement += 1
        let mine = arrangement
        DispatchQueue.main.asyncAfter(deadline: .now() + max(next - Date.timeIntervalSinceReferenceDate, 0)) { [self] in
            guard mine == arrangement else { return }
            guard next <= Date.timeIntervalSinceReferenceDate else { return arm() }
            fires(self)
            guard isValid, mine == arrangement else { return }
            guard interval > 0 else { return invalidate() }
            // The times that passed meanwhile are left out, and the others stay where they were.
            next += interval * max(((Date.timeIntervalSinceReferenceDate - next) / interval).rounded(.down) + 1, 1)
            arm()
        }
    }

    /// The one that Foundation asked about last.
    nonisolated(unsafe) static var asked: PageTimer?
    static func at(_ timer: UnsafeRawPointer) -> PageTimer {
        let timer = Unmanaged<PageTimer>.fromOpaque(timer).takeUnretainedValue()
        asked = timer
        return timer
    }
}

extension RunLoop {
    nonisolated(unsafe) fileprivate static let page = RunLoop()
    public class var main: RunLoop { page }
    @available(*, noasync) public class var current: RunLoop { page }

    public func add(_ timer: Timer, forMode mode: RunLoop.Mode) {
        // A `Timer` does not show what it stands on, but asks it whether it is valid.
        if timer.isValid { PageTimer.asked?.add() }
    }
    public func perform(inModes modes: [RunLoop.Mode], block: @Sendable @escaping () -> Void) { DispatchQueue.main.async(execute: block) }
    public func perform(_ block: @Sendable @escaping () -> Void) { perform(inModes: [.default], block: block) }
}

@_cdecl("CFRunLoopGetCurrent") public func _currentRunLoop() -> UnsafeMutableRawPointer { Unmanaged.passUnretained(RunLoop.page).toOpaque() }
@_cdecl("CFRunLoopAddTimer") public func _addTimer(_ loop: UnsafeRawPointer, _ timer: UnsafeRawPointer, _ mode: UnsafeRawPointer?) { PageTimer.at(timer).add() }

@_cdecl("CFRunLoopTimerCreate")
public func _createTimer(_ allocator: UnsafeRawPointer?, _ next: Double, _ interval: Double, _ flags: UInt, _ order: Int,
                         _ fires: @convention(c) (UnsafeRawPointer, UnsafeMutableRawPointer?) -> Void, _ context: UnsafeRawPointer) -> UnsafeMutableRawPointer {
    let info = context.load(as: web_system_timer_context.self).info
    return Unmanaged.passRetained(PageTimer(next: next, interval: interval) { fires(Unmanaged.passUnretained($0).toOpaque(), info) }).toOpaque()
}
@_cdecl("CFRunLoopTimerGetInterval") public func _intervalOfTimer(_ timer: UnsafeRawPointer) -> Double { PageTimer.at(timer).interval }
@_cdecl("CFRunLoopTimerGetNextFireDate") public func _nextOfTimer(_ timer: UnsafeRawPointer) -> Double { PageTimer.at(timer).next }
@_cdecl("CFRunLoopTimerSetNextFireDate") public func _moveTimer(_ timer: UnsafeRawPointer, _ next: Double) { PageTimer.at(timer).move(to: next) }
@_cdecl("CFRunLoopTimerGetTolerance") public func _toleranceOfTimer(_ timer: UnsafeRawPointer) -> Double { PageTimer.at(timer).tolerance }
@_cdecl("CFRunLoopTimerSetTolerance") public func _setToleranceOfTimer(_ timer: UnsafeRawPointer, _ tolerance: Double) { PageTimer.at(timer).tolerance = tolerance }
@_cdecl("CFRunLoopTimerIsValid") public func _isTimerValid(_ timer: UnsafeRawPointer) -> UInt8 { PageTimer.at(timer).isValid ? 1 : 0 }
@_cdecl("CFRunLoopTimerInvalidate") public func _invalidateTimer(_ timer: UnsafeRawPointer) { PageTimer.at(timer).invalidate() }
