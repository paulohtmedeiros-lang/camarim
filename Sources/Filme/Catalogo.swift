import Foundation

// Visuais e formatos de quadro, lidos de Resources/visuais.json
// (o mesmo arquivo que a prévia do PC usa).

struct Visual: Codable, Identifiable, Equatable {
    let id: String
    let nome: String
    let curto: String
    let linhas: Int      // resolução da câmera antiga (lado menor)
    let ev: Double       // compensação de luz que combina com o visual
    let noite: Bool      // deixa o quadro demorar mais no escuro
    let texto: String    // desenho do texto da câmera
    let som: String
    let p: [String: Float]
}

struct Quadro: Codable, Identifiable, Equatable {
    let id: String
    let nome: String
    let curto: String
    let l: Int
    let a: Int
    let conteudo: Double // proporção da imagem dentro do quadro
}

struct Catalogo: Codable {
    let ordem: [String]
    let padrao: [String: Float]
    let quadros: [Quadro]
    let visuais: [Visual]

    static let unico: Catalogo = {
        guard let u = Bundle.main.url(forResource: "visuais", withExtension: "json"),
              let d = try? Data(contentsOf: u),
              let c = try? JSONDecoder().decode(Catalogo.self, from: d) else {
            fatalError("visuais.json não abriu")
        }
        return c
    }()

    func visual(_ id: String) -> Visual { visuais.first { $0.id == id } ?? visuais[0] }
    func quadro(_ id: String) -> Quadro { quadros.first { $0.id == id } ?? quadros[0] }

    func valores(_ v: Visual) -> [Float] { ordem.map { v.p[$0] ?? padrao[$0] ?? 0 } }
}
