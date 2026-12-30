import SwiftUI
import AVFoundation
import Combine

// Liga câmera, visuais, som, gravação e biblioteca.

struct Toast: Identifiable, Equatable {
    enum Kind { case info, ok, warn, error }
    let id = UUID()
    let text: String
    let kind: Kind
}

final class AppModel: ObservableObject {
    let settings = SettingsStore()
    let engine = CameraEngine()
    let audio = AudioMonitor()
    let library = MediaLibrary()
    let recorder: Recorder
    let filme = Filme.criar()
    let tela: Tela?
    private let som = SomVelho()

    @Published var started = false
    @Published var toasts: [Toast] = []
    @Published var countdown: Int?
    @Published var battery: Float = 1
    @Published var freeBytes: Int64 = 0
    @Published var torchOn = false
    @Published var focusPoint: CGPoint?
    @Published var lastCrash: String? = CrashLog.lastCrash()

    private var bag = Set<AnyCancellable>()
    private var countdownTimer: Timer?
    private var statusTimer: Timer?
    private var nextName = "CAMARIM_C001"
    private var pendingReason: String?
    private var tamanhoCamera = CGSize(width: 1440, height: 1920)
    private var visualAplicado = ""
    private var textoFeito: (EstadoTexto, String, String)?

    var visual: Visual { Catalogo.unico.visual(settings.p.visualID) }
    var quadro: Quadro { Catalogo.unico.quadro(settings.p.quadroID) }

    init() {
        recorder = Recorder(queue: engine.captureQueue)
        tela = filme.flatMap { Tela($0.device) }
        engine.sink = recorder
        engine.processa = { [weak self] pb in
            guard let self, let pronto = self.filme?.processar(pb) else { return nil }
            self.tela?.mostrar(pronto)
            let s = CGSize(width: CVPixelBufferGetWidth(pb), height: CVPixelBufferGetHeight(pb))
            DispatchQueue.main.async { if self.tamanhoCamera != s { self.tamanhoCamera = s } }
            return pronto
        }
        engine.onAudioFrame = { [weak self] sb in
            guard let self else { return nil }
            let novo = self.som.processar(sb) ?? sb
            self.audio.process(novo)
            return novo
        }
        engine.onInterruption = { [weak self] motivo in
            guard let self else { return }
            if self.isRecording { self.stopRecording(reason: "\(motivo) A gravação foi encerrada e salva.") }
            self.show(motivo, .warn)
        }
        settings.$p.sink { [weak self] p in self?.aplicar(p) }.store(in: &bag)
        engine.$notice.compactMap { $0 }.sink { [weak self] m in
            DispatchQueue.main.async {
                self?.show(m, .warn)
                self?.engine.notice = nil
            }
        }.store(in: &bag)
        engine.$isFront.removeDuplicates().sink { [weak self] _ in
            DispatchQueue.main.async { if let self { self.aplicar(self.settings.p) } }
        }.store(in: &bag)
        engine.$rotationAngle.removeDuplicates().debounce(for: .milliseconds(400), scheduler: RunLoop.main).sink { [weak self] a in
            guard let self else { return }
            self.audio.configureStereo(self.settings.p.stereo, rotationAngle: a)
        }.store(in: &bag)
        recorder.$elapsed.sink { [weak self] s in self?.atualizarTexto(segundos: Int(s)) }.store(in: &bag)
        recorder.$state.removeDuplicates().sink { [weak self] _ in
            DispatchQueue.main.async { if let self { self.atualizarTexto(segundos: Int(self.recorder.elapsed)) } }
        }.store(in: &bag)
        library.$lastRecovered.filter { $0 > 0 }.sink { [weak self] _ in
            self?.show("Uma gravação interrompida foi recuperada. Está nos clipes.", .ok)
        }.store(in: &bag)
        UIDevice.current.isBatteryMonitoringEnabled = true
    }

    func start() {
        guard !started else { return }
        guard filme != nil, tela != nil else { show("Este aparelho não conseguiu ligar os visuais.", .error); started = true; return }
        library.load()
        engine.start(prefs: settings.p) { [weak self] msg in
            guard let self else { return }
            self.started = true
            if let msg { self.show(msg, .warn) }
            self.audio.refresh()
            self.refreshNextName()
            self.visualAplicado = ""
            self.aplicar(self.settings.p)
            self.updateStatus()
            self.statusTimer = Timer.scheduledTimer(withTimeInterval: 2, repeats: true) { [weak self] _ in self?.updateStatus() }
        }
    }

    func scenePhaseChanged(_ phase: ScenePhase) {
        switch phase {
        case .background:
            if isRecording { stopRecording(reason: "A gravação parou porque o app saiu da tela. O vídeo foi salvo.") }
            torchOn = false
        case .active:
            if started { engine.resumeIfNeeded(); audio.refresh() }
        default: break
        }
    }

    // MARK: visual

    private func aplicar(_ p: Prefs) {
        let v = Catalogo.unico.visual(p.visualID), q = Catalogo.unico.quadro(p.quadroID)
        filme?.usar(AjusteFilme(visual: v, quadro: q, espelhar: engine.isFront && p.mirrorFront, olho: Float(p.olho)))
        som.usar(p.somVelho ? v.som : "limpo")
        textoFeito = nil
        atualizarTexto(segundos: Int(recorder.elapsed), p)
        if started && visualAplicado != v.id {
            visualAplicado = v.id
            ajustarCamera(v)
        }
    }

    // luz e tempo de quadro que combinam com o visual
    private func ajustarCamera(_ v: Visual) {
        engine.setNoite(v.noite)
        if engine.live.exposureMode != .custom { engine.setBias(Float(v.ev)) }
    }

    func escolher(_ v: Visual) {
        guard settings.p.visualID != v.id else { return }
        settings.p.visualID = v.id
        UISelectionFeedbackGenerator().selectionChanged()
    }

    func escolher(_ q: Quadro) {
        guard !isRecording else { show("Pare a gravação para trocar o formato.", .info); return }
        settings.p.quadroID = q.id
    }

    private func atualizarTexto(segundos: Int, _ prefs: Prefs? = nil) {
        guard let filme else { return }
        let p = prefs ?? settings.p
        let v = Catalogo.unico.visual(p.visualID), q = Catalogo.unico.quadro(p.quadroID)
        let estilo = p.texto ? v.texto : "nada"
        let gravando = recorder.state == .recording
        let e = EstadoTexto(gravando: gravando, segundos: gravando || recorder.state == .paused ? segundos : 0, bateria: battery, minuto: Int(Date().timeIntervalSince1970 / 60))
        if let f = textoFeito, f.0 == e, f.1 == estilo, f.2 == q.id { return }
        textoFeito = (e, estilo, q.id)
        filme.usarTexto(TextoCamera.textura(estilo, quadro: q, estado: e, device: filme.device))
    }

    // MARK: câmera

    func trocarLente() {
        guard !isRecording, !engine.lenses.isEmpty else { show("Pare a gravação para trocar de lente.", .info); return }
        let i = engine.lenses.firstIndex { $0.id == engine.lensID } ?? 0
        usarLente(engine.lenses[(i + 1) % engine.lenses.count])
    }

    func usarLente(_ l: Lens) {
        guard !isRecording else { show("Pare a gravação para trocar de lente.", .info); return }
        settings.p.lensID = l.id
        reconfigurar()
    }

    func reconfigurar() {
        torchOn = false
        engine.reconfigure(prefs: settings.p) { [weak self] nota in
            guard let self else { return }
            if let nota { self.show(nota, .warn) }
            self.ajustarCamera(self.visual)
        }
    }

    func toggleTorch() {
        guard engine.hasTorch else { show("Esta câmera não tem lanterna. Use a lente de trás.", .info); return }
        torchOn.toggle()
        engine.setTorch(torchOn)
    }

    private var zoomAntes: CGFloat?
    func zoomTranco(_ on: Bool) {
        if on {
            guard zoomAntes == nil else { return }
            let z = engine.live.zoom
            zoomAntes = z
            engine.setZoom(z * 2.4, smooth: true, ritmo: 9)
        } else if let z = zoomAntes {
            zoomAntes = nil
            engine.setZoom(z, smooth: true, ritmo: 9)
        }
    }

    // ponto (0 a 1) sobre o vídeo mostrado -> ponto do sensor
    func tapFocus(at p: CGPoint) {
        let c = Filme.pontoNaCamera(p, quadro: quadro, camera: tamanhoCamera, espelhar: engine.isFront && settings.p.mirrorFront)
        let u = c.x, v = c.y
        let sensor: CGPoint
        switch Int(engine.rotationAngle) {
        case 0: sensor = CGPoint(x: u, y: v)
        case 180: sensor = CGPoint(x: 1 - u, y: 1 - v)
        case 270: sensor = CGPoint(x: 1 - v, y: u)
        default: sensor = CGPoint(x: v, y: 1 - u)
        }
        engine.focusAndExpose(at: sensor)
        focusPoint = p
        DispatchQueue.main.asyncAfter(deadline: .now() + 1.2) { [weak self] in
            if self?.focusPoint == p { self?.focusPoint = nil }
        }
    }

    // MARK: gravação

    var isRecording: Bool { recorder.state == .recording || recorder.state == .paused || recorder.state == .starting }

    // grão e chuvisco pedem bastante taxa: com pouca, o próprio H.264 borra o efeito
    private let bitrate = 28_000_000

    func toggleRecord() {
        if countdown != nil { countdownTimer?.invalidate(); countdown = nil; return }
        switch recorder.state {
        case .recording, .paused: stopRecording(reason: nil)
        case .idle: settings.p.countdown > 0 ? startCountdown(settings.p.countdown) : startRecording()
        default: break
        }
    }

    func togglePause() {
        if recorder.state == .recording { recorder.pause() } else if recorder.state == .paused { recorder.resume() }
    }

    func startRecording() {
        guard recorder.state == .idle else { return }
        guard engine.running else { show("A câmera não está ligada.", .error); return }
        updateStatus()
        if freeBytes > 0 && freeBytes < Int64(bitrate / 8 * 60) {
            show("Espaço livre para menos de 1 minuto. Libere espaço no iPhone antes de gravar.", .error)
            return
        }
        let p = settings.p
        let comSom = p.recordAudio && engine.hasAudio
        let lente = engine.lenses.first { $0.id == engine.lensID }?.detail ?? ""
        let l = engine.live
        let ficha = l.exposureMode == .custom ? "ISO \(Int(l.iso)) · \(shutterText(l.shutter, fps: engine.format.fps, angle: false))" : "exposição automática"
        let clip = library.begin(name: nextName, fps: engine.format.fps, codec: p.codec.label, bitrate: bitrate,
                                 audio: comSom ? audio.currentInput : "sem áudio", lens: lente, settings: ficha, look: visual.nome)
        engine.setRotationLocked(true)
        UIApplication.shared.isIdleTimerDisabled = true
        recorder.start(RecordConfig(url: library.url(for: clip), codec: p.codec, bitrate: bitrate, fps: engine.format.fps,
                                    audioSettings: comSom ? engine.recommendedAudioSettings() : nil, audioBitrate: p.audioBitrate)) { [weak self] r in
            self?.recordingFinished(clip, r)
        }
    }

    func stopRecording(reason: String?) {
        guard isRecording else { return }
        pendingReason = reason
        recorder.stop()
    }

    private func recordingFinished(_ clip: ClipMeta, _ r: RecordResult) {
        engine.setRotationLocked(false)
        UIApplication.shared.isIdleTimerDisabled = false
        let saved = library.finish(clip, result: r)
        if saved.bytes == 0 {
            show(r.error ?? "A gravação não gerou dados.", .error)
        } else if let e = r.error {
            show("\(saved.name) foi salvo, mas houve um problema: \(e)", .warn)
        } else {
            show(pendingReason ?? "Salvo em Clipes: \(saved.name)", pendingReason == nil ? .ok : .warn)
        }
        pendingReason = nil
        refreshNextName()
        updateStatus()
    }

    func refreshNextName() { nextName = library.nextName(reel: "CAMARIM") }

    private func startCountdown(_ n: Int) {
        countdown = n
        countdownTimer = Timer.scheduledTimer(withTimeInterval: 1, repeats: true) { [weak self] t in
            guard let self, let c = self.countdown else { t.invalidate(); return }
            if c <= 1 {
                t.invalidate()
                self.countdown = nil
                self.startRecording()
            } else { self.countdown = c - 1 }
        }
    }

    func updateStatus() {
        let b = UIDevice.current.batteryLevel
        battery = b >= 0 ? b : 1
        let home = URL(fileURLWithPath: NSHomeDirectory())
        if let v = try? home.resourceValues(forKeys: [.volumeAvailableCapacityForImportantUsageKey]), let livre = v.volumeAvailableCapacityForImportantUsage { freeBytes = livre }
        if isRecording && freeBytes > 0 && freeBytes < 400_000_000 { stopRecording(reason: "O espaço do iPhone acabou. A gravação foi encerrada e salva.") }
        if isRecording && ProcessInfo.processInfo.thermalState == .critical { stopRecording(reason: "A gravação parou porque o iPhone esquentou demais. O vídeo foi salvo.") }
        atualizarTexto(segundos: Int(recorder.elapsed))
    }

    var minutesLeft: Int { freeBytes > 0 ? Int(Double(freeBytes) * 8 / Double(bitrate + settings.p.audioBitrate) / 60) : 0 }

    func show(_ text: String, _ kind: Toast.Kind = .info) {
        let t = Toast(text: text, kind: kind)
        toasts.append(t)
        if toasts.count > 2 { toasts.removeFirst() }
        DispatchQueue.main.asyncAfter(deadline: .now() + (kind == .error ? 7 : kind == .warn ? 5 : 2.6)) { [weak self] in
            self?.toasts.removeAll { $0.id == t.id }
        }
    }
}
