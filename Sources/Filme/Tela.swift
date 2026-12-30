import MetalKit
import SwiftUI
import CoreVideo

// Mostra o último quadro pronto, inteiro, centralizado.
final class Tela: NSObject, MTKViewDelegate {
    let device: MTLDevice
    private let fila: MTLCommandQueue
    private let passo: MTLRenderPipelineState
    private var cache: CVMetalTextureCache?
    private let trava = NSLock()
    private var ultimo: CVPixelBuffer?
    private var numero = 0
    private var desenhado = -1
    private var sujo = true

    init?(_ dev: MTLDevice) {
        guard let q = dev.makeCommandQueue(), let lib = dev.makeDefaultLibrary() else { return nil }
        let d = MTLRenderPipelineDescriptor()
        d.vertexFunction = lib.makeFunction(name: "camarimVertice")
        d.fragmentFunction = lib.makeFunction(name: "camarimTela")
        d.colorAttachments[0].pixelFormat = .bgra8Unorm
        guard let p = try? dev.makeRenderPipelineState(descriptor: d) else { return nil }
        device = dev
        fila = q
        passo = p
        super.init()
        CVMetalTextureCacheCreate(nil, nil, dev, nil, &cache)
    }

    func mostrar(_ pb: CVPixelBuffer) {
        trava.lock()
        ultimo = pb
        numero &+= 1
        trava.unlock()
    }

    func mtkView(_ view: MTKView, drawableSizeWillChange size: CGSize) { sujo = true }

    func draw(in view: MTKView) {
        trava.lock()
        let pb = ultimo
        let n = numero
        trava.unlock()
        if n == desenhado && !sujo { return }
        guard let pb, let cache, let alvo = view.currentDrawable, let d = view.currentRenderPassDescriptor, let cmd = fila.makeCommandBuffer() else { return }
        let w = CVPixelBufferGetWidth(pb), h = CVPixelBufferGetHeight(pb)
        var cv: CVMetalTexture?
        CVMetalTextureCacheCreateTextureFromImage(nil, cache, pb, nil, .bgra8Unorm, w, h, 0, &cv)
        let s = view.drawableSize
        guard let cv, let t = CVMetalTextureGetTexture(cv), s.width > 1, s.height > 1 else { return }
        desenhado = n
        sujo = false
        let va = Float(s.width / s.height), ia = Float(w) / Float(h)
        var escala = ia > va ? SIMD2<Float>(1, va / ia) : SIMD2<Float>(ia / va, 1)
        d.colorAttachments[0].clearColor = MTLClearColor(red: 0, green: 0, blue: 0, alpha: 1)
        d.colorAttachments[0].loadAction = .clear
        guard let e = cmd.makeRenderCommandEncoder(descriptor: d) else { return }
        e.setRenderPipelineState(passo)
        e.setVertexBytes(&escala, length: MemoryLayout<SIMD2<Float>>.stride, index: 0)
        e.setFragmentTexture(t, index: 0)
        e.drawPrimitives(type: .triangleStrip, vertexStart: 0, vertexCount: 4)
        e.endEncoding()
        cmd.present(alvo)
        cmd.addCompletedHandler { _ in withExtendedLifetime((cv, pb)) {} }
        cmd.commit()
    }
}

struct TelaView: UIViewRepresentable {
    let tela: Tela
    func makeUIView(context: Context) -> MTKView {
        let v = MTKView(frame: .zero, device: tela.device)
        v.colorPixelFormat = .bgra8Unorm
        v.preferredFramesPerSecond = 60
        v.backgroundColor = .black
        v.isUserInteractionEnabled = false
        v.delegate = tela
        return v
    }
    func updateUIView(_ v: MTKView, context: Context) {}
}
