import SwiftUI

/// Hides the top panel while the page is dragged up (scrolling down) and brings it
/// back on the opposite drag, as the Android main screens do.
enum HeaderCollapse {
    static let threshold: CGFloat = 28

    /// The new hidden state for a drag, or nil when the drag says nothing: too short,
    /// or sideways (tab strips and carousels).
    static func hidden(after translation: CGSize) -> Bool? {
        guard abs(translation.height) > threshold,
              abs(translation.height) > abs(translation.width) * 1.5 else { return nil }
        return translation.height < 0
    }
}

private struct CollapsesHeader: ViewModifier {
    @Binding var isHidden: Bool
    @Environment(\.accessibilityReduceMotion) private var reduceMotion

    func body(content: Content) -> some View {
        content.simultaneousGesture(
            // Global coordinates: the page itself moves when the panel goes away.
            DragGesture(minimumDistance: HeaderCollapse.threshold, coordinateSpace: .global)
                .onChanged { value in
                    guard let hidden = HeaderCollapse.hidden(after: value.translation), hidden != isHidden else { return }
                    withAnimation(reduceMotion ? nil : .easeOut(duration: 0.22)) { isHidden = hidden }
                }
        )
    }
}

extension View {
    /// Folds a top panel away without removing it from the page.
    func collapsible(_ isHidden: Bool) -> some View {
        frame(maxHeight: isHidden ? 0 : nil, alignment: .bottom)
            .clipped()
            .opacity(isHidden ? 0 : 1)
            .allowsHitTesting(!isHidden)
            .accessibilityHidden(isHidden)
    }

    func collapsesHeader(_ isHidden: Binding<Bool>) -> some View { modifier(CollapsesHeader(isHidden: isHidden)) }
}
