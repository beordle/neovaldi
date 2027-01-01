@testable import SceneKit
import Testing
@testable import UIKit

/// Keeps what it is given.
@MainActor final class RecordingRenderer: _MeshRenderer {
    var programs: [UInt32: String] = [:], meshes: [UInt32: (corners: Int, indices: Int)] = [:], pictures: [UInt32: CGImage] = [:]
    var draws: [_MeshDraw] = [], uniforms: [UInt8] = [], frames = 0
    func setProgram(_ id: UInt32, _ source: String) { programs[id] = source }
    func setMesh(_ id: UInt32, corners: UnsafeRawBufferPointer, indices: UnsafeRawBufferPointer) { meshes[id] = (corners.count / 36, indices.count / 4) }
    func setPicture(_ id: UInt32, _ image: CGImage) { pictures[id] = image }
    func draw(_ id: UInt32, _ size: CGSize, background: SIMD4<Float>, _ draws: [_MeshDraw], uniforms: [UInt8]) {
        frames += 1
        self.draws = draws
        self.uniforms = uniforms
        for draw in draws {
            #expect(programs[draw.program] != nil)
            #expect(draw.picture == 0 || pictures[draw.picture] != nil)
            #expect(Int(draw.firstIndex + draw.indexCount) <= meshes[draw.mesh]?.indices ?? -1)
        }
        #expect(uniforms.count >= draws.count * 256 && uniforms.count % 256 == 0)
    }
    func show(_ id: UInt32, _ image: CGImage, _ fit: CGImage._Fit?) { pictures[id] = image }
    func drop(_ id: UInt32) { meshes[id] = nil; pictures[id] = nil; programs[id] = nil }
}

private func near(_ a: SCNVector3, _ b: SCNVector3, _ by: Float = 0.001) -> Bool { length(a.simd - b.simd) <= by }

@MainActor @Suite(.serialized) struct SceneTests {
    /// A view of 400 × 400 with a camera 10 above the origin, and a box of 2 around the origin.
    private func boxView() -> (view: SCNView, box: SCNNode, camera: SCNNode) {
        let view = SCNView(frame: CGRect(x: 0, y: 0, width: 400, height: 400))
        view.frame.size.width = 401
        view.frame.size.width = 400
        let scene = SCNScene(), camera = SCNNode(), box = SCNNode(geometry: SCNBox(width: 2, height: 2, length: 2, chamferRadius: 0))
        camera.camera = SCNCamera()
        camera.position = SCNVector3(0, 0, 10)
        scene.rootNode.addChildNode(camera)
        scene.rootNode.addChildNode(box)
        view.scene = scene
        view.pointOfView = camera
        return (view, box, camera)
    }

    @Test func turnsAreWhatTheirAnglesSay() {
        for angles in [SIMD3<Float>(0.3, -0.7, 1.2), SIMD3(-1.4, 1.1, -3), SIMD3(3, 0.2, 0.1), SIMD3(0, 1.5707963, 0.4)] {
            let turn = Turn(eulerAngles: angles), back = Turn(eulerAngles: turn.eulerAngles)
            for axis in [SIMD3<Float>(1, 0, 0), SIMD3(0, 1, 0), SIMD3(0, 0, 1)] { #expect(length(turn(axis) - back(axis)) < 0.002) }
        }
        let node = SCNNode()
        node.eulerAngles = SCNVector3(0, Float.pi / 2, 0)
        // A quarter turn to the left around the vertical takes x to the back.
        #expect(near(node.convertPosition(SCNVector3(1, 0, 0), to: nil), SCNVector3(0, 0, -1)))
    }

    @Test func aCameraLooksAtItsTarget() {
        let camera = SCNNode(), outside = SCNNode()
        outside.position = SCNVector3(3, 4, 5)
        outside.eulerAngles = SCNVector3(0.2, 0.9, -0.4)
        outside.addChildNode(camera)
        for place in [SCNVector3(5, 7, 9), SCNVector3(0, 30, 0), SCNVector3(-4, -2, 0.5)] {
            camera.position = place
            let target = SCNVector3(1, 2, 3)
            camera.look(at: target)
            let there = camera.convertPosition(target, from: nil)
            #expect(abs(there.x) < 0.001 && abs(there.y) < 0.001 && there.z < 0)
            #expect(camera.worldTurn(SIMD3(0, 1, 0)).y >= -0.001)
        }
    }

    @Test func aTapFindsTheNearestFace() {
        let (view, box, _) = boxView()
        let hits = view.hitTest(CGPoint(x: 200, y: 200))
        #expect(hits.count == 1 && hits[0].node === box && hits[0].geometryIndex == 0)
        #expect(near(hits[0].worldCoordinates, SCNVector3(0, 0, 1)) && near(hits[0].localNormal, SCNVector3(0, 0, 1)))
        #expect(view.hitTest(CGPoint(x: 5, y: 5)).isEmpty)
        // The back is behind: seen only when asked for.
        let all: [SCNHitTestOption: Any] = [.searchMode: SCNHitTestSearchMode.all.rawValue]
        #expect(view.hitTest(CGPoint(x: 210, y: 205), options: all).count == 1)
        #expect(view.hitTest(CGPoint(x: 210, y: 205), options: all.merging([.backFaceCulling: false]) { $1 }).count == 2)
        box.position = SCNVector3(0, 0, -2)
        box.scale = SCNVector3(2, 2, 2)
        let boxHit = view.hitTest(CGPoint(x: 200, y: 200), options: [.boundingBoxOnly: true])
        #expect(boxHit.count == 1 && near(boxHit[0].worldCoordinates, SCNVector3(0, 0, 0)) && near(boxHit[0].localCoordinates, SCNVector3(0, 0, 1)))
        #expect(view.hitTest(CGPoint(x: 200, y: 200), options: [.rootNode: SCNNode()]).isEmpty)
    }

    @Test func pointsGoToTheWorldAndBack() {
        let (view, _, camera) = boxView()
        camera.position = SCNVector3(3, 8, 6)
        camera.look(at: SCNVector3(0, 1, 0))
        let point = SCNVector3(1, 2, -1), seen = view.projectPoint(point)
        #expect(near(view.unprojectPoint(seen), point, 0.01))
        #expect(near(view.projectPoint(SCNVector3(0, 1, 0)), SCNVector3(200, 200, view.projectPoint(SCNVector3(0, 1, 0)).z), 0.01))
        // Up in the world is up in the view, whose points count downward.
        #expect(view.projectPoint(SCNVector3(0, 2, 0)).y < 200)
    }

    @Test func primitivesAreClosedAndFaceOutward() {
        let shapes: [(SCNGeometry, volume: Float)] = [
            (SCNBox(width: 2, height: 3, length: 4, chamferRadius: 0), 24), (SCNBox(width: 20, height: 3.2, length: 30, chamferRadius: 1.2), 1857),
            (SCNSphere(radius: 2), 33.5), (SCNCylinder(radius: 1, height: 3), 9.42),
            (SCNCone(topRadius: 2, bottomRadius: 0, height: 3), 12.57), (SCNCone(topRadius: 2, bottomRadius: 1, height: 3), 21.99), (SCNTorus(ringRadius: 5, pipeRadius: 1), 98.7),
        ]
        for (geometry, expected) in shapes {
            let shape = geometry.shape
            var volume: Float = 0
            shape.source(.vertex)!.read { at in shape.source(.normal)!.read { normalAt in
                for indices in shape.elements.map(\.indices) {
                    for face in stride(from: 0, to: indices.count, by: 3) {
                        let c = (0..<3).map { at(Int(indices[face + $0]), .zero) }.map { SIMD3($0.x, $0.y, $0.z) }
                        volume += dot(c[0], cross(c[1], c[2])) / 6
                        let n = normalAt(Int(indices[face]), .zero), out = cross(c[1] - c[0], c[2] - c[0])
                        if length(out) > 1e-6 { #expect(dot(normalize(out), SIMD3(n.x, n.y, n.z)) > 0.5) }
                    }
                }
            } }
            #expect(abs(volume / expected - 1) < 0.03, "\(type(of: geometry)) has \(volume)")
        }
        // The top of a box shows a picture with its upper edge at the back.
        let top = SCNBox(width: 2, height: 2, length: 2, chamferRadius: 0).shape, start = Int(top.elements[4].indices.min()!)
        top.source(.vertex)!.read { #expect($0(start, .zero) == SIMD4(-1, 1, -1, 0)) }
        top.source(.texcoord)!.read { #expect($0(start, .zero) == .zero) }
    }

    @Test func aViewDrawsWhatChanged() {
        let renderer = RecordingRenderer()
        UIDisplay._renderer = renderer
        defer { UIDisplay._renderer = nil }
        let (view, box, _) = boxView()
        let glass = SCNNode(geometry: SCNSphere(radius: 0.5)), material = SCNMaterial()
        material.diffuse.contents = UIColor(white: 1, alpha: 0.5)
        glass.geometry?.materials = [material]
        view.scene!.rootNode.addChildNode(glass)
        glass.position = SCNVector3(0, 0, 3)
        UIDisplay._setShown(view, true)
        UIDisplay._frame(at: 0)
        #expect(renderer.frames == 1 && renderer.draws.count == 7 && renderer.meshes.count == 2 && renderer.programs.count == 1)
        // What shows others through it comes last.
        #expect(renderer.draws.last?.mesh == glass.geometry?.shape.onRenderer.id)
        UIDisplay._frame(at: 0.1)
        #expect(renderer.frames == 1)
        material.shaderModifiers = [.fragment: "uniform float uLow;\n#pragma body\nif (_surface.position.x < uLow) { discard_fragment(); }"]
        material.setValue(NSNumber(value: 0.25 as Float), forKey: "uLow")
        box.isHidden = true
        UIDisplay._frame(at: 0.2)
        #expect(renderer.frames == 2 && renderer.draws.count == 1 && renderer.programs.count == 2 && renderer.meshes.count == 2)
        #expect(renderer.uniforms.withUnsafeBytes { $0.loadUnaligned(fromByteOffset: 512 + 176, as: Float.self) } == 0.25)
        UIDisplay._rendererWasReset()
        renderer.meshes = [:]
        renderer.programs = [:]
        UIDisplay._frame(at: 0.3)
        #expect(renderer.frames == 3 && renderer.meshes.count == 1)
        UIDisplay._setShown(view, false)
        glass.isHidden = true
        UIDisplay._frame(at: 0.4)
        #expect(renderer.frames == 3)
    }

    @Test func withoutPerspectiveAllLooksAsLarge() {
        let (view, _, camera) = boxView()
        camera.camera!.usesOrthographicProjection = true
        camera.camera!.orthographicScale = 5
        // 10 are as high as the view, wherever they are.
        for z in [Float(-20), 0, 5] {
            #expect(near(view.projectPoint(SCNVector3(5, 5, z)), SCNVector3(400, 0, view.projectPoint(SCNVector3(0, 0, z)).z), 0.01))
        }
        let depths = [Float(-20), 0, 5].map { view.projectPoint(SCNVector3(0, 0, $0)).z }
        #expect(depths[0] > depths[1] && depths[1] > depths[2] && depths.allSatisfy { $0 > 0 && $0 < 1 })
        #expect(near(view.unprojectPoint(view.projectPoint(SCNVector3(1, 2, 3))), SCNVector3(1, 2, 3), 0.01))
        #expect(near(view.hitTest(CGPoint(x: 230, y: 200))[0].worldCoordinates, SCNVector3(0.75, 0, 1), 0.01) && view.hitTest(CGPoint(x: 245, y: 200)).isEmpty)
        let controller = view.defaultCameraController
        view.frame.size.width = 401
        view.frame.size.width = 400
        controller.translate(by: CGPoint(x: 40, y: 0))
        #expect(near(controller.target, SCNVector3(-1, 0, 0), 0.01))
        controller.zoom(by: 2)
        #expect(view.pointOfView!.camera!.orthographicScale == 2.5 && camera.camera!.orthographicScale == 5, "The app's camera stays as it is")
    }

    @Test func aGeometryKeepsItsShapeInItsCopies() {
        let one = SCNGeometry(sources: [SCNGeometrySource(vertices: [SCNVector3(0, 0, 0), SCNVector3(1, 0, 0), SCNVector3(0, 1, 0)])],
                              elements: [SCNGeometryElement(indices: [0, 1, 2] as [Int32], primitiveType: .triangles)])
        let two = one.copy() as! SCNGeometry
        two.firstMaterial = SCNMaterial()
        #expect(one.shape === two.shape && one.firstMaterial !== two.firstMaterial)
        #expect(one.shape.corners().count == 108)
        one.elements[0].primitiveRange = NSRange(location: 0, length: 0)
        #expect(two.elements[0].shown.isEmpty)
    }

    @Test func nodesMoveInATransactionThatTakesTime() {
        let node = SCNNode()
        SCNTransaction.begin()
        SCNTransaction.animationDuration = 10
        node.position = SCNVector3(10, 0, 0)
        node.opacity = 0
        SCNTransaction.commit()
        let now = SceneChanges.now
        #expect(node.position == SCNVector3(10, 0, 0) && node.isMoving)
        #expect(node.shown(at: now).position.x < 0.1)
        #expect(abs(node.shown(at: now + 5).position.x - 5) < 0.2)
        #expect(node.shown(at: now + 11).position.x == 10 && !node.isMoving)
        node.position = SCNVector3(0, 0, 0)
        #expect(!node.isMoving)
    }

    // MARK: Fingers

    private func drag(_ view: UIView, _ touches: _TouchDispatcher, from: [CGPoint], to: [CGPoint], start: Double = 0, ends: Bool = true) {
        touches.dispatch(_Touches(.began, from, time: start), in: view)
        for step in 1...10 {
            let part = CGFloat(step) / 10
            touches.dispatch(_Touches(.changed, zip(from, to).map { CGPoint(x: $0.x + ($1.x - $0.x) * part, y: $0.y + ($1.y - $0.y) * part) }, time: start + Double(step) / 60), in: view)
        }
        if ends { touches.dispatch(_Touches(.ended, [to[0]], time: start + 11.0 / 60), in: view) }
    }

    @Test func fingersMoveACameraOfTheViewsOwn() {
        let (view, _, camera) = boxView()
        view.allowsCameraControl = true
        let controller = view.defaultCameraController
        controller.maximumVerticalAngle = 80
        controller.minimumVerticalAngle = -5
        let touches = _TouchDispatcher()
        drag(view, touches, from: [CGPoint(x: 100, y: 200)], to: [CGPoint(x: 200, y: 200)])
        let free = view.pointOfView!
        #expect(free !== camera && camera.position == SCNVector3(0, 0, 10))
        // To the right turns the scene to the right: the camera goes to the left, at the same distance.
        #expect(free.position.x < -1 && abs(length(free.position.simd) - 10) < 0.01 && abs(free.position.y) < 0.01)
        drag(view, touches, from: [CGPoint(x: 100, y: 0)], to: [CGPoint(x: 100, y: 399)], start: 2)
        #expect(abs(asin(free.position.y / 10) * 180 / .pi - 80) < 0.5)
        drag(view, touches, from: [CGPoint(x: 100, y: 399)], to: [CGPoint(x: 100, y: 0)], start: 4)
        #expect(abs(asin(free.position.y / 10) * 180 / .pi + 5) < 0.5)
        let before = length(free.position.simd - controller.target.simd)
        drag(view, touches, from: [CGPoint(x: 150, y: 200), CGPoint(x: 250, y: 200)], to: [CGPoint(x: 100, y: 200), CGPoint(x: 300, y: 200)], start: 6)
        #expect(abs(length(free.position.simd - controller.target.simd) / before - 0.5) < 0.06)
        let target = controller.target
        drag(view, touches, from: [CGPoint(x: 150, y: 200), CGPoint(x: 250, y: 200)], to: [CGPoint(x: 150, y: 260), CGPoint(x: 250, y: 260)], start: 8)
        #expect(controller.target.y > target.y)
    }

    private final class Handler: UIGestureRecognizerDelegate {
        var said: [String] = [], mayBegin = true
        @MainActor func tapped(_ tap: UITapGestureRecognizer) { said.append("tap \(tap.numberOfTapsRequired)") }
        @MainActor func panned(_ pan: UIPanGestureRecognizer) { said.append("\(pan.state)") }
        func gestureRecognizerShouldBegin(_ gestureRecognizer: UIGestureRecognizer) -> Bool { !(gestureRecognizer is UIPanGestureRecognizer) || mayBegin }
    }

    @Test func recognizersTakeTurns() {
        let (view, _, camera) = boxView(), handler = Handler(), touches = _TouchDispatcher()
        view.allowsCameraControl = true
        let tap = UITapGestureRecognizer(target: handler, action: Selector(Handler.tapped(_:))), twice = UITapGestureRecognizer(target: handler, action: Selector(Handler.tapped(_:)))
        twice.numberOfTapsRequired = 2
        let pan = UIPanGestureRecognizer(target: handler, action: Selector(Handler.panned(_:)))
        pan.maximumNumberOfTouches = 1
        pan.delegate = handler
        view.gestureRecognizers?.forEach { $0.require(toFail: pan) }
        [tap, twice, pan].forEach(view.addGestureRecognizer)
        func tapAt(_ time: Double) {
            touches.dispatch(_Touches(.began, [CGPoint(x: 50, y: 50)], time: time), in: view)
            touches.dispatch(_Touches(.ended, [CGPoint(x: 51, y: 50)], time: time + 0.05), in: view)
        }
        tapAt(0)
        #expect(handler.said == ["tap 1"])
        tapAt(0.2)
        #expect(handler.said == ["tap 1", "tap 1", "tap 2"])
        tapAt(3)
        #expect(handler.said.count == 4)
        handler.said = []
        // The app's comes first: the camera stays.
        drag(view, touches, from: [CGPoint(x: 100, y: 200)], to: [CGPoint(x: 200, y: 200)], start: 5)
        #expect(handler.said.first == "began" && handler.said.last == "ended" && view.pointOfView === camera)
        // It does not want this one, so the camera takes it.
        handler.said = []
        handler.mayBegin = false
        drag(view, touches, from: [CGPoint(x: 100, y: 200)], to: [CGPoint(x: 200, y: 200)], start: 7)
        #expect(handler.said.isEmpty && view.pointOfView !== camera)
    }

    // MARK: Programs and pictures

    @Test func snippetsBecomeTheGPUsLanguage() {
        let snippet = Snippet("""
        uniform float uCut;
        #pragma body
        float3 world = (scn_frame.inverseViewTransform * float4(_surface.position, 1.0)).xyz; // where it is
        if (world.y > uCut) {
            discard_fragment();
        }
        float strength = clamp((world.y - 0.7) / 0.3, 0.0, 1.0);
        _surface.diffuse.rgb = mix(_surface.diffuse.rgb, float3(1.0, 0.2, 0.1), strength);
        _surface.emission.rgb += float3(0.5) * strength;
        """)
        #expect(snippet.uniforms == ["uCut"])
        #expect(snippet.body == """
        var world: vec3<f32> = (scn_frame.inverseViewTransform * vec4<f32>(_surface.position, 1.0)).xyz;
        if (world.y > uCut) {
        discard;
        }
        var strength: f32 = clamp((world.y - 0.7) / 0.3, 0.0, 1.0);
        _surface.diffuse = vec4<f32>(vec3<f32>(mix(_surface.diffuse.rgb, vec3<f32>(1.0, 0.2, 0.1), strength)), _surface.diffuse.a);
        _surface.emission = vec4<f32>(_surface.emission.rgb + (vec3<f32>(0.5) * strength), _surface.emission.a);
        """)
        #expect(Shader.of([.fragment: "a"]) === Shader.of([.fragment: "a"]) && Shader.of([:]).uniforms.isEmpty)
    }

    @Test func aPictureKeepsItsSteps() {
        let image = UIGraphicsImageRenderer(size: CGSize(width: 64, height: 32)).image { context in
            context.cgContext.setFillColor(UIColor(red: 1, green: 0.5, blue: 0, alpha: 1).cgColor)
            context.cgContext.fill(CGRect(x: 0, y: 0, width: 64, height: 32))
            context.cgContext.move(to: CGPoint(x: 1, y: 2))
            context.cgContext.addLine(to: CGPoint(x: 3, y: 4))
            context.cgContext.strokePath()
            NSString(string: "前 \"FRONT\"").draw(at: CGPoint(x: 5, y: 6), withAttributes: [.font: UIFont.systemFont(ofSize: 20, weight: .bold)])
        }
        #expect(image.size == CGSize(width: 64, height: 32))
        guard case .steps(let json) = image.cgImage!._source else { return #expect(Bool(false)) }
        #expect(json == #"{"height":32,"steps":[["fill","rgba(255,128,0,1.0)",0,0,64,32],["lines","rgba(0,0,0,1.0)",1,[[1,2,3,4]]],["text","rgba(0,0,0,1.0)",700,20,5,6,"前 \"FRONT\""]],"width":64}"#)
    }
    @MainActor @Test func aViewIsDrawnIntoAPicture() {
        let view = UIView(frame: CGRect(x: 5, y: 5, width: 20, height: 10)), inner = UIView(frame: CGRect(x: 10, y: 0, width: 10, height: 10))
        (view.backgroundColor, inner.backgroundColor) = (UIColor(red: 1, green: 0, blue: 0, alpha: 1), UIColor(red: 0, green: 0, blue: 1, alpha: 1))
        view.addSubview(inner)
        // The picture is of a part of what is drawn.
        var isWhole = false
        let image = UIGraphicsImageRenderer(bounds: CGRect(x: 10, y: 0, width: 30, height: 20)).image { _ in isWhole = view.drawHierarchy(in: CGRect(x: 0, y: 0, width: 40, height: 20), afterScreenUpdates: true) }
        guard case .steps(let json) = image.cgImage!._source else { return #expect(Bool(false)) }
        #expect(isWhole && json == #"{"height":20,"steps":[["fill","rgba(255,0,0,1.0)",-10,0,40,20],["fill","rgba(0,0,255,1.0)",10,0,20,20]],"width":30}"#, "\(json)")
        #expect(!view.drawHierarchy(in: view.bounds, afterScreenUpdates: false))
    }
}
