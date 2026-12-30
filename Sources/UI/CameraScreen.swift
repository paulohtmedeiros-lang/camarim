import SwiftUI
import AVFoundation

// Tela da câmera: a imagem no meio, os visuais logo abaixo e o gravar na mão.
// Em pé ou deitado o conteúdo é o mesmo, só muda de lugar.

enum Folha: String, Identifiable {
    case clipes, ajustes
    var id: String { rawValue }
}

struct CameraScreen: View {
    @EnvironmentObject var app: AppModel
    @EnvironmentObject var settings: SettingsStore
    @State private var folha: Folha?
    @State private var manual = false
    @State private var falhaAberta = false

    var body: some View {
        GeometryReader { geo in
            let deitado = geo.size.width > geo.size.height
            ZStack {
                Theme.background.ignoresSafeArea()
                CaptureButtonListener(enabled: settings.p.volumeRecord) { app.toggleRecord() }
                    .frame(width: 1, height: 1)
                    .allowsHitTesting(false)
                if deitado {
                    HStack(spacing: 0) {
                        VStack(spacing: 0) {
                            Visor(manual: $manual)
                            FitaDeVisuais().frame(height: 48)
                        }
                        VStack(spacing: 10) {
                            Topo(folha: $folha, estreito: true)
                            Spacer(minLength: 0)
                            Efeitos(manual: $manual, vertical: true)
                            Spacer(minLength: 0)
                            Rodape(folha: $folha, vertical: true)
                        }
                        .frame(width: 164)
                        .padding(.vertical, 8)
                    }
                } else {
                    VStack(spacing: 0) {
                        Topo(folha: $folha, estreito: false).frame(height: 48)
                        Visor(manual: $manual)
                        Efeitos(manual: $manual, vertical: false).padding(.top, 10)
                        FitaDeVisuais().frame(height: 60)
                        Rodape(folha: $folha, vertical: false).frame(height: 106)
                    }
                }
                ToastStack()
            }
        }
        .onAppear { if app.lastCrash != nil { falhaAberta = true } }
        .sheet(isPresented: $falhaAberta) { CrashReportView(text: app.lastCrash ?? "").preferredColorScheme(.dark) }
        .sheet(item: $folha) { f in
            Group {
                if f == .clipes { LibraryView() } else { AjustesView() }
            }
            .environmentObject(app)
            .environmentObject(app.engine)
            .environmentObject(app.recorder)
            .environmentObject(app.library)
            .environmentObject(app.audio)
            .environmentObject(app.settings)
            .preferredColorScheme(.dark)
        }
    }
}

// MARK: em cima: formato, tempo, ajustes

struct Topo: View {
    @Binding var folha: Folha?
    let estreito: Bool
    @EnvironmentObject var app: AppModel
    @EnvironmentObject var recorder: Recorder
    @EnvironmentObject var settings: SettingsStore

    var body: some View {
        HStack {
            Menu {
                ForEach(Catalogo.unico.quadros) { q in
                    Button { app.escolher(q) } label: {
                        if q.id == settings.p.quadroID { Label(q.nome, systemImage: "checkmark") } else { Text(q.nome) }
                    }
                }
            } label: {
                Text(app.quadro.curto)
                    .font(.rounded(16, .semibold))
                    .foregroundStyle(Theme.label)
                    .frame(minWidth: 52, minHeight: 44, alignment: .leading)
                    .contentShape(Rectangle())
            }
            .accessibilityLabel("Formato do vídeo")
            .accessibilityValue(app.quadro.nome)
            Spacer(minLength: 0)
            if !estreito || recorder.state != .idle { tempo; Spacer(minLength: 0) }
            Button { folha = .ajustes } label: {
                Image(systemName: "gearshape").font(.system(size: 19, weight: .medium))
                    .frame(minWidth: 44, minHeight: 44, alignment: .trailing)
                    .contentShape(Rectangle())
            }
            .foregroundStyle(Theme.label)
            .accessibilityLabel("Ajustes")
        }
        .padding(.horizontal, estreito ? 10 : 18)
    }

    private var tempo: some View {
        let gravando = recorder.state == .recording
        return Text(recorder.state == .idle ? "\(app.minutesLeft) min livres" : durationText(recorder.elapsed))
            .font(.rounded(recorder.state == .idle ? 14 : 18, .semibold))
            .monospacedDigit()
            .foregroundStyle(gravando ? Theme.record : recorder.state == .paused ? Theme.warning : Theme.secondary)
    }
}

// MARK: imagem

struct Visor: View {
    @Binding var manual: Bool
    @EnvironmentObject var app: AppModel
    @EnvironmentObject var settings: SettingsStore
    @State private var pinca: CGFloat?

    var body: some View {
        GeometryReader { geo in
            let q = app.quadro
            let img = area(em: geo.size, razao: CGFloat(q.l) / CGFloat(q.a))
            ZStack {
                if let t = app.tela { TelaView(tela: t) }
                Color.clear
                    .contentShape(Rectangle())
                    .gesture(SpatialTapGesture().onEnded { v in
                        if manual { withAnimation(.snappy) { manual = false }; return }
                        guard img.contains(v.location) else { return }
                        app.tapFocus(at: CGPoint(x: (v.location.x - img.minX) / img.width, y: (v.location.y - img.minY) / img.height))
                    })
                    .simultaneousGesture(MagnifyGesture()
                        .onChanged { v in
                            if pinca == nil { pinca = app.engine.live.zoom }
                            app.engine.setZoom((pinca ?? 1) * v.magnification)
                        }
                        .onEnded { _ in pinca = nil })
                if let f = app.focusPoint {
                    RoundedRectangle(cornerRadius: 10, style: .continuous)
                        .stroke(Theme.warning, lineWidth: 1.5)
                        .frame(width: 66, height: 66)
                        .position(x: img.minX + f.x * img.width, y: img.minY + f.y * img.height)
                        .allowsHitTesting(false)
                        .transition(.scale(scale: 1.4).combined(with: .opacity))
                }
                if let c = app.countdown {
                    Text("\(c)").font(.rounded(110, .light)).foregroundStyle(.white).shadow(radius: 12).allowsHitTesting(false)
                }
                if manual {
                    GavetaManual(alturaMaxima: max(150, geo.size.height - 90)) { withAnimation(.snappy) { manual = false } }
                        .frame(maxWidth: 520)
                        .padding(10)
                        .frame(maxHeight: .infinity, alignment: .bottom)
                        .transition(.move(edge: .bottom).combined(with: .opacity))
                }
            }
            .animation(.snappy(duration: 0.2), value: app.focusPoint)
        }
        .clipped()
    }

    private func area(em s: CGSize, razao: CGFloat) -> CGRect {
        guard s.width > 0, s.height > 0 else { return .zero }
        let w = min(s.width, s.height * razao)
        let h = w / razao
        return CGRect(x: (s.width - w) / 2, y: (s.height - h) / 2, width: w, height: h)
    }
}

// MARK: visuais

struct FitaDeVisuais: View {
    @EnvironmentObject var app: AppModel
    @EnvironmentObject var settings: SettingsStore

    var body: some View {
        ScrollViewReader { leitor in
            ScrollView(.horizontal, showsIndicators: false) {
                HStack(spacing: 4) {
                    ForEach(Catalogo.unico.visuais) { v in
                        let ativo = v.id == settings.p.visualID
                        Button { app.escolher(v) } label: {
                            Text(v.curto)
                                .font(.rounded(17, ativo ? .bold : .medium))
                                .foregroundStyle(ativo ? Theme.label : Theme.secondary)
                                .padding(.horizontal, 12)
                                .frame(minHeight: 44)
                                .overlay(alignment: .bottom) {
                                    if ativo { Capsule().fill(Theme.record).frame(width: 18, height: 3).padding(.bottom, 4) }
                                }
                                .contentShape(Rectangle())
                        }
                        .buttonStyle(.plain)
                        .id(v.id)
                        .accessibilityLabel(v.nome)
                        .accessibilityAddTraits(ativo ? .isSelected : [])
                    }
                }
                .padding(.horizontal, 16)
            }
            .onAppear { leitor.scrollTo(settings.p.visualID, anchor: .center) }
            .onChange(of: settings.p.visualID) { _, id in withAnimation(.snappy) { leitor.scrollTo(id, anchor: .center) } }
        }
    }
}

// MARK: efeitos na hora

struct Efeitos: View {
    @Binding var manual: Bool
    let vertical: Bool
    @EnvironmentObject var app: AppModel
    @EnvironmentObject var settings: SettingsStore

    var body: some View {
        let olho = settings.p.olho > 0
        let botoes = Group {
            Icone(nome: "Flash", simbolo: app.torchOn ? "bolt.fill" : "bolt", ativo: app.torchOn) { app.toggleTorch() }
            Icone(nome: "Olho", simbolo: "circle.circle", ativo: olho) { settings.p.olho = olho ? 0 : 0.8 }
            Segurar(nome: "Zoom", simbolo: "plus.magnifyingglass") { app.zoomTranco($0) }
            Segurar(nome: "Fita", simbolo: "waveform.path") { app.filme?.fitaRuim($0) }
            Icone(nome: "Manual", simbolo: "dial.low", ativo: manual) { withAnimation(.snappy) { manual.toggle() } }
        }
        if vertical {
            LazyVGrid(columns: [GridItem(.flexible()), GridItem(.flexible())], spacing: 8) { botoes }.padding(.horizontal, 10)
        } else {
            HStack(spacing: 0) { botoes }.padding(.horizontal, 10)
        }
    }
}

private struct Desenho: View {
    let nome: String
    let simbolo: String
    let ativo: Bool
    var body: some View {
        VStack(spacing: 4) {
            Image(systemName: simbolo).font(.system(size: 20, weight: .medium)).frame(height: 24)
            Text(nome).font(.rounded(11, .medium))
        }
        .foregroundStyle(ativo ? Theme.warning : Theme.label)
        .frame(maxWidth: .infinity, minHeight: 50)
        .contentShape(Rectangle())
    }
}

private struct Icone: View {
    let nome: String
    let simbolo: String
    let ativo: Bool
    let acao: () -> Void
    var body: some View {
        Button(action: acao) { Desenho(nome: nome, simbolo: simbolo, ativo: ativo) }
            .buttonStyle(.plain)
            .accessibilityLabel(nome)
            .accessibilityValue(ativo ? "ligado" : "desligado")
    }
}

// Vale enquanto o dedo está apertado.
private struct Segurar: View {
    let nome: String
    let simbolo: String
    let acao: (Bool) -> Void
    @GestureState private var apertado = false
    var body: some View {
        Desenho(nome: nome, simbolo: simbolo, ativo: apertado)
            .gesture(DragGesture(minimumDistance: 0).updating($apertado) { _, estado, _ in estado = true })
            .onChange(of: apertado) { _, v in acao(v) }
            .sensoryFeedback(.impact(weight: .light), trigger: apertado)
            .accessibilityLabel(nome)
            .accessibilityHint("Segure para usar")
    }
}

// MARK: gravar

struct Rodape: View {
    @Binding var folha: Folha?
    let vertical: Bool
    @EnvironmentObject var app: AppModel
    @EnvironmentObject var engine: CameraEngine
    @EnvironmentObject var recorder: Recorder
    @EnvironmentObject var library: MediaLibrary
    @State private var foto: UIImage?

    var body: some View {
        HStack {
            clipes.frame(maxWidth: .infinity)
            gravar
            lado.frame(maxWidth: .infinity)
        }
        .padding(.horizontal, vertical ? 4 : 20)
        .task(id: library.clips.first?.id) {
            if let c = library.clips.first { foto = await library.thumbnail(c) } else { foto = nil }
        }
    }

    private var tamanho: CGFloat { vertical ? 62 : 78 }

    private var gravar: some View {
        let on = recorder.state == .recording || recorder.state == .paused
        return Button { app.toggleRecord() } label: {
            ZStack {
                Circle().stroke(Color.white, lineWidth: 4)
                RoundedRectangle(cornerRadius: on ? 8 : tamanho / 2, style: .continuous)
                    .fill(Theme.record)
                    .frame(width: on ? tamanho * 0.42 : tamanho - 14, height: on ? tamanho * 0.42 : tamanho - 14)
            }
            .frame(width: tamanho, height: tamanho)
            .animation(.spring(response: 0.28, dampingFraction: 0.72), value: on)
        }
        .buttonStyle(.plain)
        .accessibilityLabel(on ? "Parar" : "Gravar")
        .sensoryFeedback(.impact(weight: .medium), trigger: on)
    }

    private var clipes: some View {
        Button { folha = .clipes } label: {
            Group {
                if let foto { Image(uiImage: foto).resizable().scaledToFill() } else { Image(systemName: "film").font(.system(size: 18)) }
            }
            .frame(width: 46, height: 46)
            .background(Theme.surface)
            .clipShape(RoundedRectangle(cornerRadius: 10, style: .continuous))
        }
        .buttonStyle(.plain)
        .foregroundStyle(Theme.label)
        .accessibilityLabel("Clipes")
    }

    @ViewBuilder private var lado: some View {
        if recorder.state == .recording || recorder.state == .paused {
            Button { app.togglePause() } label: {
                Image(systemName: recorder.state == .paused ? "play.fill" : "pause.fill").font(.system(size: 20))
                    .frame(width: 46, height: 46).background(Theme.surface, in: Circle())
            }
            .buttonStyle(.plain).foregroundStyle(Theme.label)
            .accessibilityLabel(recorder.state == .paused ? "Continuar" : "Pausar")
        } else {
            let atual = engine.lenses.first { $0.id == engine.lensID }
            Button { app.trocarLente() } label: {
                Text(atual?.position == .front ? "Selfie" : (atual?.name ?? "1×")).font(.rounded(14, .bold)).minimumScaleFactor(0.7).lineLimit(1)
                    .frame(width: 46, height: 46).background(Theme.surface, in: Circle())
            }
            .buttonStyle(.plain).foregroundStyle(Theme.label)
            .accessibilityLabel("Trocar de lente")
            .accessibilityValue(atual?.detail ?? "")
        }
    }
}

// MARK: manual

struct GavetaManual: View {
    let alturaMaxima: CGFloat
    let fechar: () -> Void
    @State private var aba = 0

    var body: some View {
        VStack(alignment: .leading, spacing: 12) {
            HStack(spacing: 8) {
                Segmented(options: [(0, "Luz"), (1, "ISO"), (2, "Tempo"), (3, "Foco"), (4, "Cor")], selection: aba) { aba = $0 }
                Button(action: fechar) {
                    Image(systemName: "xmark").font(.system(size: 14, weight: .semibold)).frame(width: 40, height: 40)
                }
                .foregroundStyle(Theme.label)
                .accessibilityLabel("Fechar")
            }
            ScrollView {
                VStack(alignment: .leading, spacing: 10) {
                    switch aba {
                    case 0: EVControl()
                    case 1: ISOControl()
                    case 2: ShutterControl()
                    case 3: FocusControl()
                    default: WBControl()
                    }
                }
            }
            .scrollBounceBehavior(.basedOnSize)
            .frame(height: min(aba == 0 ? 130 : 190, alturaMaxima - 60))
        }
        .padding(14)
        .background(Theme.surface.opacity(0.96), in: RoundedRectangle(cornerRadius: 20, style: .continuous))
        .font(.rounded(15))
        .foregroundStyle(Theme.label)
    }
}

// MARK: ajustes

struct AjustesView: View {
    @EnvironmentObject var app: AppModel
    @EnvironmentObject var settings: SettingsStore
    @EnvironmentObject var engine: CameraEngine
    @EnvironmentObject var audio: AudioMonitor
    @Environment(\.dismiss) private var dismiss

    var body: some View {
        NavigationStack {
            Form {
                Section {
                    Toggle("Texto da câmera na imagem", isOn: $settings.p.texto)
                    VStack(alignment: .leading) {
                        Text("Olho de peixe")
                        Slider(value: $settings.p.olho, in: 0...1)
                    }
                } header: { Text("Imagem") } footer: { Text("O texto (data, bateria, REC) fica gravado no vídeo, como nas filmadoras.") }
                Section {
                    Toggle("Gravar som", isOn: $settings.p.recordAudio)
                    Toggle("Som de câmera velha", isOn: $settings.p.somVelho)
                    AudioMeters(big: true)
                    Picker("Microfone", selection: Binding(get: { audio.currentUID }, set: { uid in
                        if let m = audio.inputs.first(where: { $0.uid == uid }) { audio.select(m) }
                    })) {
                        ForEach(audio.inputs, id: \.uid) { Text($0.portName).tag($0.uid) }
                    }
                } header: { Text("Som") } footer: { Text("Cada visual tem o seu som: abafado no VHS, estourado no Palco, de telefone no 2007.") }
                Section {
                    Picker("Quadros por segundo", selection: Binding(get: { settings.p.fps }, set: { settings.p.fps = $0; app.reconfigurar() })) {
                        Text("24").tag(24)
                        Text("30").tag(30)
                    }
                    Toggle("Estabilizar", isOn: Binding(get: { settings.p.stabilization != .off }, set: { settings.p.stabilization = $0 ? .standard : .off; app.reconfigurar() }))
                    Picker("Contagem antes de gravar", selection: $settings.p.countdown) {
                        Text("Não").tag(0)
                        Text("3 s").tag(3)
                        Text("10 s").tag(10)
                    }
                    Toggle("Espelhar a selfie", isOn: $settings.p.mirrorFront)
                    Toggle("Gravar no botão de volume", isOn: $settings.p.volumeRecord)
                } header: { Text("Câmera") } footer: { Text("Sem estabilizar, o tremor da mão aparece e a imagem fica mais aberta.") }
                    .disabled(app.isRecording)
                Section {
                    NavigationLink("Diagnóstico da câmera") {
                        ScrollView { Text(engine.diagnostics()).font(.system(size: 12, design: .monospaced)).textSelection(.enabled).padding() }
                    }
                }
            }
            .tint(Theme.ok)
            .navigationTitle("Ajustes")
            .navigationBarTitleDisplayMode(.inline)
            .toolbar { ToolbarItem(placement: .confirmationAction) { Button("Pronto") { dismiss() } } }
        }
    }
}
