import SwiftUI
import UIKit

/// A swipe to the right anywhere on a pushed page goes back, as the Android back gesture
/// does. The release and profile pages hide the system back button, which also turns the
/// system edge swipe off, so the app brings its own: one recognizer on the window.
struct SwipeBackInstaller: UIViewRepresentable {
    func makeUIView(context: Context) -> Probe { Probe() }
    func updateUIView(_ view: Probe, context: Context) {}

    final class Probe: UIView {
        private var gesture: SwipeBackGesture?

        override func didMoveToWindow() {
            super.didMoveToWindow()
            gesture?.remove()
            gesture = nil
            if let window { gesture = SwipeBackGesture(window: window) }
        }
    }
}

enum SwipeBack {
    static let distance: CGFloat = 70
    static let velocity: CGFloat = 500

    /// A mostly horizontal movement to the right.
    static func shouldBegin(velocity: CGPoint) -> Bool {
        velocity.x > 0 && velocity.x > abs(velocity.y) * 1.5
    }

    static func shouldPop(translation: CGFloat, velocity: CGFloat) -> Bool {
        translation > 0 && (translation > distance || velocity > Self.velocity)
    }
}

@MainActor
final class SwipeBackGesture: NSObject, UIGestureRecognizerDelegate {
    private weak var window: UIWindow?
    private lazy var pan = UIPanGestureRecognizer(target: self, action: #selector(panned(_:)))

    init(window: UIWindow) {
        self.window = window
        super.init()
        pan.maximumNumberOfTouches = 1
        pan.delegate = self
        window.addGestureRecognizer(pan)
    }

    func remove() { window?.removeGestureRecognizer(pan) }

    func gestureRecognizerShouldBegin(_ gestureRecognizer: UIGestureRecognizer) -> Bool {
        guard let window, SwipeBack.shouldBegin(velocity: pan.velocity(in: window)),
              navigation(in: window.rootViewController) != nil else { return false }
        // Rows that scroll sideways, pagers, sliders and text keep the swipe for themselves.
        var view = window.hitTest(pan.location(in: window), with: nil)
        while let current = view {
            if current is UISlider || current is UITextField || current is UITextView { return false }
            // A row that has been scrolled keeps the swipe to scroll back; at its start
            // there is nothing to scroll, and the swipe goes back a page.
            if let scroll = current as? UIScrollView, scroll.contentSize.width > scroll.bounds.width + 1,
               scroll.contentOffset.x > -scroll.adjustedContentInset.left + 1 { return false }
            view = current.superview
        }
        return true
    }

    /// Vertical scroll views must not silence the back swipe by starting first.
    func gestureRecognizer(_ gestureRecognizer: UIGestureRecognizer,
                           shouldRecognizeSimultaneouslyWith other: UIGestureRecognizer) -> Bool { true }

    @objc private func panned(_ gesture: UIPanGestureRecognizer) {
        guard gesture.state == .ended, let window,
              SwipeBack.shouldPop(translation: gesture.translation(in: window).x,
                                  velocity: gesture.velocity(in: window).x),
              let navigation = navigation(in: window.rootViewController),
              navigation.transitionCoordinator == nil else { return }
        navigation.popViewController(animated: true)
    }

    /// The navigation stack on top that has somewhere to go back to. A presented screen
    /// hides everything under it, so only its own stacks count.
    private func navigation(in controller: UIViewController?) -> UINavigationController? {
        guard let controller else { return nil }
        if let presented = controller.presentedViewController, !presented.isBeingDismissed {
            return navigation(in: presented)
        }
        if controller.isViewLoaded, !isShown(controller.view) { return nil }
        for child in controller.children.reversed() {
            if let found = navigation(in: child) { return found }
        }
        if let navigation = controller as? UINavigationController, navigation.viewControllers.count > 1 {
            return navigation
        }
        return nil
    }

    private func isShown(_ view: UIView) -> Bool {
        var current: UIView? = view
        while let item = current {
            if item.isHidden || item.alpha <= 0.01 { return false }
            current = item.superview
        }
        return true
    }
}
