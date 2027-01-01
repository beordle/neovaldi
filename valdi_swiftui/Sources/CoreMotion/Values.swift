@_exported import Foundation

public struct CMAcceleration: Sendable {
    public var x = 0.0, y = 0.0, z = 0.0
    public init() {}
    public init(x: Double, y: Double, z: Double) { (self.x, self.y, self.z) = (x, y, z) }
}
public struct CMRotationRate: Sendable {
    public var x = 0.0, y = 0.0, z = 0.0
    public init() {}
    public init(x: Double, y: Double, z: Double) { (self.x, self.y, self.z) = (x, y, z) }
}
public struct CMRotationMatrix: Sendable {
    public var m11 = 0.0, m12 = 0.0, m13 = 0.0, m21 = 0.0, m22 = 0.0, m23 = 0.0, m31 = 0.0, m32 = 0.0, m33 = 0.0
    public init() {}
    public init(m11: Double, m12: Double, m13: Double, m21: Double, m22: Double, m23: Double, m31: Double, m32: Double, m33: Double) {
        (self.m11, self.m12, self.m13, self.m21, self.m22, self.m23, self.m31, self.m32, self.m33) = (m11, m12, m13, m21, m22, m23, m31, m32, m33)
    }
}
public struct CMQuaternion: Sendable {
    public var x = 0.0, y = 0.0, z = 0.0, w = 0.0
    public init() {}
    public init(x: Double, y: Double, z: Double, w: Double) { (self.x, self.y, self.z, self.w) = (x, y, z, w) }
}
public struct CMMagneticField: Sendable {
    public var x = 0.0, y = 0.0, z = 0.0
    public init() {}
    public init(x: Double, y: Double, z: Double) { (self.x, self.y, self.z) = (x, y, z) }
}
public enum CMMagneticFieldCalibrationAccuracy: Int32, Sendable { case uncalibrated = -1, low, medium, high }
public struct CMCalibratedMagneticField: Sendable {
    public var field = CMMagneticField(), accuracy = CMMagneticFieldCalibrationAccuracy.uncalibrated
    public init() {}
    public init(field: CMMagneticField, accuracy: CMMagneticFieldCalibrationAccuracy) { (self.field, self.accuracy) = (field, accuracy) }
}
public struct CMAttitudeReferenceFrame: OptionSet, Sendable {
    public let rawValue: UInt
    public init(rawValue: UInt) { self.rawValue = rawValue }
    public static let xArbitraryZVertical = Self(rawValue: 1), xArbitraryCorrectedZVertical = Self(rawValue: 2), xMagneticNorthZVertical = Self(rawValue: 4), xTrueNorthZVertical = Self(rawValue: 8)
}

/// How the device is turned: from lying on its back with its right side along the x axis of the frame.
open class CMAttitude: NSObject, NSCopying, @unchecked Sendable {
    /// Turns what is said in the axes of the device into those of the frame.
    private var turn: CMQuaternion
    init(_ turn: CMQuaternion) { self.turn = turn }
    /// From the angles that a browser has: around z, then the new x, then the new y, in degrees.
    convenience init(alpha: Double, beta: Double, gamma: Double) {
        func half(_ degrees: Double) -> (sin: Double, cos: Double) { (sin(degrees * .pi / 360), cos(degrees * .pi / 360)) }
        let (z, x, y) = (half(alpha), half(beta), half(gamma))
        self.init(CMQuaternion(x: 0, y: 0, z: z.sin, w: z.cos) * CMQuaternion(x: x.sin, y: 0, z: 0, w: x.cos) * CMQuaternion(x: 0, y: y.sin, z: 0, w: y.cos))
    }
    open func copy(with zone: NSZone? = nil) -> Any { CMAttitude(turn) }

    open var quaternion: CMQuaternion { turn }
    /// Turns what is said in the axes of the frame into those of the device.
    open var rotationMatrix: CMRotationMatrix {
        let (x, y, z, w) = (turn.x, turn.y, turn.z, turn.w)
        return CMRotationMatrix(m11: 1 - 2 * (y * y + z * z), m12: 2 * (x * y + w * z), m13: 2 * (x * z - w * y),
                                m21: 2 * (x * y - w * z), m22: 1 - 2 * (x * x + z * z), m23: 2 * (y * z + w * x),
                                m31: 2 * (x * z + w * y), m32: 2 * (y * z - w * x), m33: 1 - 2 * (x * x + y * y))
    }
    /// Around the axis from the bottom to the top, all the way.
    open var roll: Double { let m = rotationMatrix; return atan2(-m.m13, m.m33) }
    /// Around the axis from left to right, by a quarter at most to each side.
    open var pitch: Double { asin(min(max(rotationMatrix.m23, -1), 1)) }
    open var yaw: Double { let m = rotationMatrix; return atan2(-m.m21, m.m22) }
    /// Makes this how the device is turned from what the other one says.
    open func multiply(byInverseOf attitude: CMAttitude) {
        let other = attitude.turn
        turn = CMQuaternion(x: -other.x, y: -other.y, z: -other.z, w: other.w) * turn
    }
}
extension CMQuaternion {
    fileprivate static func * (a: Self, b: Self) -> Self {
        Self(x: a.w * b.x + a.x * b.w + a.y * b.z - a.z * b.y, y: a.w * b.y - a.x * b.z + a.y * b.w + a.z * b.x,
             z: a.w * b.z + a.x * b.y - a.y * b.x + a.z * b.w, w: a.w * b.w - a.x * b.x - a.y * b.y - a.z * b.z)
    }
}

open class CMLogItem: NSObject, @unchecked Sendable {
    /// Seconds since the system started, as `ProcessInfo.systemUptime` has them.
    public let timestamp: TimeInterval
    init(timestamp: TimeInterval) { self.timestamp = timestamp }
}
/// What the device feels, in g: how it is moved, and the Earth.
open class CMAccelerometerData: CMLogItem, @unchecked Sendable {
    public let acceleration: CMAcceleration
    init(_ acceleration: CMAcceleration, _ timestamp: TimeInterval) {
        self.acceleration = acceleration
        super.init(timestamp: timestamp)
    }
}
/// In radians a second.
open class CMGyroData: CMLogItem, @unchecked Sendable {
    public let rotationRate: CMRotationRate
    init(_ rotationRate: CMRotationRate, _ timestamp: TimeInterval) {
        self.rotationRate = rotationRate
        super.init(timestamp: timestamp)
    }
}
open class CMDeviceMotion: CMLogItem, @unchecked Sendable {
    public enum SensorLocation: Int, Sendable { case `default` = 0, headphoneLeft, headphoneRight }
    public let attitude: CMAttitude
    public let rotationRate: CMRotationRate
    /// The Earth's part of what the device feels, and the user's.
    public let gravity, userAcceleration: CMAcceleration
    /// A browser does not measure it.
    public var magneticField: CMCalibratedMagneticField { CMCalibratedMagneticField() }
    /// Not known in a frame that does not look to the north.
    public var heading: Double { -1 }
    public var sensorLocation: SensorLocation { .default }
    init(_ attitude: CMAttitude, _ rotationRate: CMRotationRate, gravity: CMAcceleration, user: CMAcceleration, _ timestamp: TimeInterval) {
        (self.attitude, self.rotationRate, self.gravity, userAcceleration) = (attitude, rotationRate, gravity, user)
        super.init(timestamp: timestamp)
    }
}

public let CMErrorDomain = "CMErrorDomain"
/// The codes of its errors.
public struct CMError: Hashable, RawRepresentable, Sendable {
    public var rawValue: UInt32
    public init(_ rawValue: UInt32) { self.rawValue = rawValue }
    public init(rawValue: UInt32) { self.rawValue = rawValue }
}
public let CMErrorUnknown = CMError(103), CMErrorNotAvailable = CMError(109), CMErrorNotAuthorized = CMError(111)
