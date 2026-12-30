import AVFoundation

// Som de microfone de câmera velha, gravado junto. Trabalha na fila de captura.
final class SomVelho {
    private struct Tipo {
        var grave: Float   // corta abaixo (Hz)
        var agudo: Float   // corta acima (Hz)
        var forca: Float   // quanto empurra o volume contra o limite
        var saida: Float
        var chiado: Float
    }
    private static let tipos: [String: Tipo] = [
        "hi8": Tipo(grave: 160, agudo: 7500, forca: 2.2, saida: 0.72, chiado: 0.0022),
        "vhs": Tipo(grave: 120, agudo: 5200, forca: 2.0, saida: 0.72, chiado: 0.0045),
        "dv": Tipo(grave: 130, agudo: 13000, forca: 1.6, saida: 0.80, chiado: 0.0008),
        "celular": Tipo(grave: 380, agudo: 3400, forca: 3.6, saida: 0.62, chiado: 0.0015),
        "estourado": Tipo(grave: 60, agudo: 9000, forca: 7.0, saida: 0.62, chiado: 0.0006),
    ]

    private let trava = NSLock()
    private var nome = "limpo"
    private var passaAlta: [Float] = [0, 0]
    private var baixa1: [Float] = [0, 0]
    private var baixa2: [Float] = [0, 0]
    private var semente: UInt32 = 22222

    func usar(_ n: String) {
        trava.lock()
        nome = n
        trava.unlock()
    }

    func processar(_ sb: CMSampleBuffer) -> CMSampleBuffer? {
        trava.lock()
        let n = nome
        trava.unlock()
        guard let t = Self.tipos[n],
              let fmt = CMSampleBufferGetFormatDescription(sb),
              let asbd = CMAudioFormatDescriptionGetStreamBasicDescription(fmt)?.pointee,
              let bloco = CMSampleBufferGetDataBuffer(sb) else { return nil }
        let flut = (asbd.mFormatFlags & kAudioFormatFlagIsFloat) != 0
        let bits = Int(asbd.mBitsPerChannel)
        guard (flut && bits == 32) || (!flut && bits == 16) else { return nil }
        let canais = max(1, Int(asbd.mChannelsPerFrame))
        let junto = canais == 1 || (asbd.mFormatFlags & kAudioFormatFlagIsNonInterleaved) == 0
        guard junto else { return nil }
        let total = CMBlockBufferGetDataLength(bloco)
        guard total > 0 else { return nil }
        let taxa = Float(max(asbd.mSampleRate, 8000))
        let kA = 1 - exp(-2 * Float.pi * t.grave / taxa)
        let kB = 1 - exp(-2 * Float.pi * t.agudo / taxa)

        var dados = [UInt8](repeating: 0, count: total)
        guard CMBlockBufferCopyDataBytes(bloco, atOffset: 0, dataLength: total, destination: &dados) == noErr else { return nil }
        dados.withUnsafeMutableBytes { cru in
            if flut {
                let p = cru.bindMemory(to: Float.self)
                for i in 0..<p.count { p[i] = amostra(p[i], min(i % canais, 1), t, kA, kB) }
            } else {
                let p = cru.bindMemory(to: Int16.self)
                for i in 0..<p.count { p[i] = Int16(max(-1, min(1, amostra(Float(p[i]) / 32768, min(i % canais, 1), t, kA, kB))) * 32767) }
            }
        }

        var novo: CMBlockBuffer?
        guard CMBlockBufferCreateWithMemoryBlock(allocator: kCFAllocatorDefault, memoryBlock: nil, blockLength: total, blockAllocator: kCFAllocatorDefault,
                                                 customBlockSource: nil, offsetToData: 0, dataLength: total, flags: kCMBlockBufferAssureMemoryNowFlag,
                                                 blockBufferOut: &novo) == noErr, let novo,
              CMBlockBufferReplaceDataBytes(with: dados, blockBuffer: novo, offsetIntoDestination: 0, dataLength: total) == noErr else { return nil }
        var pronto: CMSampleBuffer?
        CMAudioSampleBufferCreateReadyWithPacketDescriptions(allocator: kCFAllocatorDefault, dataBuffer: novo, formatDescription: fmt,
                                                             sampleCount: CMSampleBufferGetNumSamples(sb),
                                                             presentationTimeStamp: CMSampleBufferGetPresentationTimeStamp(sb),
                                                             packetDescriptions: nil, sampleBufferOut: &pronto)
        return pronto
    }

    private func amostra(_ x: Float, _ c: Int, _ t: Tipo, _ kA: Float, _ kB: Float) -> Float {
        passaAlta[c] += (x - passaAlta[c]) * kA
        var y = tanh((x - passaAlta[c]) * t.forca)
        semente = semente &* 1664525 &+ 1013904223
        y += (Float(semente >> 8) / 8388608 - 1) * t.chiado
        baixa1[c] += (y - baixa1[c]) * kB
        baixa2[c] += (baixa1[c] - baixa2[c]) * kB
        return baixa2[c] * t.saida
    }
}
