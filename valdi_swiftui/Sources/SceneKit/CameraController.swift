import UIKit

public enum SCNInteractionMode: Int, Sendable { case orbitTurntable = 1 }

/// Moves the camera of a view as the fingers say: one turns around the target, two move along the picture and come nearer.
@MainActor public class SCNCameraController: NSObject {
    public var target = SCNVector3()
    public var interactionMode = SCNInteractionMode.orbitTurntable
    /// How far the camera may look down and up, in degrees; no bounds when both are 0.
    public var maximumVerticalAngle: Float = 0, minimumVerticalAngle: Float = 0
    public var inertiaEnabled = false
    /// The part of the speed that is lost in a sixtieth of a second.
    public var inertiaFriction: Float = 0.05
    public func stopInertia() { speed = .zero }

    /// The camera that is moved.
    var camera: () -> SCNNode? = { nil }
    var viewSize = CGSize.zero
    private(set) var speed = CGPoint.zero
    private var lastTime = 0.0

    private static let radiansPerPoint: Float = 0.0075

    /// Turns the camera around the target as if a finger moved by so many points.
    func rotate(by delta: CGPoint) {
        guard let node = camera() else { return }
        let sideways = Turn(-Float(delta.x) * Self.radiansPerPoint, around: SIMD3(0, 1, 0))
        // How far above the target's height the camera looks from.
        let height = asin(max(-1, min(1, node.worldTurn(SIMD3(0, 0, 1)).y)))
        let isBounded = maximumVerticalAngle != 0 || minimumVerticalAngle != 0
        let highest = isBounded ? maximumVerticalAngle * .pi / 180 : 1.55, lowest = isBounded ? minimumVerticalAngle * .pi / 180 : -1.55
        let wanted = height + Float(delta.y) * Self.radiansPerPoint
        // One that is out of bounds may come back, but goes no further.
        let new = max(min(lowest, height), min(max(highest, height), wanted))
        let right = node.worldTurn(SIMD3(1, 0, 0))
        let turn = sideways * Turn(height - new, around: right)
        let place = node.worldMatrix.point(.zero)
        move(node, to: target.simd + turn(place - target.simd), turn * node.worldTurn)
    }
    /// Moves the camera with its target so that what is at the target's depth follows the fingers.
    func translate(by delta: CGPoint) {
        guard let node = camera(), let camera = node.camera, viewSize.height > 0 else { return }
        let place = node.worldMatrix.point(.zero), turn = node.worldTurn
        let depth = max(length(target.simd - place), Float(camera.zNear))
        let perPoint = camera.height(at: depth) / Float(viewSize.height)
        let way = turn(SIMD3(-Float(delta.x) * perPoint, Float(delta.y) * perPoint, 0))
        target = SCNVector3(target.simd + way)
        move(node, to: place + way, turn)
    }
    /// Brings the camera nearer to the target: 2 halves the distance. One without perspective shows a smaller part instead.
    func zoom(by factor: Float) {
        guard let node = camera(), let camera = node.camera, factor > 0 else { return }
        if camera.usesOrthographicProjection {
            // The scene's camera stays as the app made it.
            let own = SCNCamera()
            (own.usesOrthographicProjection, own.fieldOfView, own.zNear, own.zFar) = (true, camera.fieldOfView, camera.zNear, camera.zFar)
            own.orthographicScale = camera.orthographicScale / Double(factor)
            node.camera = own
            return
        }
        let place = node.worldMatrix.point(.zero), away = place - target.simd, distance = length(away)
        guard distance > 0 else { return }
        let new = max(Float(camera.zNear) * 4, min(Float(camera.zFar) * 0.8, distance / factor))
        move(node, to: target.simd + away * (new / distance), node.worldTurn)
    }
    private func move(_ node: SCNNode, to place: SIMD3<Float>, _ turn: Turn) {
        SCNTransaction.begin()
        SCNTransaction.disableActions = true
        node.position = node.parent?.convertPosition(SCNVector3(place), from: nil) ?? SCNVector3(place)
        let outside = node.parent?.worldTurn ?? .none
        node.turn = Turn(v: SIMD4(-outside.v.x, -outside.v.y, -outside.v.z, outside.v.w)) * turn
        SCNTransaction.commit()
    }

    /// The finger left at this speed, in points per second.
    func letGo(at speed: CGPoint) {
        guard inertiaEnabled, hypot(speed.x, speed.y) > 60 else { return }
        self.speed = speed
        lastTime = SceneChanges.now
        SceneChanges.note()
    }
    /// Goes on turning. Returns whether there is more to come.
    func coast(at time: Double) -> Bool {
        guard speed != .zero else { return false }
        let seconds = CGFloat(max(0, min(0.1, time - lastTime)))
        lastTime = time
        rotate(by: CGPoint(x: speed.x * seconds, y: speed.y * seconds))
        let kept = pow(CGFloat(1 - inertiaFriction), seconds * 60)
        speed = CGPoint(x: speed.x * kept, y: speed.y * kept)
        if hypot(speed.x, speed.y) < 10 { speed = .zero }
        return speed != .zero
    }
}

/// The recognizer of a view whose camera the user may move.
@MainActor final class CameraPan: UIPanGestureRecognizer {
    private let controller: SCNCameraController
    private var last = CGPoint.zero, lastSpread: CGFloat?, fingers = 0
    init(_ controller: SCNCameraController) {
        self.controller = controller
        super.init(target: nil, action: nil)
    }
    override func _changed() {
        let moved = translation(in: view)
        switch state {
        case .began:
            controller.stopInertia()
            last = moved
            lastSpread = _spread
            fingers = _numberOfTouches
        case .changed:
            let delta = CGPoint(x: moved.x - last.x, y: moved.y - last.y)
            if fingers == _numberOfTouches {
                if let spread = _spread {
                    controller.translate(by: delta)
                    if let lastSpread, lastSpread > 0, spread > 0 { controller.zoom(by: Float(spread / lastSpread)) }
                } else {
                    controller.rotate(by: delta)
                }
            }
            fingers = _numberOfTouches
            last = moved
            lastSpread = _spread
        case .ended:
            if fingers == 1 { controller.letGo(at: velocity(in: view)) }
        default: break
        }
    }
}
