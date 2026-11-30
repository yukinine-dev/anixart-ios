import UIKit
import UIKit.UIGestureRecognizerSubclass
import AnixartKit

/// Notes where the screen was touched and which view took it. It never recognises
/// anything, so the app's own gestures behave as without it. The keyboard lives in
/// another window and is not watched: typed text never reaches the log.
final class TouchTrace: UIGestureRecognizer, UIGestureRecognizerDelegate {
    private var start: CGPoint?

    override init(target: Any?, action: Selector?) {
        super.init(target: target, action: action)
        cancelsTouchesInView = false
        delaysTouchesBegan = false
        delaysTouchesEnded = false
        delegate = self
    }

    override func touchesBegan(_ touches: Set<UITouch>, with event: UIEvent) {
        start = touches.first?.location(in: view)
    }

    override func touchesEnded(_ touches: Set<UITouch>, with event: UIEvent) {
        defer { state = .failed }
        guard let touch = touches.first, let start, let window = view as? UIWindow else { return }
        let end = touch.location(in: window)
        let moved = hypot(end.x - start.x, end.y - start.y) > 12
        let target = window.hitTest(start, with: nil)
        var text = moved ? "swipe \(Self.point(start)) to \(Self.point(end))" : "tap \(Self.point(start))"
        let name = target.map { String(String(describing: type(of: $0)).prefix(80)) } ?? "nothing"
        text += " on \(name)"
        DiagnosticLog.shared.add(.tap, text)
    }

    override func touchesCancelled(_ touches: Set<UITouch>, with event: UIEvent) {
        state = .failed
    }

    override func reset() {
        super.reset()
        start = nil
    }

    override func canPrevent(_ preventedGestureRecognizer: UIGestureRecognizer) -> Bool { false }

    override func canBePrevented(by preventingGestureRecognizer: UIGestureRecognizer) -> Bool { false }

    func gestureRecognizer(_ gestureRecognizer: UIGestureRecognizer,
                           shouldRecognizeSimultaneouslyWith other: UIGestureRecognizer) -> Bool { true }

    private static func point(_ value: CGPoint) -> String { "(\(Int(value.x)), \(Int(value.y)))" }
}
