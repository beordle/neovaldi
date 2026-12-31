import UIKit

/// All that the renderer needs for one picture of a scene.
@MainActor struct SceneFrame {
    private(set) var draws: [_MeshDraw] = []
    private(set) var uniforms: [UInt8] = []
    /// Whether a node is on its way, so that the next picture is another.
    private(set) var isMoving = false
    private var things: [(geometry: SCNGeometry, material: SCNMaterial)] = []

    private struct Part {
        let node: SCNNode, geometry: SCNGeometry, element: Int, material: SCNMaterial, matrix: Matrix, opacity: Float, depth: Float
        var isTransparent: Bool { opacity * Float(material.transparency) * material.diffuse.color.w < 1 }
    }

    init(_ scene: SCNScene?, _ pointOfView: SCNNode?, _ size: CGSize, _ time: Double) {
        guard let scene, let pointOfView, let camera = pointOfView.camera else { return }
        let toWorld = pointOfView.worldMatrix(at: time), toEye = toWorld.inverse
        var parts: [Part] = [], ambient = SIMD4<Float>.zero, lights: [(direction: SIMD3<Float>, color: SIMD4<Float>)] = []
        var moves = pointOfView.isMoving
        func gather(_ node: SCNNode, _ outside: Matrix, _ opacity: Float) {
            guard !node.isHidden else { return }
            let placement = node.shown(at: time), matrix = outside * placement.matrix, opacity = opacity * placement.opacity
            moves = moves || node.isMoving
            if let light = node.light {
                if light.type == .ambient { ambient += light.light } else {
                    lights.append((normalize(toEye.direction(matrix.direction(SIMD3(0, 0, -1)))), light.light))
                }
            }
            if let geometry = node.geometry, opacity > 0, !geometry.materials.isEmpty {
                let bounds = geometry.shape.bounds
                let depth = bounds.map { -toEye.point(matrix.point(($0.low + $0.high) / 2)).z } ?? 0
                for element in geometry.elements.indices {
                    parts.append(Part(node: node, geometry: geometry, element: element, material: geometry.materials[element % geometry.materials.count],
                                      matrix: matrix, opacity: opacity, depth: depth))
                }
            }
            for child in node.childNodes { gather(child, matrix, opacity) }
        }
        gather(scene.rootNode, .identity, 1)
        isMoving = moves

        precondition(lights.count <= 4, "A scene has at most four lights with a direction")
        // In order; then what hides others before what shows them through; that from the back.
        parts = parts.enumerated().sorted { a, b in
            if a.element.node.renderingOrder != b.element.node.renderingOrder { return a.element.node.renderingOrder < b.element.node.renderingOrder }
            if a.element.isTransparent != b.element.isTransparent { return b.element.isTransparent }
            if a.element.isTransparent, a.element.depth != b.element.depth { return a.element.depth > b.element.depth }
            return a.offset < b.offset
        }.map(\.element)

        var writer = Writer()
        writer.write(camera.projection(size) * toEye)
        writer.write(toEye)
        writer.write(toWorld)
        ambient.w = Float(lights.count)
        writer.write(ambient)
        for light in lights { writer.write(SIMD4(light.direction, 0)); writer.write(light.color) }
        writer.fill(to: 336)
        writer.write(camera.projection(size))
        writer.fill(to: 512)
        for part in parts {
            let element = part.geometry.elements[part.element], shown = element.shown
            guard !shown.isEmpty else { continue }
            let material = part.material, start = writer.bytes.count
            writer.write(part.matrix)
            let normals = part.matrix.normals
            writer.write(normals.0); writer.write(normals.1); writer.write(normals.2)
            writer.write(material.diffuse.color)
            writer.write(material.emission.color)
            writer.write(material.specular.color)
            writer.write(SIMD4(material.roughness.number, material.metalness.number, Float(material.shininess), part.opacity * Float(material.transparency)))
            let custom = material.currentShader.uniforms.map { material.uniforms[$0] ?? 0 } + Array(repeating: 0, count: 16)
            for row in 0..<4 { writer.write(SIMD4(custom[row * 4], custom[row * 4 + 1], custom[row * 4 + 2], custom[row * 4 + 3])) }
            let model: Float = switch material.lightingModel { case .constant: 0; case .blinn: 2; case .physicallyBased: 3; default: 1 }
            writer.write(SIMD4(model, material.diffuse.image == nil ? 0 : 1, 0, 0))
            writer.fill(to: start + Shader.drawSize)
            var options: _MeshDraw.Options = []
            if element.primitiveType == .line { options.insert(.lines) }
            if material.isDoubleSided { options.insert(.doubleSided) }
            if material.writesToDepthBuffer { options.insert(.writesDepth) }
            if material.readsFromDepthBuffer { options.insert(.readsDepth) }
            let corners = element.cornersPerPrimitive
            draws.append(_MeshDraw(program: material.currentShader.id, mesh: part.geometry.shape.onRenderer.id, picture: material.diffuse.onRenderer?.id ?? 0,
                                   firstIndex: part.geometry.shape.starts[part.element] + shown.lowerBound * corners, indexCount: shown.count * corners, options: options))
            things.append((part.geometry, material))
        }
        uniforms = writer.bytes
    }

    /// Hands over what the renderer does not have yet.
    func upload(to renderer: any _MeshRenderer) {
        for (geometry, material) in things {
            let shape = geometry.shape, shader = material.currentShader
            if shader.onRenderer.isMissing() { renderer.setProgram(shader.id, shader.source) }
            if let image = material.diffuse.image, let thing = material.diffuse.onRenderer, thing.isMissing() { renderer.setPicture(thing.id, image) }
            guard shape.onRenderer.isMissing() else { continue }
            let indices = shape.elements.flatMap(\.indices)
            shape.corners().withUnsafeBytes { corners in indices.withUnsafeBytes { renderer.setMesh(shape.onRenderer.id, corners: corners, indices: $0) } }
        }
    }
}

/// Lays numbers out as the shaders read them.
private struct Writer {
    var bytes: [UInt8] = []
    mutating func write(_ v: SIMD4<Float>) { withUnsafeBytes(of: v) { bytes.append(contentsOf: $0) } }
    mutating func write(_ m: Matrix) { write(m.columns.0); write(m.columns.1); write(m.columns.2); write(m.columns.3) }
    mutating func fill(to size: Int) { bytes.append(contentsOf: repeatElement(0, count: size - bytes.count)) }
}
