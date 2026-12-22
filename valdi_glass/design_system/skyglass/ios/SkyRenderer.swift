import MetalKit
import UIKit

private struct Scene: Decodable {
    var size: [Float] = [0, 0]
    var phase: Float = 1
    var wind: Float = 12
    var playing = false
    var refraction = true
    var effect: [Float]? = nil
    var pulse: Int? = nil
    var immediatePhase: Bool? = nil
    var reduceMotion: Bool? = nil
    var panes: [[Float]] = Array(repeating: Array(repeating: 0, count: 4), count: 3)
}

final class SkyRenderer: NSObject, MTKViewDelegate {
    private let queue: MTLCommandQueue
    private let skyPass: MTLRenderPipelineState
    private let glassPass: MTLRenderPipelineState
    private var skyTexture: MTLTexture?
    private var scene = Scene()
    private var phase: Float = 1
    private var drift: Float = 0
    private var lastFrame: CFTimeInterval?
    private var settleUntil: CFTimeInterval = 0
    private var pulseStarted: CFTimeInterval = 0
    private var active = true

    init(view: MTKView, device: MTLDevice) throws {
        guard let url = Bundle.main.url(forResource: "default", withExtension: "metallib"),
              let queue = device.makeCommandQueue() else {
            throw NSError(domain: "SkyglassMetal", code: 1)
        }
        let library = try device.makeLibrary(URL: url)
        self.queue = queue
        skyPass = try Self.pipeline(device: device, library: library, fragment: "skyFragment", format: .rgba8Unorm)
        glassPass = try Self.pipeline(device: device, library: library, fragment: "glassFragment", format: view.colorPixelFormat)
        super.init()
        view.preferredFramesPerSecond = 30
        view.isPaused = true
        view.delegate = self
    }

    func update(json: String, view: MTKView) {
        guard let next = try? JSONDecoder().decode(Scene.self, from: Data(json.utf8)),
              next.size.count == 2, next.panes.count == 3,
              next.panes.allSatisfy({ $0.count == 4 }) else { return }
        let now = CACurrentMediaTime()
        if next.phase != scene.phase && next.immediatePhase != true { settleUntil = now + 0.95 }
        if next.pulse != scene.pulse && (next.pulse ?? 0) > 0 {
            pulseStarted = now
            if next.reduceMotion != true { settleUntil = now + 1.10 }
        }
        scene = next
        if active {
            view.isPaused = false
        }
    }

    func setActive(_ active: Bool, view: MTKView) {
        self.active = active
        lastFrame = nil
        view.isPaused = !active
    }

    private static func pipeline(device: MTLDevice, library: MTLLibrary, fragment: String, format: MTLPixelFormat) throws -> MTLRenderPipelineState {
        let descriptor = MTLRenderPipelineDescriptor()
        descriptor.vertexFunction = library.makeFunction(name: "fullscreen")
        descriptor.fragmentFunction = library.makeFunction(name: fragment)
        descriptor.colorAttachments[0].pixelFormat = format
        return try device.makeRenderPipelineState(descriptor: descriptor)
    }

    func mtkView(_ view: MTKView, drawableSizeWillChange size: CGSize) {
        guard let device = view.device, size.width > 0, size.height > 0 else { return }
        let descriptor = MTLTextureDescriptor.texture2DDescriptor(
            pixelFormat: .rgba8Unorm, width: max(1, Int(size.width * 0.42)),
            height: max(1, Int(size.height * 0.42)), mipmapped: false
        )
        descriptor.storageMode = .private
        descriptor.usage = [.renderTarget, .shaderRead]
        skyTexture = device.makeTexture(descriptor: descriptor)
    }

    func draw(in view: MTKView) {
        if skyTexture == nil { mtkView(view, drawableSizeWillChange: view.drawableSize) }
        guard let skyTexture, let drawable = view.currentDrawable,
              let glassDescriptor = view.currentRenderPassDescriptor,
              let command = queue.makeCommandBuffer() else { return }

        let now = CACurrentMediaTime()
        let seconds = lastFrame.map { Float(min(now - $0, 0.08)) } ?? 0
        lastFrame = now
        if scene.playing { drift += seconds * scene.wind * 0.0018 }
        if scene.immediatePhase == true || scene.reduceMotion == true {
            phase = scene.phase
        } else {
            phase += (scene.phase - phase) * (1 - exp(-8 * seconds))
        }

        let width = scene.size[0] > 0 ? scene.size[0] : Float(view.bounds.width)
        let height = scene.size[1] > 0 ? scene.size[1] : Float(view.bounds.height)
        var skyUniform = SIMD4(width, height, phase, drift)
        let parameters = scene.effect.flatMap { $0.count == 4 ? $0 : nil } ?? [0, 0, 0, 0]
        let amount = parameters[0] == 2 ? (scene.reduceMotion == true ? 0.35 : Float(now - pulseStarted)) : parameters[3]
        let effect = SIMD4(parameters[0], parameters[1], parameters[2], amount)
        let glassUniforms = [SIMD4(width, height, scene.refraction ? 1 : 0, 0)] +
            scene.panes.map { SIMD4($0[0], $0[1], $0[2], $0[3]) } + [effect]
        let offscreen = MTLRenderPassDescriptor()
        offscreen.colorAttachments[0].texture = skyTexture
        offscreen.colorAttachments[0].loadAction = .dontCare
        offscreen.colorAttachments[0].storeAction = .store

        if let encoder = command.makeRenderCommandEncoder(descriptor: offscreen) {
            encoder.setRenderPipelineState(skyPass)
            encoder.setFragmentBytes(&skyUniform, length: MemoryLayout<SIMD4<Float>>.stride, index: 0)
            encoder.drawPrimitives(type: .triangle, vertexStart: 0, vertexCount: 3)
            encoder.endEncoding()
        }
        if let encoder = command.makeRenderCommandEncoder(descriptor: glassDescriptor) {
            encoder.setRenderPipelineState(glassPass)
            encoder.setFragmentTexture(skyTexture, index: 0)
            glassUniforms.withUnsafeBytes {
                encoder.setFragmentBytes($0.baseAddress!, length: $0.count, index: 0)
            }
            encoder.drawPrimitives(type: .triangle, vertexStart: 0, vertexCount: 3)
            encoder.endEncoding()
        }
        command.present(drawable)
        command.commit()

        if !active || ((!scene.playing || scene.wind == 0) && now >= settleUntil) {
            view.isPaused = true
            lastFrame = nil
        }
    }
}
