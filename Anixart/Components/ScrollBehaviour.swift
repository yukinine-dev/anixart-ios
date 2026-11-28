import SwiftUI
import UIKit

extension View {
    /// For the content of a vertical page: exactly as wide as the page, so nothing inside
    /// can make it drag sideways.
    func pinnedToPageWidth() -> some View {
        containerRelativeFrame(.horizontal)
    }

    /// For the content of a horizontal row: at either end it gives only a little, as on
    /// Android, where iOS would let it be pulled half a screen away.
    func limitedRowOverscroll(_ limit: CGFloat = 24) -> some View {
        background(RowOverscrollLimit(limit: limit).frame(width: 0, height: 0))
    }
}

private struct RowOverscrollLimit: UIViewRepresentable {
    let limit: CGFloat

    func makeUIView(context: Context) -> Probe { Probe(limit: limit) }
    func updateUIView(_ view: Probe, context: Context) {}

    final class Probe: UIView {
        private let limit: CGFloat
        private var observation: NSKeyValueObservation?

        init(limit: CGFloat) {
            self.limit = limit
            super.init(frame: .zero)
            isUserInteractionEnabled = false
        }

        required init?(coder: NSCoder) { fatalError("not used from a nib") }

        override func didMoveToWindow() {
            super.didMoveToWindow()
            observation = nil
            guard window != nil else { return }
            var parent = superview
            while let view = parent, !(view is UIScrollView) { parent = view.superview }
            guard let scroll = parent as? UIScrollView else { return }
            let limit = limit
            observation = scroll.observe(\.contentOffset) { scroll, _ in
                MainActor.assumeIsolated { RowOverscrollLimit.clamp(scroll, to: limit) }
            }
        }
    }

    @MainActor
    static func clamp(_ scroll: UIScrollView, to limit: CGFloat) {
        let lowest = -scroll.adjustedContentInset.left
        let highest = max(lowest, scroll.contentSize.width - scroll.bounds.width + scroll.adjustedContentInset.right)
        let x = scroll.contentOffset.x
        // Already inside the range after the write, so the observer settles at once.
        if x < lowest - limit - 0.5 { scroll.contentOffset.x = lowest - limit }
        else if x > highest + limit + 0.5 { scroll.contentOffset.x = highest + limit }
    }
}
