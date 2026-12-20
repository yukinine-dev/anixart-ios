import SwiftUI
import UIKit
import AnixartKit

/// The floating button's own window. It lies above the app, so it stays reachable when
/// the page under it is blank, and lets every other touch through.
final class DiagnosticsWindow: UIWindow {
    override func hitTest(_ point: CGPoint, with event: UIEvent?) -> UIView? {
        guard let controller = rootViewController as? DiagnosticsButtonController else { return nil }
        // With the panel open the whole window takes touches.
        if controller.presentedViewController != nil { return super.hitTest(point, with: event) }
        let button = controller.button
        return button.frame.contains(controller.view.convert(point, from: self)) ? button : nil
    }
}

@MainActor
final class DiagnosticsOverlay {
    static let shared = DiagnosticsOverlay()
    nonisolated static let enabledKey = "diagnostics.floatingButton"

    /// Set by the app: the report says whether someone is signed in, never who.
    var isSignedIn: () -> Bool = { false }
    private var window: DiagnosticsWindow?

    /// On unless switched off: the test builds are where the bugs are reported from.
    var isEnabled: Bool { UserDefaults.standard.object(forKey: Self.enabledKey) as? Bool ?? true }

    /// CI photographs screens by launch routes, and tests count windows.
    private var isAutomatedRun: Bool {
        ProcessInfo.processInfo.arguments.contains("-anixart-screen")
            || ProcessInfo.processInfo.environment["XCTestConfigurationFilePath"] != nil
    }

    func refresh() {
        guard isEnabled, !isAutomatedRun else {
            window?.isHidden = true
            window = nil
            return
        }
        let scenes = UIApplication.shared.connectedScenes.compactMap { $0 as? UIWindowScene }
        guard window == nil || !scenes.contains(where: { $0 === window?.windowScene }),
              let scene = scenes.first(where: { $0.activationState == .foregroundActive }) ?? scenes.first
        else { return }
        let fresh = DiagnosticsWindow(windowScene: scene)
        fresh.windowLevel = .alert + 1
        fresh.backgroundColor = .clear
        fresh.rootViewController = DiagnosticsButtonController()
        // Shown without becoming key: the app's window keeps the keyboard.
        fresh.isHidden = false
        window = fresh
    }

    fileprivate func openPanel() {
        guard let root = window?.rootViewController, root.presentedViewController == nil else { return }
        let capture = DiagnosticsCapture.now()
        DiagnosticLog.shared.add(.app, "diagnostics panel opened", at: capture.date.addingTimeInterval(0.001))
        let page = NavigationStack {
            DiagnosticsPanel(capture: capture, signedIn: isSignedIn())
                .navigationTitle("Диагностика").navigationBarTitleDisplayMode(.inline)
                .toolbar {
                    ToolbarItem(placement: .cancellationAction) {
                        Button("Закрыть") { [weak root] in root?.dismiss(animated: true) }
                    }
                    ToolbarItem(placement: .confirmationAction) {
                        Button("Скрыть кнопку") { [weak self, weak root] in
                            UserDefaults.standard.set(false, forKey: Self.enabledKey)
                            root?.dismiss(animated: true) { self?.refresh() }
                        }
                    }
                }
        }
        root.present(UIHostingController(rootView: page), animated: true)
    }

    /// Opens the system share window over whatever shows the report.
    func present(sharing files: [URL]) -> Bool {
        // From the floating panel, or from the settings page in the app's own window.
        let panel = window?.rootViewController?.presentedViewController
        let appRoot = DiagnosticsRecorder.appWindows().first(where: \.isKeyWindow)?.rootViewController
        guard var top = panel ?? appRoot else { return false }
        while let next = top.presentedViewController { top = next }
        let share = UIActivityViewController(activityItems: files, applicationActivities: nil)
        share.popoverPresentationController?.sourceView = top.view
        share.popoverPresentationController?.sourceRect = CGRect(x: top.view.bounds.midX, y: top.view.bounds.midY,
                                                                width: 1, height: 1)
        top.present(share, animated: true)
        return true
    }
}

/// A round button that can be dragged anywhere along the edges.
@MainActor
final class DiagnosticsButtonController: UIViewController {
    let button = UIButton(type: .system)
    private let side: CGFloat = 46
    private static let leftKey = "diagnostics.buttonOnLeft"
    private static let heightKey = "diagnostics.buttonHeight"

    /// The window above the app also answers the rotation question; it must not undo the
    /// player's orientation lock.
    override var supportedInterfaceOrientations: UIInterfaceOrientationMask { OrientationGate.mask }

    override func viewDidLoad() {
        super.viewDidLoad()
        view.backgroundColor = .clear
        button.setImage(UIImage(systemName: "ladybug.fill"), for: .normal)
        button.tintColor = .white
        button.backgroundColor = UIColor.black.withAlphaComponent(0.55)
        button.layer.cornerRadius = side / 2
        button.layer.borderWidth = 1
        button.layer.borderColor = UIColor.white.withAlphaComponent(0.35).cgColor
        button.frame = CGRect(x: 0, y: 0, width: side, height: side)
        button.accessibilityLabel = "Диагностика"
        button.addTarget(self, action: #selector(tapped), for: .touchUpInside)
        button.addGestureRecognizer(UIPanGestureRecognizer(target: self, action: #selector(dragged)))
        button.addGestureRecognizer(UILongPressGestureRecognizer(target: self, action: #selector(held)))
        view.addSubview(button)
    }

    override func viewDidLayoutSubviews() {
        super.viewDidLayoutSubviews()
        place()
    }

    private var area: CGRect { view.bounds.inset(by: view.safeAreaInsets).insetBy(dx: 6, dy: 6) }

    private func place() {
        let defaults = UserDefaults.standard
        let height = min(1, max(0, defaults.object(forKey: Self.heightKey) as? Double ?? 0.35))
        let x = defaults.bool(forKey: Self.leftKey) ? area.minX + side / 2 : area.maxX - side / 2
        button.center = CGPoint(x: x, y: area.minY + side / 2 + max(0, area.height - side) * height)
    }

    @objc private func tapped() { DiagnosticsOverlay.shared.openPanel() }

    @objc private func held(_ gesture: UILongPressGestureRecognizer) {
        guard gesture.state == .began else { return }
        DiagnosticLog.shared.add(.mark, "the viewer marked a bug here")
        UINotificationFeedbackGenerator().notificationOccurred(.success)
        button.backgroundColor = .systemGreen
        UIView.animate(withDuration: 0.6, delay: 0.4, options: [.allowUserInteraction]) {
            self.button.backgroundColor = UIColor.black.withAlphaComponent(0.55)
        }
    }

    @objc private func dragged(_ gesture: UIPanGestureRecognizer) {
        let move = gesture.translation(in: view)
        button.center = CGPoint(x: button.center.x + move.x, y: button.center.y + move.y)
        gesture.setTranslation(.zero, in: view)
        guard gesture.state == .ended || gesture.state == .cancelled else { return }
        let height = (button.center.y - area.minY - side / 2) / max(1, area.height - side)
        UserDefaults.standard.set(button.center.x < view.bounds.midX, forKey: Self.leftKey)
        UserDefaults.standard.set(Double(min(1, max(0, height))), forKey: Self.heightKey)
        UIView.animate(withDuration: 0.2) { self.place() }
    }
}
