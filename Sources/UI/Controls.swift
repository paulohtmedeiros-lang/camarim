import SwiftUI
import AVFoundation

// Controles manuais: ISO, obturador, compensação, balanço, foco e som.

struct Segmented<T: Hashable>: View {
    let options: [(T, String)]
    let selection: T
    var disabled: Set<T> = []
    let onSelect: (T) -> Void

    var body: some View {
        HStack(spacing: 4) {
            ForEach(Array(options.enumerated()), id: \.offset) { _, opt in
                Button {
                    onSelect(opt.0)
                } label: {
                    Text(opt.1)
                        .font(.rounded(14, .medium))
                        .lineLimit(1)
                        .minimumScaleFactor(0.7)
                        .frame(maxWidth: .infinity, minHeight: 34)
                        .foregroundStyle(opt.0 == selection ? Color.black : (disabled.contains(opt.0) ? Theme.tertiary : Theme.label))
                        .background(opt.0 == selection ? Theme.label : Color.clear, in: RoundedRectangle(cornerRadius: 8, style: .continuous))
                }
                .disabled(disabled.contains(opt.0))
                .buttonStyle(.plain)
            }
        }
        .padding(3)
        .background(Theme.surface2, in: RoundedRectangle(cornerRadius: 11, style: .continuous))
    }
}

struct Caption: View {
    let text: String
    init(_ text: String) { self.text = text }
    var body: some View { Text(text).font(.rounded(13)).foregroundStyle(Theme.secondary) }
}

struct InfoRow: View {
    let label: String
    let value: String
    var body: some View {
        HStack {
            Text(label).foregroundStyle(Theme.secondary)
            Spacer()
            Text(value).monospacedDigit().multilineTextAlignment(.trailing)
        }
        .font(.rounded(14))
    }
}

private struct Unavailable: View {
    let what: String
    var body: some View {
        Hint(text: "\(what) não está disponível nesta lente. A câmera continua no automático.", warning: true)
    }
}

private let isoStops: [Double] = [25, 32, 40, 50, 64, 80, 100, 125, 160, 200, 250, 320, 400, 500, 640, 800, 1000, 1250, 1600, 2000, 2500, 3200, 4000, 5000, 6400, 8000, 10000, 12800]
private let shutterDenoms: [Double] = [24, 25, 30, 40, 48, 50, 60, 80, 96, 100, 120, 125, 160, 192, 200, 240, 250, 320, 400, 480, 500, 640, 800, 1000, 1250, 1600, 2000, 3200, 4000, 6400, 8000]

private func isoValues(_ f: FormatInfo) -> [Double] {
    var v = isoStops.filter { $0 >= Double(f.minISO) && $0 <= Double(f.maxISO) }
    if v.first != Double(f.minISO) { v.insert(Double(f.minISO), at: 0) }
    if v.last != Double(f.maxISO) { v.append(Double(f.maxISO)) }
    return v
}

private func shutterValues(_ f: FormatInfo) -> [Double] {
    // em segundos, do mais lento para o mais rápido
    shutterDenoms.map { 1 / $0 }.filter { $0 <= f.maxShutter + 1e-6 && $0 >= f.minShutter - 1e-9 }
}

// Lista de valores de uma régua (de "from" a "to", passo "by", arredondada).
func steps(from: Double, to: Double, by step: Double, decimals: Int) -> [Double] {
    var out: [Double] = []
    let scale: Double = pow(10, Double(decimals))
    var v: Double = from
    while v <= to + step * 0.01 {
        out.append((v * scale).rounded() / scale)
        v += step
    }
    return out
}

private func modeIndex(_ m: AVCaptureDevice.ExposureMode) -> Int {
    m == .custom ? 1 : m == .locked ? 2 : 0
}

struct ISOControl: View {
    @EnvironmentObject var engine: CameraEngine
    var body: some View {
        let l = engine.live
        if !l.canCustomExposure {
            Unavailable(what: "ISO manual")
        } else {
            Segmented(options: [(0, "Auto"), (1, "Manual"), (2, "Travar")], selection: modeIndex(l.exposureMode)) { m in
                switch m {
                case 0: engine.exposureAuto()
                case 1: engine.setISO(l.iso)
                default: engine.lockExposure()
                }
            }
            Dial(values: isoValues(engine.format), current: Double(l.iso), labelEvery: 3, format: { "\(Int($0))" }) { engine.setISO(Float($0)) }
            Hint(text: "Mexer na régua coloca ISO e obturador em manual. \"Travar\" congela os valores que a câmera está usando agora.")
        }
    }
}

struct ShutterControl: View {
    @EnvironmentObject var engine: CameraEngine
    @EnvironmentObject var settings: SettingsStore
    var body: some View {
        let l = engine.live
        let fps = engine.format.fps
        if !l.canCustomExposure {
            Unavailable(what: "Obturador manual")
        } else {
            HStack(spacing: 8) {
                Segmented(options: [(false, "1/x"), (true, "Graus")], selection: settings.p.shutterAsAngle) { settings.p.shutterAsAngle = $0 }
                Button("180°") { engine.setShutter(1 / Double(max(fps, 1) * 2)) }.buttonStyle(PlainButtonStyleCC(compact: true))
                Button("Auto") { engine.exposureAuto() }.buttonStyle(PlainButtonStyleCC(compact: true))
            }
            Dial(values: shutterValues(engine.format), current: l.shutter, labelEvery: 4,
                 format: { shutterText($0, fps: fps, angle: settings.p.shutterAsAngle) }) { engine.setShutter($0) }
            Hint(text: "O obturador não pode ser mais lento que um quadro (1/\(fps) a \(fps) qps).")
        }
    }
}

struct EVControl: View {
    @EnvironmentObject var engine: CameraEngine
    var body: some View {
        let l = engine.live
        let values: [Double] = steps(from: Double(l.minBias), to: Double(l.maxBias), by: 1.0 / 3.0, decimals: 2)
        Dial(values: values, current: Double(l.bias), labelEvery: 3, disabled: l.exposureMode == .custom, format: { evText(Float($0)) }) { engine.setBias(Float($0)) }
        HStack {
            Button("Zerar") { engine.setBias(0) }.buttonStyle(PlainButtonStyleCC(compact: true))
            if l.canLockExposure { Button("Travar exposição") { engine.lockExposure() }.buttonStyle(PlainButtonStyleCC(compact: true)) }
        }
        if l.exposureMode == .custom { Hint(text: "Com ISO e obturador em manual a compensação não age. Volte a exposição para Auto.", warning: true) }
    }
}

// MARK: balanço de branco

private let wbPresets: [(String, Float)] = [("Tungstênio", 3200), ("Fluorescente", 4000), ("Luz do dia", 5600), ("Nublado", 6500), ("Sombra", 7500)]

struct WBControl: View {
    @EnvironmentObject var engine: CameraEngine
    var body: some View {
        let l = engine.live
        if !l.canManualWB {
            Unavailable(what: "Balanço manual")
        } else {
            ScrollView(.horizontal, showsIndicators: false) {
                HStack(spacing: 6) {
                    Button("Auto") { engine.wbAuto() }.buttonStyle(PlainButtonStyleCC(selected: l.wbMode == .continuousAutoWhiteBalance, compact: true))
                    Button("Travar") { engine.lockWB() }.buttonStyle(PlainButtonStyleCC(compact: true))
                    ForEach(0..<wbPresets.count, id: \.self) { i in
                        Button("\(wbPresets[i].0) \(Int(wbPresets[i].1))K") { engine.setWB(temperature: wbPresets[i].1, tint: 0) }.buttonStyle(PlainButtonStyleCC(compact: true))
                    }
                }
            }
            Caption("Temperatura")
            Dial(values: steps(from: 2000, to: 10000, by: 100, decimals: 0), current: Double(l.temperature), labelEvery: 10,
                 format: { "\(Int($0))K" }) { engine.setWB(temperature: Float($0), tint: l.tint) }
            Caption("Tint (verde − / magenta +)")
            Dial(values: steps(from: -100, to: 100, by: 5, decimals: 0), current: Double(l.tint), labelEvery: 4,
                 format: { $0 > 0 ? "+\(Int($0))" : "\(Int($0))" }) { engine.setWB(temperature: l.temperature, tint: Float($0)) }
        }
    }
}

// MARK: foco e zoom

struct FocusControl: View {
    @EnvironmentObject var engine: CameraEngine
    @EnvironmentObject var settings: SettingsStore
    var body: some View {
        let l = engine.live
        let sel = l.focusMode == .continuousAutoFocus ? 0 : (l.focusMode == .locked ? 2 : 1)
        Segmented(options: [(0, "AF-C"), (1, "AF-S"), (2, "Manual")], selection: sel, disabled: l.canManualFocus ? [] : [2]) { m in
            switch m {
            case 0: engine.focusAuto()
            case 1: engine.focusLock()
            default: engine.setLensPosition(l.lensPosition)
            }
        }
        if l.canManualFocus {
            Dial(values: steps(from: 0, to: 1, by: 0.01, decimals: 2), current: Double(l.lensPosition), labelEvery: 10,
                 format: { String(format: "%.2f", $0).replacingOccurrences(of: ".", with: ",") }) { engine.setLensPosition(Float($0)) }
            Hint(text: "0 é o mais perto, 1 é o infinito. A escala é da lente, não está em metros.")
        } else {
            Unavailable(what: "Foco manual")
        }
        Hint(text: "Toque na imagem para focar e expor naquele ponto.")
    }
}

struct ZoomControl: View {
    @EnvironmentObject var engine: CameraEngine
    var body: some View {
        let l = engine.live
        if l.maxZoom <= l.minZoom + 0.01 {
            Unavailable(what: "Zoom")
        } else {
            Dial(values: steps(from: Double(l.minZoom), to: Double(l.maxZoom), by: 0.1, decimals: 1), current: Double(l.zoom), labelEvery: 10,
                 format: { String(format: "%.1f×", $0).replacingOccurrences(of: ".", with: ",") }) { engine.setZoom(CGFloat($0)) }
            Hint(text: "Também dá para usar dois dedos sobre a imagem. Zoom acima de 2× nesta lente é ampliação digital.")
        }
    }
}

struct AudioMeters: View {
    @EnvironmentObject var audio: AudioMonitor
    var big = false
    var body: some View {
        VStack(alignment: .leading, spacing: big ? 5 : 3) {
            ForEach(0..<2, id: \.self) { ch in
                GeometryReader { g in
                    let w = g.size.width
                    let level = meterFraction(audio.levels[ch])
                    ZStack(alignment: .leading) {
                        RoundedRectangle(cornerRadius: 1.5).fill(Color.white.opacity(0.12))
                        RoundedRectangle(cornerRadius: 1.5)
                            .fill(audio.levels[ch] > -6 ? Theme.record : audio.levels[ch] > -12 ? Theme.warning : Theme.ok)
                            .frame(width: w * level)
                        Rectangle().fill(Color.white).frame(width: 2).offset(x: max(0, w * meterFraction(audio.holds[ch]) - 2))
                        // marcas de −12 e −6 dB
                        Rectangle().fill(Color.black.opacity(0.6)).frame(width: 1).offset(x: w * 0.8)
                        Rectangle().fill(Color.black.opacity(0.6)).frame(width: 1).offset(x: w * 0.9)
                    }
                }
                .frame(height: big ? 6 : 3.5)
            }
            if big {
                HStack {
                    Text("−60").font(.rounded(10)).foregroundStyle(Theme.tertiary)
                    Spacer()
                    Text("−12").font(.rounded(10)).foregroundStyle(Theme.tertiary)
                    Text("−6").font(.rounded(10)).foregroundStyle(Theme.tertiary).padding(.leading, 18)
                    Text("0").font(.rounded(10)).foregroundStyle(Theme.tertiary).padding(.leading, 14)
                }
            }
        }
    }
}

