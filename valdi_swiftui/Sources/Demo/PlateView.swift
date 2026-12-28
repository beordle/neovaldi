import SceneKit
import SwiftUI

/// Models on a plate, which one finger turns, two move and bring nearer, and a tap chooses.
struct PlateView: View {
    @State private var chosen: String?
    @State private var height = 40.0

    var body: some View {
        ZStack(alignment: .bottom) {
            PlateScene(chosen: $chosen, height: height).ignoresSafeArea()
            VStack(spacing: 10) {
                Text(chosen.map { "选中：\($0)" } ?? "点一下模型来选中").font(.headline)
                HStack {
                    Text("切到 \(Int(height)) 毫米").font(.subheadline)
                    Slider(value: $height, in: 0...40)
                }
            }
            .padding(16)
            .background(.regularMaterial, in: RoundedRectangle(cornerRadius: 20))
            .padding(16)
        }
    }
}

private struct PlateScene: UIViewRepresentable {
    @Binding var chosen: String?
    let height: Double

    final class Coordinator {
        var parent: PlateScene
        var models: [SCNNode] = []
        init(_ parent: PlateScene) { self.parent = parent }

        @MainActor func tapped(_ tap: UITapGestureRecognizer) {
            guard let view = tap.view as? SCNView else { return }
            parent.chosen = view.hitTest(tap.location(in: view)).first?.node.name
        }
    }
    func makeCoordinator() -> Coordinator { Coordinator(self) }

    func makeUIView(context: Context) -> SCNView {
        let view = SCNView(frame: .zero), scene = SCNScene()
        scene.background.contents = UIColor(red: 0.07, green: 0.08, blue: 0.1, alpha: 1)
        view.scene = scene
        let camera = SCNNode()
        camera.camera = SCNCamera()
        camera.camera?.fieldOfView = 40
        camera.camera?.zFar = 2000
        camera.position = SCNVector3(110, 150, 260)
        camera.look(at: SCNVector3(0, 10, 0))
        scene.rootNode.addChildNode(camera)
        view.pointOfView = camera
        view.allowsCameraControl = true
        view.defaultCameraController.maximumVerticalAngle = 88
        view.defaultCameraController.minimumVerticalAngle = -5
        view.defaultCameraController.inertiaEnabled = true

        for (type, intensity, angles) in [(SCNLight.LightType.directional, 1000.0, SCNVector3(-1.1, 0.7, 0)), (.ambient, 350, SCNVector3())] {
            let light = SCNNode()
            light.light = SCNLight()
            light.light?.type = type
            light.light?.intensity = intensity
            light.eulerAngles = angles
            scene.rootNode.addChildNode(light)
        }
        let plate = SCNNode(geometry: SCNBox(width: 180, height: 3, length: 180, chamferRadius: 1.2)), top = SCNMaterial(), side = SCNMaterial()
        top.diffuse.contents = Self.plateTop()
        side.diffuse.contents = UIColor(white: 0.16, alpha: 1)
        plate.geometry?.materials = [side, side, side, side, top, side]
        plate.position = SCNVector3(0, -1.5, 0)
        scene.rootNode.addChildNode(plate)

        let shapes: [(String, SCNGeometry, SCNVector3, UIColor)] = [
            ("方块", SCNBox(width: 40, height: 40, length: 40, chamferRadius: 3), SCNVector3(0, 20, 0), UIColor(red: 0.95, green: 0.45, blue: 0.2, alpha: 1)),
            ("圆柱", SCNCylinder(radius: 16, height: 40), SCNVector3(-52, 20, 30), UIColor(red: 0.2, green: 0.65, blue: 0.95, alpha: 1)),
            ("圆环", SCNTorus(ringRadius: 18, pipeRadius: 6), SCNVector3(52, 6, 30), UIColor(red: 0.3, green: 0.8, blue: 0.45, alpha: 1)),
        ]
        for (name, geometry, place, color) in shapes {
            let node = SCNNode(geometry: geometry), material = SCNMaterial()
            material.diffuse.contents = color
            material.roughness.contents = 0.4
            material.lightingModel = .physicallyBased
            material.isDoubleSided = true
            // What is above the cut is not shown, and the cut glows.
            material.shaderModifiers = [.fragment: """
                uniform float uCut;
                #pragma body
                float3 place = (scn_frame.inverseViewTransform * float4(_surface.position, 1.0)).xyz;
                if (place.y > uCut + 0.05) { discard_fragment(); }
                if (uCut - place.y < 0.8 && uCut < 39.5) { _output.color.rgb = float3(1.0, 0.85, 0.3); }
                """]
            geometry.materials = [material]
            node.name = name
            node.position = place
            scene.rootNode.addChildNode(node)
            context.coordinator.models.append(node)
        }
        view.addGestureRecognizer(UITapGestureRecognizer(target: context.coordinator, action: Selector(Coordinator.tapped(_:))))
        view.isPlaying = true
        return view
    }

    func updateUIView(_ view: SCNView, context: Context) {
        context.coordinator.parent = self
        for node in context.coordinator.models {
            let material = node.geometry?.firstMaterial
            material?.setValue(NSNumber(value: Float(height)), forKey: "uCut")
            material?.emission.contents = UIColor(white: node.name == chosen ? 0.25 : 0, alpha: 1)
        }
    }

    private static func plateTop() -> UIImage {
        UIGraphicsImageRenderer(size: CGSize(width: 1024, height: 1024)).image { context in
            let cg = context.cgContext
            cg.setFillColor(UIColor(white: 0.2, alpha: 1).cgColor)
            cg.fill(CGRect(x: 0, y: 0, width: 1024, height: 1024))
            cg.setStrokeColor(UIColor(white: 0.36, alpha: 1).cgColor)
            for line in 0...18 {
                let at = CGFloat(line) * 1024 / 18
                cg.setLineWidth(line % 3 == 0 ? 3 : 1)
                cg.move(to: CGPoint(x: at, y: 0))
                cg.addLine(to: CGPoint(x: at, y: 1024))
                cg.move(to: CGPoint(x: 0, y: at))
                cg.addLine(to: CGPoint(x: 1024, y: at))
                cg.strokePath()
            }
            NSString(string: "前 FRONT").draw(at: CGPoint(x: 380, y: 930), withAttributes: [.font: UIFont.systemFont(ofSize: 60, weight: .bold), .foregroundColor: UIColor(white: 0.8, alpha: 1)])
        }
    }
}
