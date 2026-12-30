import SwiftUI
import AVKit


// Botões de volume como disparador (gravar e parar), como na câmera do iPhone.
struct CaptureButtonListener: UIViewRepresentable {
    let enabled: Bool
    let action: () -> Void

    final class Coordinator {
        var action: () -> Void
        var interaction: UIInteraction?
        init(action: @escaping () -> Void) { self.action = action }
    }

    func makeCoordinator() -> Coordinator { Coordinator(action: action) }

    func makeUIView(context: Context) -> UIView {
        let v = UIView(frame: CGRect(x: 0, y: 0, width: 1, height: 1))
        v.backgroundColor = .clear
        if #available(iOS 17.2, *) {
            let coord = context.coordinator
            let i = AVCaptureEventInteraction { event in
                if event.phase == .ended { coord.action() }
            }
            i.isEnabled = enabled
            v.addInteraction(i)
            coord.interaction = i
        }
        return v
    }

    func updateUIView(_ uiView: UIView, context: Context) {
        context.coordinator.action = action
        if #available(iOS 17.2, *), let i = context.coordinator.interaction as? AVCaptureEventInteraction {
            i.isEnabled = enabled
        }
    }
}
