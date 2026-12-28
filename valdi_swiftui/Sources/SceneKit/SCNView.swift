import UIKit

public struct SCNHitTestOption: Hashable, Sendable, RawRepresentable {
    public let rawValue: String
    public init(rawValue: String) { self.rawValue = rawValue }
    public static let searchMode = SCNHitTestOption(rawValue: "kHitTestSearchMode"), backFaceCulling = SCNHitTestOption(rawValue: "kHitTestBackFaceCulling")
    public static let boundingBoxOnly = SCNHitTestOption(rawValue: "kHitTestBoundingBoxOnly"), rootNode = SCNHitTestOption(rawValue: "kHitTestRootNode")
}
public enum SCNHitTestSearchMode: Int, Sendable { case closest, all, any }
public class SCNHitTestResult: NSObject {
    public let node: SCNNode
    public let geometryIndex, faceIndex: Int
    public let localCoordinates, worldCoordinates, localNormal, worldNormal: SCNVector3
    init(_ node: SCNNode, _ matrix: Matrix, element: Int, face: Int, _ place: SIMD3<Float>, _ normal: SIMD3<Float>) {
        self.node = node
        geometryIndex = element
        faceIndex = face
        localCoordinates = SCNVector3(place)
        worldCoordinates = SCNVector3(matrix.point(place))
        localNormal = SCNVector3(normal)
        let n = matrix.normals
        worldNormal = SCNVector3(normalize(Matrix(columns: (n.0, n.1, n.2, .zero)).direction(normal)))
    }
}
public enum SCNAntialiasingMode: UInt, Sendable { case none, multisampling2X, multisampling4X }

@MainActor public protocol SCNSceneRenderer: AnyObject {
    var scene: SCNScene? { get set }
    var pointOfView: SCNNode? { get set }
    func hitTest(_ point: CGPoint, options: [SCNHitTestOption: Any]?) -> [SCNHitTestResult]
    func projectPoint(_ point: SCNVector3) -> SCNVector3
    func unprojectPoint(_ point: SCNVector3) -> SCNVector3
}

public class SCNView: UIView, SCNSceneRenderer {
    public init(frame: CGRect, options: [String: Any]? = nil) {
        super.init(frame: frame)
        defaultCameraController.camera = { [unowned self] in movedCamera() }
    }
    public var scene: SCNScene? { didSet { setNeedsDisplay() } }
    public var pointOfView: SCNNode? { didSet { setNeedsDisplay() } }
    /// A view with something that moves is drawn as long as this is set or `rendersContinuously` is; a view
    /// in which something changes is drawn in any case.
    public var isPlaying = false { didSet { setNeedsDisplay() } }
    public var rendersContinuously = false { didSet { setNeedsDisplay() } }
    /// 0 is as many as the screen shows, which is what the web gives.
    public var preferredFramesPerSecond = 0
    /// Pictures have four samples to a pixel, which is what the web gives.
    public var antialiasingMode = SCNAntialiasingMode.multisampling4X

    // MARK: Camera

    public let defaultCameraController = SCNCameraController()
    private lazy var cameraPan = CameraPan(defaultCameraController)
    public var allowsCameraControl = false {
        didSet {
            guard allowsCameraControl != oldValue else { return }
            if allowsCameraControl { addGestureRecognizer(cameraPan) } else { removeGestureRecognizer(cameraPan) }
        }
    }
    /// The user moves a camera of the view's own: the scene's stays where the app put it.
    private var freeCamera: SCNNode?
    private func movedCamera() -> SCNNode? {
        if let freeCamera, freeCamera === pointOfView { return freeCamera }
        guard let shown = pointOfView, let camera = shown.camera else { return nil }
        let free = SCNNode()
        free.name = "kSCNFreeViewCameraName"
        free.camera = camera
        free.position = SCNVector3(shown.worldMatrix.point(.zero))
        free.turn = shown.worldTurn
        freeCamera = free
        pointOfView = free
        return free
    }

    // MARK: Picture

    private let picture = RendererThing()
    public override var _picture: UInt32? { picture.id }
    public override var bounds: CGRect { didSet { defaultCameraController.viewSize = bounds.size } }
    private var drawnChanges = -1, isAlive = false

    public override func _display(at time: Double) {
        // A scene is told apart from the view: whoever changes it does not know who shows it.
        if SceneChanges.latest != drawnChanges || isAlive || rendersContinuously { setNeedsDisplay() }
        super._display(at: time)
    }

    public override func _draw(at time: Double) {
        guard let renderer = UIDisplay._renderer, bounds.width > 0, bounds.height > 0 else { return }
        let now = SceneChanges.now
        isAlive = defaultCameraController.coast(at: now)
        drawnChanges = SceneChanges.latest
        for id in Dropped.take() { renderer.drop(id) }
        let frame = SceneFrame(scene, pointOfView, bounds.size, now)
        frame.upload(to: renderer)
        let background = (scene?.background.contents as? UIColor) ?? backgroundColor ?? .white
        renderer.draw(picture.id, bounds.size, background: linear(background), frame.draws, uniforms: frame.uniforms)
        isAlive = isAlive || frame.isMoving
        if isAlive || rendersContinuously { UIDisplay._request() }
    }

    // MARK: Points

    /// From the world to the view's points, with a depth of 0 to 1.
    private var toView: Matrix {
        let now = SceneChanges.now
        guard let pointOfView, let camera = pointOfView.camera else { return .identity }
        let width = Float(bounds.width), height = Float(bounds.height)
        let window = Matrix(columns: (SIMD4(width / 2, 0, 0, 0), SIMD4(0, -height / 2, 0, 0), SIMD4(0, 0, 1, 0), SIMD4(width / 2, height / 2, 0, 1)))
        return window * camera.projection(bounds.size) * pointOfView.worldMatrix(at: now).inverse
    }
    public func projectPoint(_ point: SCNVector3) -> SCNVector3 { SCNVector3(toView.point(point.simd)) }
    public func unprojectPoint(_ point: SCNVector3) -> SCNVector3 { SCNVector3(toView.inverse.point(point.simd)) }

    /// What lies under a point, the nearest first.
    public func hitTest(_ point: CGPoint, options: [SCNHitTestOption: Any]? = nil) -> [SCNHitTestResult] {
        guard let root = options?[.rootNode] as? SCNNode ?? scene?.rootNode, pointOfView?.camera != nil else { return [] }
        let mode = (options?[.searchMode] as? Int).flatMap(SCNHitTestSearchMode.init) ?? .closest
        let boxOnly = options?[.boundingBoxOnly] as? Bool ?? false, culls = options?[.backFaceCulling] as? Bool ?? true
        let toWorld = toView.inverse
        let start = toWorld.point(SIMD3(Float(point.x), Float(point.y), 0)), end = toWorld.point(SIMD3(Float(point.x), Float(point.y), 1))
        var found: [(distance: Float, result: SCNHitTestResult)] = []
        func search(_ node: SCNNode, _ outside: Matrix) {
            guard !node.isHidden, node.opacity > 0 else { return }
            let matrix = outside * node.placement.matrix
            if let shape = node.geometry?.shape {
                // The way along the ray is the same in the node as in the world.
                let inverse = matrix.inverse, origin = inverse.point(start), direction = inverse.point(end) - origin
                if boxOnly {
                    if let hit = shape.boxHit(from: origin, along: direction), hit.distance <= 1 {
                        found.append((hit.distance, SCNHitTestResult(node, matrix, element: 0, face: 0, origin + direction * hit.distance, hit.normal)))
                    }
                } else {
                    for hit in shape.hits(from: origin, along: direction, cullsBackFaces: culls) where hit.distance <= 1 {
                        found.append((hit.distance, SCNHitTestResult(node, matrix, element: hit.element, face: hit.face, origin + direction * hit.distance, hit.normal)))
                    }
                }
            }
            for child in node.childNodes { search(child, matrix) }
        }
        search(root, root.parent?.worldMatrix ?? .identity)
        found.sort { $0.distance < $1.distance }
        return (mode == .all ? found[...] : found.prefix(1)).map(\.result)
    }
}
