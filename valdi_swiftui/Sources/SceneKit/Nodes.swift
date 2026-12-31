import UIKit

public class SCNLight: NSObject {
    public struct LightType: Hashable, Sendable, RawRepresentable {
        public let rawValue: String
        public init(rawValue: String) { self.rawValue = rawValue }
        public static let ambient = LightType(rawValue: "ambient"), directional = LightType(rawValue: "directional")
    }
    public override init() {}
    public var type = LightType.directional { didSet { SceneChanges.note() } }
    /// A `UIColor`.
    public var color: Any = UIColor.white { didSet { SceneChanges.note() } }
    /// 1000 shows a surface that faces the light in its own color.
    public var intensity: CGFloat = 1000 { didSet { SceneChanges.note() } }
    var light: SIMD4<Float> { linear(color as? UIColor ?? .white) * Float(intensity / 1000) }
}

public class SCNCamera: NSObject {
    public override init() {}
    /// The vertical angle, in degrees.
    public var fieldOfView: CGFloat = 60 { didSet { SceneChanges.note() } }
    public var zNear = 1.0 { didSet { SceneChanges.note() } }
    public var zFar = 100.0 { didSet { SceneChanges.note() } }
    /// Whether things look as large from afar as from near.
    public var usesOrthographicProjection = false { didSet { SceneChanges.note() } }
    /// Half of how high the part of the world is that such a camera shows.
    public var orthographicScale = 1.0 { didSet { SceneChanges.note() } }
    func projection(_ size: CGSize) -> Matrix {
        let aspect = Float(size.width / max(size.height, 1)), near = Float(zNear), far = Float(zFar)
        if usesOrthographicProjection { return .orthographic(scale: Float(orthographicScale), aspect: aspect, near: near, far: far) }
        return .perspective(fieldOfView: Float(fieldOfView) * .pi / 180, aspect: aspect, near: near, far: far)
    }
    /// How high the part of the world is that it shows at a distance.
    func height(at distance: Float) -> Float {
        usesOrthographicProjection ? 2 * Float(orthographicScale) : 2 * distance * tan(Float(fieldOfView) * .pi / 360)
    }
}

open class SCNNode: NSObject {
    public override init() {}
    public convenience init(geometry: SCNGeometry?) {
        self.init()
        self.geometry = geometry
    }
    public var name: String?
    public var geometry: SCNGeometry? { didSet { SceneChanges.note() } }
    public var light: SCNLight? { didSet { SceneChanges.note() } }
    public var camera: SCNCamera? { didSet { SceneChanges.note() } }
    /// Hides what is in it as well.
    public var isHidden = false { didSet { if isHidden != oldValue { SceneChanges.note() } } }
    /// Those with a greater one are drawn later.
    public var renderingOrder = 0 { didSet { SceneChanges.note() } }

    // MARK: Place

    private(set) var placement = Placement()
    private struct Motion { let from: Placement, start: Double, transaction: SCNTransaction.Level }
    private var motion: Motion?
    private var eulers = SIMD3<Float>.zero

    private func place(_ change: (inout Placement) -> Void) {
        var new = placement
        change(&new)
        guard new != placement else { return }
        let transaction = SCNTransaction.current
        if transaction.duration <= 0 || transaction.disablesActions {
            motion = nil
        } else if motion?.transaction.number != transaction.number {
            motion = Motion(from: shown(at: SceneChanges.now), start: SceneChanges.now, transaction: transaction)
        }
        placement = new
        SceneChanges.note()
    }
    /// Where it is drawn at a time: on its way after a change in a transaction that takes some.
    func shown(at time: Double) -> Placement {
        guard let motion else { return placement }
        let part = Float((time - motion.start) / motion.transaction.duration)
        guard part < 1 else {
            self.motion = nil
            return placement
        }
        return .between(motion.from, placement, (motion.transaction.curve ?? CAMediaTimingFunction(name: .easeInEaseOut)).value(at: max(0, part)))
    }
    var isMoving: Bool { motion != nil }

    public var position: SCNVector3 { get { SCNVector3(placement.position) } set { place { $0.position = newValue.simd } } }
    public var scale: SCNVector3 { get { SCNVector3(placement.scale) } set { place { $0.scale = newValue.simd } } }
    public var opacity: CGFloat { get { CGFloat(placement.opacity) } set { place { $0.opacity = Float(newValue) } } }
    /// Turns around x, then y, then z, in radians.
    public var eulerAngles: SCNVector3 {
        get { SCNVector3(eulers) }
        set {
            eulers = newValue.simd
            place { $0.turn = Turn(eulerAngles: newValue.simd) }
        }
    }
    var turn: Turn {
        get { placement.turn }
        set {
            eulers = newValue.eulerAngles
            place { $0.turn = newValue }
        }
    }
    var worldMatrix: Matrix { (parent?.worldMatrix ?? .identity) * placement.matrix }
    func worldMatrix(at time: Double) -> Matrix { (parent?.worldMatrix(at: time) ?? .identity) * shown(at: time).matrix }
    var worldTurn: Turn { (parent?.worldTurn ?? .none) * turn }

    /// Turns so that its front (-z) points at a place in the world, as upright as can be.
    public func look(at worldTarget: SCNVector3) { look(at: worldTarget, up: SCNVector3(0, 1, 0), localFront: SCNVector3(0, 0, -1)) }
    public func look(at worldTarget: SCNVector3, up worldUp: SCNVector3, localFront: SCNVector3) {
        let front = normalize(worldTarget.simd - worldMatrix.point(.zero))
        guard length(front) > 0 else { return }
        /// The turn that takes -z to `front` and y as near to `up` as that leaves it.
        func facing(_ front: SIMD3<Float>, _ up: SIMD3<Float>) -> Turn {
            var right = cross(front, up)
            // Straight along `up`: any direction is as upright as another.
            if length(right) < 1e-6 { right = cross(front, abs(front.x) < 0.9 ? SIMD3(1, 0, 0) : SIMD3(0, 0, 1)) }
            right = normalize(right)
            return Turn(x: right, y: cross(right, front), z: -front)
        }
        let inverse = { (turn: Turn) in Turn(v: SIMD4(-turn.v.x, -turn.v.y, -turn.v.z, turn.v.w)) }
        turn = inverse(parent?.worldTurn ?? .none) * facing(front, worldUp.simd) * inverse(facing(normalize(localFront.simd), SIMD3(0, 1, 0)))
    }
    /// Nil is the world.
    public func convertPosition(_ position: SCNVector3, from node: SCNNode?) -> SCNVector3 {
        SCNVector3(worldMatrix.inverse.point((node?.worldMatrix ?? .identity).point(position.simd)))
    }
    public func convertPosition(_ position: SCNVector3, to node: SCNNode?) -> SCNVector3 {
        SCNVector3((node?.worldMatrix ?? .identity).inverse.point(worldMatrix.point(position.simd)))
    }

    // MARK: Tree

    public private(set) weak var parent: SCNNode?
    public private(set) var childNodes: [SCNNode] = []
    public func addChildNode(_ child: SCNNode) {
        child.removeFromParentNode()
        child.parent = self
        childNodes.append(child)
        SceneChanges.note()
    }
    public func removeFromParentNode() {
        guard let parent else { return }
        parent.childNodes.removeAll { $0 === self }
        self.parent = nil
        SceneChanges.note()
    }
    public func childNode(withName name: String, recursively: Bool) -> SCNNode? {
        for child in childNodes {
            if child.name == name { return child }
            if recursively, let found = child.childNode(withName: name, recursively: true) { return found }
        }
        return nil
    }
}

public class SCNScene: NSObject {
    public override init() {}
    public let rootNode = SCNNode()
    /// A color behind everything.
    public let background = SCNMaterialProperty(nil)
}
