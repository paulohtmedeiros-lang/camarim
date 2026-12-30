import UIKit
import Metal

// Texto da filmadora (bateria, fita, hora, REC), com letra de pontinhos 5×7.
// Mesmo desenho de ferramentas/osd.js, usado na prévia do PC.

struct EstadoTexto: Equatable {
    var gravando = false
    var segundos = 0
    var bateria: Float = 1
    var minuto = 0 // muda a cada minuto, só para redesenhar a hora
}

enum TextoCamera {
    private static let letras: [Character: [[Bool]]] = {
        guard let u = Bundle.main.url(forResource: "letras", withExtension: "json"), let d = try? Data(contentsOf: u),
              let j = try? JSONDecoder().decode([String: [String]].self, from: d) else { return [:] }
        var out: [Character: [[Bool]]] = [:]
        for (k, linhas) in j { if let c = k.first { out[c] = linhas.map { $0.map { $0 == "#" } } } }
        return out
    }()

    static func textura(_ estilo: String, quadro q: Quadro, estado e: EstadoTexto, device: MTLDevice) -> MTLTexture? {
        guard estilo != "nada" else { return nil }
        let s = Double(q.l) / Double(q.a)
        let W = Int((Double(q.l) / max(1, s / q.conteudo)).rounded())
        let H = Int((Double(q.a) / max(1, q.conteudo / s)).rounded())
        let info = CGImageAlphaInfo.premultipliedFirst.rawValue | CGBitmapInfo.byteOrder32Little.rawValue
        guard let c = CGContext(data: nil, width: W, height: H, bitsPerComponent: 8, bytesPerRow: W * 4, space: CGColorSpaceCreateDeviceRGB(), bitmapInfo: info) else { return nil }
        c.translateBy(x: 0, y: CGFloat(H))
        c.scaleBy(x: 1, y: -1)
        c.setShouldAntialias(false)
        desenhar(c, W, H, estilo, e)
        let d = MTLTextureDescriptor.texture2DDescriptor(pixelFormat: .bgra8Unorm, width: W, height: H, mipmapped: false)
        d.usage = .shaderRead
        guard let t = device.makeTexture(descriptor: d), let dados = c.data else { return nil }
        t.replace(region: MTLRegionMake2D(0, 0, W, H), mipmapLevel: 0, withBytes: dados, bytesPerRow: c.bytesPerRow)
        return t
    }

    private static func desenhar(_ c: CGContext, _ W: Int, _ H: Int, _ estilo: String, _ e: EstadoTexto) {
        let u = max(2, Int((Double(min(W, H)) / 300).rounded()))
        let mx = Int((Double(W) * 0.055).rounded())
        let my = Int((Double(H) * 0.055).rounded())
        let branco = CGColor(red: 0.933, green: 0.941, blue: 0.918, alpha: 1)
        let vermelho = CGColor(red: 1, green: 0.231, blue: 0.188, alpha: 1)
        let sombra = CGColor(red: 0, green: 0, blue: 0, alpha: 0.65)

        func caixa(_ x: Int, _ y: Int, _ w: Int, _ h: Int) { c.fill(CGRect(x: x, y: y, width: w, height: h)) }
        func largura(_ s: String, _ k: Int) -> Int { s.count * 6 * k - k }
        func escreve(_ s: String, _ x0: Int, _ y: Int, _ cor: CGColor, _ k: Int) {
            for passo in 0..<2 {
                c.setFillColor(passo == 0 ? sombra : cor)
                let d = passo == 0 ? max(1, k / 2) : 0
                var x = x0
                for ch in s {
                    if let g = letras[ch] {
                        for (j, linha) in g.enumerated() {
                            for (i, aceso) in linha.enumerated() where aceso { caixa(x + i * k + d, y + j * k + d, k, k) }
                        }
                    }
                    x += 6 * k
                }
            }
        }
        func direita(_ s: String, _ y: Int, _ cor: CGColor, _ k: Int) { escreve(s, W - mx - largura(s, k), y, cor, k) }
        func pilha(_ x: Int, _ y: Int, _ n: Int) {
            c.setFillColor(branco)
            caixa(x, y + u, u * 11, u)
            caixa(x, y + u * 6, u * 11, u)
            caixa(x, y + u, u, u * 6)
            caixa(x + u * 10, y + u, u, u * 6)
            caixa(x + u * 11, y + u * 3, u, u * 2)
            for i in 0..<max(0, n) { caixa(x + u * (2 + i * 3), y + u * 2 + u / 2, u * 2, u * 3) }
        }

        let agora = Calendar.current.dateComponents([.day, .month, .year, .hour, .minute], from: Date())
        let dia = agora.day ?? 1, mes = agora.month ?? 1, ano = agora.year ?? 2000
        let hora = String(format: "%02d:%02d", agora.hour ?? 0, agora.minute ?? 0)
        let conta = String(format: "%d:%02d:%02d", e.segundos / 3600, (e.segundos % 3600) / 60, e.segundos % 60)
        let alto = 7 * u
        let nivel = max(0, min(1, e.bateria))
        let meses = ["JAN", "FEV", "MAR", "ABR", "MAI", "JUN", "JUL", "AGO", "SET", "OUT", "NOV", "DEZ"]

        switch estilo {
        case "hi8", "noturna":
            pilha(mx, my, Int((nivel * 3).rounded(.up)))
            escreve("\(max(1, Int(nivel * 120)))min", mx + u * 15, my, branco, u)
            direita("Hi8 SP", my, branco, u)
            direita(e.gravando ? "@REC" : "STBY", my + alto + u * 4, e.gravando ? vermelho : branco, u)
            escreve(hora, mx, H - my - alto * 2 - u * 4, branco, u)
            escreve(String(format: "%02d.%02d.%04d", dia, mes, ano), mx, H - my - alto, branco, u)
            direita(conta, H - my - alto, branco, u)
            if estilo == "noturna" { escreve("NIGHT", mx, my + alto + u * 4, branco, u) }
        case "dv":
            escreve(e.gravando ? "@REC" : "STBY", mx, my, e.gravando ? vermelho : branco, u)
            direita(conta, my, branco, u)
            direita("SP \(max(1, 60 - e.segundos / 60))min", my + alto + u * 4, branco, u)
            escreve(String(format: "%02d/%02d/%04d ", dia, mes, ano) + hora, mx, H - my - alto, branco, u)
            direita("DV", H - my - alto, branco, u)
        case "vhs":
            let k = Int((Double(u) * 1.6).rounded())
            escreve(e.gravando ? "REC>" : "STBY", mx, my, branco, k)
            direita("SP", my, branco, k)
            escreve(hora, mx, H - my - 14 * k - k * 3, branco, k)
            escreve("\(meses[min(max(mes, 1), 12) - 1]) \(dia) \(ano)", mx, H - my - 7 * k, branco, k)
        default: break
        }
    }
}
