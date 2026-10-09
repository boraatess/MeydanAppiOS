import SwiftUI
import UIKit

/// A separate noninteractive window keeps the warning visible above sheets and full-screen covers.
struct ConnectivityBannerHost: UIViewRepresentable {
    let monitor: ConnectivityMonitor

    func makeCoordinator() -> Coordinator { Coordinator(monitor: monitor) }

    func makeUIView(context: Context) -> SceneAttachmentView {
        let view = SceneAttachmentView()
        view.isUserInteractionEnabled = false
        view.onSceneChanged = { [weak coordinator = context.coordinator] scene in
            coordinator?.attach(to: scene)
        }
        return view
    }

    func updateUIView(_ uiView: SceneAttachmentView, context: Context) {
        context.coordinator.attach(to: uiView.window?.windowScene)
    }

    static func dismantleUIView(_ uiView: SceneAttachmentView, coordinator: Coordinator) {
        uiView.onSceneChanged = nil
        coordinator.detach()
    }

    @MainActor
    final class Coordinator {
        private let monitor: ConnectivityMonitor
        private var bannerWindow: UIWindow?

        init(monitor: ConnectivityMonitor) { self.monitor = monitor }

        func attach(to scene: UIWindowScene?) {
            guard let scene else { return }
            guard bannerWindow?.windowScene !== scene else { return }
            detach()
            let window = ConnectivityWindow(windowScene: scene)
            let controller = UIHostingController(rootView: ConnectivityBanner(monitor: monitor))
            controller.view.backgroundColor = .clear
            window.rootViewController = controller
            window.backgroundColor = .clear
            window.windowLevel = .alert + 1
            window.isHidden = false
            bannerWindow = window
        }

        func detach() {
            bannerWindow?.isHidden = true
            bannerWindow = nil
        }
    }
}

final class SceneAttachmentView: UIView {
    var onSceneChanged: ((UIWindowScene?) -> Void)?
    override func didMoveToWindow() {
        super.didMoveToWindow()
        onSceneChanged?(window?.windowScene)
    }
}

private final class ConnectivityWindow: UIWindow {
    // The banner never intercepts scrolling, navigation or keyboard input.
    override func hitTest(_ point: CGPoint, with event: UIEvent?) -> UIView? { nil }
}

private struct ConnectivityBanner: View {
    @ObservedObject var monitor: ConnectivityMonitor

    private var message: String? {
        switch monitor.status {
        case .offline: return "İnternet bağlantınız kesildi. Bağlantınızı kontrol edin."
        case .unreachable: return "Bağlantı kurulamıyor. İnternet erişiminizi kontrol edin."
        case .checking, .connected: return nil
        }
    }

    var body: some View {
        VStack {
            if let message {
                HStack(spacing: 12) {
                    Image(systemName: "wifi.slash")
                        .font(.system(size: 20, weight: .semibold))
                    Text(message)
                        .font(.manrope(.semiBold, size: 14))
                        .fixedSize(horizontal: false, vertical: true)
                    Spacer(minLength: 0)
                }
                .foregroundColor(.white)
                .padding(14)
                .background(Color(hex: "#B73535"), in: RoundedRectangle(cornerRadius: 14))
                .shadow(color: .black.opacity(0.25), radius: 8, y: 3)
                .padding(.horizontal, 16)
                .padding(.top, 8)
                .accessibilityElement(children: .combine)
                .transition(.move(edge: .top).combined(with: .opacity))
            }
            Spacer()
        }
        .animation(.easeInOut(duration: 0.2), value: monitor.status)
        .onChange(of: monitor.status) { _ in
            if let message {
                UIAccessibility.post(notification: .announcement, argument: message)
            }
        }
    }
}
