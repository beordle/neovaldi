import Foundation
import HostServices
#if os(WASI)
import RunLoops
#endif

public typealias CMDeviceMotionHandler = (CMDeviceMotion?, (any Error)?) -> Void
public typealias CMAccelerometerHandler = (CMAccelerometerData?, (any Error)?) -> Void
public typealias CMGyroHandler = (CMGyroData?, (any Error)?) -> Void

/// What the sensors of the device say of how it is held and moved, where the browser hands that on. Some browsers ask the user before they do, when
/// something is started; Safari, when they next touch the page after that.
open class CMMotionManager: NSObject, @unchecked Sendable {
    private let motion = Feed<CMDeviceMotion> { sample, now in
        guard let angles = sample.angles, let gravity = sample.gravity, let user = sample.acceleration, let rotation = sample.rotation else { return nil }
        return CMDeviceMotion(CMAttitude(alpha: angles[0], beta: angles[1], gamma: angles[2]), CMRotationRate(x: rotation[0], y: rotation[1], z: rotation[2]),
                              gravity: CMAcceleration(x: gravity[0], y: gravity[1], z: gravity[2]), user: CMAcceleration(x: user[0], y: user[1], z: user[2]), now)
    }
    private let accelerometer = Feed<CMAccelerometerData> { sample, now in sample.total.map { CMAccelerometerData(CMAcceleration(x: $0[0], y: $0[1], z: $0[2]), now) } }
    private let gyro = Feed<CMGyroData> { sample, now in sample.rotation.map { CMGyroData(CMRotationRate(x: $0[0], y: $0[1], z: $0[2]), now) } }
    private struct Known: Decodable { let isAble: Bool }
    /// A page only finds out what a device has when it listens: one that turns out to have nothing is not available from then on.
    private var isAble: Bool { onMainNow { (try? HostServices.now("motion.known")?.read(Known.self))?.isAble ?? false } }

    open var isDeviceMotionAvailable: Bool { isAble }
    open var isDeviceMotionActive: Bool { motion.isActive }
    open var deviceMotion: CMDeviceMotion? { motion.last }
    open var deviceMotionUpdateInterval: TimeInterval { get { motion.interval } set { motion.interval = newValue } }
    /// A browser knows no other than the first: where its x axis points is anyone's guess.
    open class func availableAttitudeReferenceFrames() -> CMAttitudeReferenceFrame { .xArbitraryZVertical }
    open var attitudeReferenceFrame: CMAttitudeReferenceFrame { .xArbitraryZVertical }
    open func startDeviceMotionUpdates() { motion.start(nil, nil) }
    open func startDeviceMotionUpdates(using referenceFrame: CMAttitudeReferenceFrame) { if Self.availableAttitudeReferenceFrames().contains(referenceFrame) { motion.start(nil, nil) } }
    open func startDeviceMotionUpdates(to queue: OperationQueue, withHandler handler: @escaping CMDeviceMotionHandler) { motion.start(queue, handler) }
    open func startDeviceMotionUpdates(using referenceFrame: CMAttitudeReferenceFrame, to queue: OperationQueue, withHandler handler: @escaping CMDeviceMotionHandler) {
        if Self.availableAttitudeReferenceFrames().contains(referenceFrame) { motion.start(queue, handler) } else { motion.refuse(queue, handler) }
    }
    open func stopDeviceMotionUpdates() { motion.stop() }

    open var isAccelerometerAvailable: Bool { isAble }
    open var isAccelerometerActive: Bool { accelerometer.isActive }
    open var accelerometerData: CMAccelerometerData? { accelerometer.last }
    open var accelerometerUpdateInterval: TimeInterval { get { accelerometer.interval } set { accelerometer.interval = newValue } }
    open func startAccelerometerUpdates() { accelerometer.start(nil, nil) }
    open func startAccelerometerUpdates(to queue: OperationQueue, withHandler handler: @escaping CMAccelerometerHandler) { accelerometer.start(queue, handler) }
    open func stopAccelerometerUpdates() { accelerometer.stop() }

    open var isGyroAvailable: Bool { isAble }
    open var isGyroActive: Bool { gyro.isActive }
    open var gyroData: CMGyroData? { gyro.last }
    open var gyroUpdateInterval: TimeInterval { get { gyro.interval } set { gyro.interval = newValue } }
    open func startGyroUpdates() { gyro.start(nil, nil) }
    open func startGyroUpdates(to queue: OperationQueue, withHandler handler: @escaping CMGyroHandler) { gyro.start(queue, handler) }
    open func stopGyroUpdates() { gyro.stop() }

    /// No browser hands on what it measures.
    open var isMagnetometerAvailable: Bool { false }
}

struct Sample: Decodable { let angles, gravity, acceleration, total, rotation: [Double]? }

/// One of the things that a manager tells, by itself or when it is asked.
private final class Feed<Item: Sendable>: @unchecked Sendable {
    typealias Handler = (Item?, (any Error)?) -> Void
    private let make: (Sample, TimeInterval) -> Item?
    private let lock = NSLock()
    private var state = (last: Item?.none, interval: 0.0, isActive: false)
    private var call: HostCall?, queue: OperationQueue?, handler: Handler?
    init(_ make: @escaping (Sample, TimeInterval) -> Item?) { self.make = make }

    var last: Item? { lock.withLock { state.last } }
    var isActive: Bool { lock.withLock { state.isActive } }
    /// The browser has its own, of some sixty a second, and leaves out what is more than is wanted.
    var interval: TimeInterval {
        get { lock.withLock { state.interval } }
        set {
            lock.withLock { state.interval = newValue }
            onMain { [self] in if call != nil { open() } }
        }
    }
    func start(_ queue: OperationQueue?, _ handler: Handler?) {
        lock.withLock {
            state.isActive = true
            (self.queue, self.handler) = (queue, handler)
        }
        onMain { [self] in if call == nil, isActive { open() } }
    }
    func stop() {
        lock.withLock {
            (state.isActive, state.last) = (false, nil)
            (queue, handler) = (nil, nil)
        }
        onMain { [self] in if !isActive { call = nil } }
    }
    func refuse(_ queue: OperationQueue, _ handler: @escaping Handler) { tell(queue, handler, nil, CMErrorNotAvailable) }
    private func tell(_ queue: OperationQueue?, _ handler: Handler?, _ item: Item?, _ error: CMError?) {
        guard let queue, let handler else { return }
        nonisolated(unsafe) let told = handler
        queue.addOperation { told(item, error.map { NSError(domain: CMErrorDomain, code: Int($0.rawValue)) }) }
    }
    private func current() -> (OperationQueue?, Handler?) { lock.withLock { (queue, handler) } }
    @MainActor private func open() {
        call = HostServices.call("motion.watch", ["interval": interval]) { [weak self] event in
            guard let self else { return }
            let (queue, handler) = current()
            switch event {
            case .came(let answer):
                guard let sample = try? answer.read(Sample.self) else { return }
                guard let item = make(sample, ProcessInfo.processInfo.systemUptime) else { return }
                lock.withLock { if self.state.isActive { self.state.last = item } }
                tell(queue, handler, item, nil)
            case .ended: break
            case .failed(let failure):
                lock.withLock { self.state.isActive = false }
                call = nil
                tell(queue, handler, nil, failure.name == "NotAllowedError" ? CMErrorNotAuthorized : CMErrorNotAvailable)
            }
        }
    }
}
