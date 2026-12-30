import Metal
import CoreVideo
import CoreMedia
import QuartzCore

// Passa cada quadro da câmera pelo visual escolhido. O resultado é um quadro pronto,
// usado na tela E no arquivo: o que aparece é exatamente o que fica gravado.

struct AjusteFilme {
    var visual: Visual
    var quadro: Quadro
    var espelhar = false
    var olho: Float = 0
}

// posições em Nucleo.h
private enum Pos {
    static let tempo = 0, quadro = 1, largS = 2, altS = 3, largB = 4, altB = 5, escX = 6, escY = 7
    static let moldX = 8, moldY = 9, falha = 10, olho = 11, espelho = 12, inicio = 13, visual = 16, total = 64
}

final class Filme {
    let device: MTLDevice
    private let fila: MTLCommandQueue
    private let pSinal: MTLRenderPipelineState
    private let pTempo: MTLRenderPipelineState
    private let pFita: MTLRenderPipelineState
    private var cache: CVMetalTextureCache?

    private let trava = NSLock()
    private var ajusteNovo: AjusteFilme?
    private var textoNovo: MTLTexture?
    private var falhaAlvo: Float = 0

    // só na fila de captura
    private var ajuste: AjusteFilme?
    private var texto: MTLTexture
    private var falha: Float = 0
    private var par = [Float](repeating: 0, count: Pos.total)
    private var baixo: MTLTexture?
    private var acumulado: [MTLTexture] = []
    private var piscina: CVPixelBufferPool?
    private var entrada = (w: 0, h: 0)
    private var contador = 0
    private var primeiro = true
    private let comeco = CACurrentMediaTime()

    static func criar() -> Filme? {
        guard let dev = MTLCreateSystemDefaultDevice(), let q = dev.makeCommandQueue(), let lib = dev.makeDefaultLibrary() else { return nil }
        func passo(_ nome: String, _ formato: MTLPixelFormat) -> MTLRenderPipelineState? {
            let d = MTLRenderPipelineDescriptor()
            d.vertexFunction = lib.makeFunction(name: "camarimVertice")
            d.fragmentFunction = lib.makeFunction(name: nome)
            d.colorAttachments[0].pixelFormat = formato
            return try? dev.makeRenderPipelineState(descriptor: d)
        }
        guard let a = passo("camarimSinal", .rgba16Float), let b = passo("camarimTempo", .rgba16Float), let c = passo("camarimFita", .bgra8Unorm) else { return nil }
        let vazio = MTLTextureDescriptor.texture2DDescriptor(pixelFormat: .bgra8Unorm, width: 1, height: 1, mipmapped: false)
        vazio.usage = .shaderRead
        guard let t = dev.makeTexture(descriptor: vazio) else { return nil }
        var zero: UInt32 = 0
        t.replace(region: MTLRegionMake2D(0, 0, 1, 1), mipmapLevel: 0, withBytes: &zero, bytesPerRow: 4)
        return Filme(dev, q, a, b, c, t)
    }

    private init(_ d: MTLDevice, _ q: MTLCommandQueue, _ a: MTLRenderPipelineState, _ b: MTLRenderPipelineState, _ c: MTLRenderPipelineState, _ vazio: MTLTexture) {
        device = d
        fila = q
        pSinal = a
        pTempo = b
        pFita = c
        semTexto = vazio
        texto = vazio
        let uso = MTLTextureUsage([.shaderRead, .renderTarget]).rawValue
        let atributos = [kCVMetalTextureUsage as String: NSNumber(value: uso)] as CFDictionary
        CVMetalTextureCacheCreate(nil, nil, d, atributos, &cache)
    }

    private let semTexto: MTLTexture

    // MARK: ajustes (qualquer fila)

    func usar(_ a: AjusteFilme) {
        trava.lock()
        ajusteNovo = a
        trava.unlock()
    }

    func usarTexto(_ t: MTLTexture?) {
        trava.lock()
        textoNovo = t ?? semTexto
        trava.unlock()
    }

    func fitaRuim(_ on: Bool) {
        trava.lock()
        falhaAlvo = on ? 1 : 0
        trava.unlock()
    }

    // MARK: quadro a quadro (fila de captura)

    func processar(_ pb: CVPixelBuffer) -> CVPixelBuffer? {
        trava.lock()
        let novo = ajusteNovo
        ajusteNovo = nil
        if let t = textoNovo { texto = t; textoNovo = nil }
        let alvo = falhaAlvo
        trava.unlock()

        let w = CVPixelBufferGetWidth(pb)
        let h = CVPixelBufferGetHeight(pb)
        let trocou = novo.map { $0.visual != ajuste?.visual || $0.quadro != ajuste?.quadro } ?? false
        if let novo { ajuste = novo }
        guard let aj = ajuste else { return nil }
        if novo != nil || entrada.w != w || entrada.h != h {
            if trocou || entrada.w != w || entrada.h != h { primeiro = true }
            entrada = (w, h)
            guard preparar(aj, w, h) else { return nil }
        }
        guard let baixo, acumulado.count == 2, let piscina, let cache else { return nil }

        var saida: CVPixelBuffer?
        CVPixelBufferPoolCreatePixelBuffer(nil, piscina, &saida)
        guard let saida, let tCam = textura(pb, cache), let tSai = textura(saida, cache), let cmd = fila.makeCommandBuffer() else { return nil }

        falha += (alvo - falha) * 0.35
        if falha < 0.01 { falha = 0 }
        par[Pos.tempo] = Float((CACurrentMediaTime() - comeco).truncatingRemainder(dividingBy: 1800))
        par[Pos.quadro] = Float(contador % 7200)
        par[Pos.falha] = falha
        par[Pos.inicio] = primeiro ? 1 : 0

        let agora = acumulado[contador % 2]
        let antes = primeiro ? agora : acumulado[1 - contador % 2]
        passo(cmd, pSinal, baixo, [tCam.0])
        mips(cmd, baixo)
        passo(cmd, pTempo, agora, [baixo, acumulado[1 - contador % 2]])
        mips(cmd, agora)
        passo(cmd, pFita, tSai.0, [agora, antes, texto])
        cmd.commit()
        cmd.waitUntilCompleted() // poucos milésimos; garante o quadro pronto antes de gravar
        withExtendedLifetime((tCam.1, tSai.1)) {}
        contador += 1
        primeiro = false
        if contador % 120 == 0 { CVMetalTextureCacheFlush(cache, 0) }
        return cmd.status == .completed ? saida : nil
    }

    private func passo(_ cmd: MTLCommandBuffer, _ p: MTLRenderPipelineState, _ alvo: MTLTexture, _ entradas: [MTLTexture]) {
        let d = MTLRenderPassDescriptor()
        d.colorAttachments[0].texture = alvo
        d.colorAttachments[0].loadAction = .dontCare
        d.colorAttachments[0].storeAction = .store
        guard let e = cmd.makeRenderCommandEncoder(descriptor: d) else { return }
        var escala = SIMD2<Float>(1, 1)
        e.setRenderPipelineState(p)
        e.setVertexBytes(&escala, length: MemoryLayout<SIMD2<Float>>.stride, index: 0)
        e.setFragmentBytes(par, length: MemoryLayout<Float>.stride * par.count, index: 0)
        for (i, t) in entradas.enumerated() { e.setFragmentTexture(t, index: i) }
        e.drawPrimitives(type: .triangleStrip, vertexStart: 0, vertexCount: 4)
        e.endEncoding()
    }

    private func mips(_ cmd: MTLCommandBuffer, _ t: MTLTexture) {
        guard let b = cmd.makeBlitCommandEncoder() else { return }
        b.generateMipmaps(for: t)
        b.endEncoding()
    }

    private func textura(_ pb: CVPixelBuffer, _ cache: CVMetalTextureCache) -> (MTLTexture, CVMetalTexture)? {
        var cv: CVMetalTexture?
        CVMetalTextureCacheCreateTextureFromImage(nil, cache, pb, nil, .bgra8Unorm, CVPixelBufferGetWidth(pb), CVPixelBufferGetHeight(pb), 0, &cv)
        guard let cv, let t = CVMetalTextureGetTexture(cv) else { return nil }
        return (t, cv)
    }

    private func preparar(_ a: AjusteFilme, _ cw: Int, _ ch: Int) -> Bool {
        let q = a.quadro
        let conteudo = q.conteudo
        let menor = Double(a.visual.linhas)
        // múltiplos de 16: os blocos de 8×8 fecham certinho
        func m16(_ x: Double) -> Int { max(16, Int((x / 16).rounded()) * 16) }
        let bw = m16(conteudo < 1 ? menor : menor * conteudo)
        let bh = m16(conteudo < 1 ? menor / conteudo : menor)
        if baixo?.width != bw || baixo?.height != bh {
            let d = MTLTextureDescriptor.texture2DDescriptor(pixelFormat: .rgba16Float, width: bw, height: bh, mipmapped: true)
            d.mipmapLevelCount = min(d.mipmapLevelCount, 6)
            d.usage = [.renderTarget, .shaderRead]
            d.storageMode = .private
            guard let x = device.makeTexture(descriptor: d), let y = device.makeTexture(descriptor: d), let z = device.makeTexture(descriptor: d) else { return false }
            primeiro = true
            baixo = x
            acumulado = [y, z]
        }
        if par[Pos.largS] != Float(q.l) || par[Pos.altS] != Float(q.a) || piscina == nil {
            let atributos: [String: Any] = [
                kCVPixelBufferPixelFormatTypeKey as String: kCVPixelFormatType_32BGRA,
                kCVPixelBufferWidthKey as String: q.l,
                kCVPixelBufferHeightKey as String: q.a,
                kCVPixelBufferMetalCompatibilityKey as String: true,
                kCVPixelBufferIOSurfacePropertiesKey as String: [String: Any](),
            ]
            var p: CVPixelBufferPool?
            CVPixelBufferPoolCreate(nil, nil, atributos as CFDictionary, &p)
            guard let p else { return false }
            piscina = p
        }
        let s = Double(q.l) / Double(q.a)
        let esc = Filme.recorte(camera: Double(cw) / Double(max(ch, 1)), conteudo: conteudo)
        par[Pos.largS] = Float(q.l)
        par[Pos.altS] = Float(q.a)
        par[Pos.largB] = Float(bw)
        par[Pos.altB] = Float(bh)
        par[Pos.escX] = Float(esc.x)
        par[Pos.escY] = Float(esc.y)
        par[Pos.moldX] = Float(max(1, s / conteudo))
        par[Pos.moldY] = Float(max(1, conteudo / s))
        par[Pos.olho] = a.olho
        par[Pos.espelho] = a.espelhar ? -1 : 1
        for (i, v) in Catalogo.unico.valores(a.visual).enumerated() where Pos.visual + i < Pos.total { par[Pos.visual + i] = v }
        return true
    }

    // parte da câmera que entra na imagem (celular em pé + vídeo deitado = faixa do meio)
    static func recorte(camera: Double, conteudo: Double) -> (x: Double, y: Double) {
        (min(1, conteudo / camera), min(1, camera / conteudo))
    }

    // ponto da tela (0 a 1, dentro do vídeo) -> ponto da câmera (0 a 1)
    static func pontoNaCamera(_ p: CGPoint, quadro q: Quadro, camera: CGSize, espelhar: Bool) -> CGPoint {
        let s = Double(q.l) / Double(q.a)
        let v = CGPoint(x: (p.x - 0.5) * max(1, s / q.conteudo) + 0.5, y: (p.y - 0.5) * max(1, q.conteudo / s) + 0.5)
        let e = recorte(camera: Double(camera.width / max(camera.height, 1)), conteudo: q.conteudo)
        let x = min(max(v.x, 0), 1) - 0.5
        let y = min(max(v.y, 0), 1) - 0.5
        return CGPoint(x: 0.5 + x * e.x * (espelhar ? -1 : 1), y: 0.5 + y * e.y)
    }
}
