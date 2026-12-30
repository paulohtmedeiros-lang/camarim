import SwiftUI

@main
struct CamarimApp: App {
    @StateObject private var app = AppModel()
    @Environment(\.scenePhase) private var scenePhase

    init() { CrashLog.install() }

    var body: some Scene {
        WindowGroup {
            RootView()
                .environmentObject(app)
                .environmentObject(app.engine)
                .environmentObject(app.recorder)
                .environmentObject(app.library)
                .environmentObject(app.audio)
                .environmentObject(app.settings)
                .preferredColorScheme(.dark)
                .statusBarHidden(true)
                .persistentSystemOverlays(.hidden)
        }
        .onChange(of: scenePhase) { _, fase in app.scenePhaseChanged(fase) }
    }
}

struct RootView: View {
    @EnvironmentObject var app: AppModel

    var body: some View {
        ZStack {
            Theme.background.ignoresSafeArea()
            if app.started {
                CameraScreen()
            } else {
                VStack(spacing: 8) {
                    Text("CAMARIM").font(.rounded(30, .bold))
                    Text("Ligando a câmera").font(.rounded(15)).foregroundStyle(Theme.secondary)
                }
                .foregroundStyle(Theme.label)
            }
        }
        .onAppear { app.start() }
    }
}
