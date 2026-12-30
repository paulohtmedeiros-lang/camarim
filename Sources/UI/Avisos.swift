import SwiftUI

struct ToastStack: View {
    @EnvironmentObject var app: AppModel
    var body: some View {
        VStack(spacing: 6) {
            ForEach(app.toasts) { t in
                HStack(alignment: .top, spacing: 10) {
                    RoundedRectangle(cornerRadius: 2).fill(color(t.kind)).frame(width: 3)
                    Text(t.text).font(.rounded(14)).foregroundStyle(Theme.label).fixedSize(horizontal: false, vertical: true)
                    Spacer(minLength: 0)
                }
                .padding(12)
                .background(Theme.surface.opacity(0.97), in: RoundedRectangle(cornerRadius: 14, style: .continuous))
                .shadow(color: .black.opacity(0.35), radius: 14, y: 6)
                .transition(.move(edge: .top).combined(with: .opacity))
                .onTapGesture { app.toasts.removeAll { $0.id == t.id } }
            }
        }
        .frame(maxWidth: 520)
        .padding(.top, 60)
        .padding(.horizontal, 16)
        .frame(maxWidth: .infinity, maxHeight: .infinity, alignment: .top)
        .allowsHitTesting(!app.toasts.isEmpty)
        .animation(.spring(response: 0.35, dampingFraction: 0.85), value: app.toasts)
    }

    private func color(_ k: Toast.Kind) -> Color {
        switch k {
        case .info: return Theme.secondary
        case .ok: return Theme.ok
        case .warn: return Theme.warning
        case .error: return Theme.record
        }
    }
}

// Aparece sozinho depois de o app fechar: mostra o motivo para tirar print e mandar.
struct CrashReportView: View {
    let text: String
    @Environment(\.dismiss) private var dismiss
    var body: some View {
        NavigationStack {
            ScrollView {
                VStack(alignment: .leading, spacing: 14) {
                    Text("O app fechou sozinho da última vez").font(.rounded(22, .bold))
                    Text("Tire um print desta tela (e role para tirar mais, se tiver) e avise. Com isso dá para corrigir a causa exata.")
                        .font(.rounded(15)).foregroundStyle(Theme.secondary)
                    Text(text)
                        .font(.system(size: 13, design: .monospaced))
                        .textSelection(.enabled)
                        .padding(12)
                        .frame(maxWidth: .infinity, alignment: .leading)
                        .background(Theme.surface, in: RoundedRectangle(cornerRadius: 12, style: .continuous))
                }
                .padding(16)
            }
            .background(Theme.background)
            .toolbar {
                ToolbarItem(placement: .confirmationAction) { Button("Fechar") { dismiss() } }
                ToolbarItem(placement: .cancellationAction) { Button("Copiar") { UIPasteboard.general.string = text } }
            }
        }
    }
}
