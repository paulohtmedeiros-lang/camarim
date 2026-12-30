import Foundation
import AVFoundation

// "sensor" é o formato 4:3: usa a largura toda do sensor, inclusive com o celular em pé.
enum ResolutionChoice: String, Codable, CaseIterable, Identifiable {
    case hd1080, sensor
    var id: String { rawValue }
    var width: Int32 { 1920 }
    var height: Int32 { self == .sensor ? 1440 : 1080 }
    var label: String { self == .sensor ? "1920×1440" : "1080p" }
}

enum CodecChoice: String, Codable, CaseIterable, Identifiable {
    case hevc, h264
    var id: String { rawValue }
    var label: String { self == .hevc ? "HEVC (H.265)" : "H.264" }
}

enum StabilizationChoice: String, Codable, CaseIterable, Identifiable {
    case off, standard, cinematic, cinematicExtended
    var id: String { rawValue }
    var label: String {
        switch self {
        case .off: return "Desligada"
        case .standard: return "Padrão"
        case .cinematic: return "Cinema"
        case .cinematicExtended: return "Cinema estendida"
        }
    }
    var mode: AVCaptureVideoStabilizationMode {
        switch self {
        case .off: return .off
        case .standard: return .standard
        case .cinematic: return .cinematic
        case .cinematicExtended: return .cinematicExtended
        }
    }
}

struct Prefs: Codable, Equatable {
    var visualID = "noturna"
    var quadroID = "deitado"
    var texto = true
    var somVelho = true
    var olho: Double = 0
    var lensID = ""
    var fps = 30
    var stabilization: StabilizationChoice = .off
    var stereo = false
    var audioBitrate = 192_000
    var recordAudio = true
    var countdown = 0
    var shutterAsAngle = false
    var mirrorFront = true
    var volumeRecord = true

    var resolution: ResolutionChoice { .sensor }
    var codec: CodecChoice { .h264 }
}

// Guarda as preferências no aparelho. Se uma versão nova do app acrescentar
// campos, os valores antigos são mantidos e os novos entram com o padrão.
final class SettingsStore: ObservableObject {
    private static let key = "camarim.prefs.v1"
    @Published var p: Prefs { didSet { save() } }

    init() { p = SettingsStore.load() }

    private static func load() -> Prefs {
        guard let stored = UserDefaults.standard.data(forKey: key),
              let storedDict = try? JSONSerialization.jsonObject(with: stored) as? [String: Any],
              let defaultsData = try? JSONEncoder().encode(Prefs()),
              var merged = try? JSONSerialization.jsonObject(with: defaultsData) as? [String: Any]
        else { return Prefs() }
        for (k, v) in storedDict where merged[k] != nil { merged[k] = v }
        guard let data = try? JSONSerialization.data(withJSONObject: merged),
              let prefs = try? JSONDecoder().decode(Prefs.self, from: data)
        else { return Prefs() }
        return prefs
    }

    private func save() {
        if let d = try? JSONEncoder().encode(p) { UserDefaults.standard.set(d, forKey: SettingsStore.key) }
    }
}
