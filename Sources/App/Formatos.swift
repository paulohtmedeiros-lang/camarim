import Foundation

func shutterText(_ seconds: Double, fps: Int, angle: Bool) -> String {
    guard seconds > 0 else { return "—" }
    if angle && fps > 0 {
        let a = 360 * Double(fps) * seconds
        return a >= 99.5 ? "\(Int(a.rounded()))°" : String(format: "%.1f°", a).replacingOccurrences(of: ".", with: ",")
    }
    if seconds >= 0.5 { return String(format: "%.1f s", seconds).replacingOccurrences(of: ".", with: ",") }
    return "1/\(Int((1 / seconds).rounded()))"
}

func evText(_ v: Float) -> String {
    let r = (v * 10).rounded() / 10
    let s = String(format: "%.1f", abs(r)).replacingOccurrences(of: ".", with: ",")
    return r > 0 ? "+\(s)" : r < 0 ? "−\(s)" : "0"
}

func bytesText(_ b: Int64) -> String {
    if b >= 1_000_000_000 { return String(format: "%.1f GB", Double(b) / 1e9).replacingOccurrences(of: ".", with: ",") }
    return String(format: "%.0f MB", Double(b) / 1e6)
}

func durationText(_ s: Double) -> String {
    let t = Int(s.rounded())
    let h = t / 3600, m = (t % 3600) / 60, sec = t % 60
    return h > 0 ? String(format: "%d:%02d:%02d", h, m, sec) : String(format: "%d:%02d", m, sec)
}
