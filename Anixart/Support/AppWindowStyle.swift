import SwiftUI
import UIKit

/// Light or dark is set on the windows themselves. `preferredColorScheme(nil)` does not
/// give the screen back to the system after a forced scheme: with a dark phone,
/// «По умолчанию» stayed light. `.unspecified` on a window does.
struct WindowStyleApplier: UIViewRepresentable {
    let style: UIUserInterfaceStyle

    func makeUIView(context: Context) -> Probe { Probe() }
    func updateUIView(_ view: Probe, context: Context) {
        view.style = style
        view.apply()
    }

    final class Probe: UIView {
        var style = UIUserInterfaceStyle.unspecified

        override func didMoveToWindow() {
            super.didMoveToWindow()
            apply()
        }

        func apply() {
            guard let scene = window?.windowScene else { return }
            for window in scene.windows where window.overrideUserInterfaceStyle != style {
                window.overrideUserInterfaceStyle = style
            }
        }
    }
}

/// A change of theme or accent dissolves instead of jumping: a picture of the screen as
/// it was lies over it and fades while the new colours are drawn underneath.
@MainActor
enum ThemeTransition {
    static let duration: TimeInterval = 0.35

    static func perform(_ change: () -> Void) {
        guard !UIAccessibility.isReduceMotionEnabled,
              let window = UIApplication.shared.connectedScenes
                .compactMap({ $0 as? UIWindowScene }).flatMap(\.windows).first(where: \.isKeyWindow),
              let snapshot = window.snapshotView(afterScreenUpdates: false) else {
            change()
            return
        }
        snapshot.isUserInteractionEnabled = false
        window.addSubview(snapshot)
        change()
        // A beat for the new colours to be drawn before the old picture starts to go.
        UIView.animate(withDuration: duration, delay: 0.05, options: [.curveEaseInOut],
                       animations: { snapshot.alpha = 0 },
                       completion: { _ in snapshot.removeFromSuperview() })
    }
}
