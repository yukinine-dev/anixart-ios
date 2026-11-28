import SwiftUI

/// One card's piece of the franchise timeline: a line above (unless first), a line below
/// (unless last) and a marker in the middle. The release currently open is a white dot
/// in a wider translucent ring (Android beta 3).
struct TimelineRail: View {
    var hasTop: Bool
    var hasBottom: Bool
    var isCurrent: Bool

    /// The line stops short of the marker, so it never shows through it.
    private var clearance: CGFloat { isCurrent ? 13 : 10 }

    var body: some View {
        GeometryReader { geometry in
            let mid = geometry.size.height / 2
            let x = geometry.size.width / 2
            Path { path in
                if hasTop, mid > clearance {
                    path.move(to: CGPoint(x: x, y: 0))
                    path.addLine(to: CGPoint(x: x, y: mid - clearance))
                }
                if hasBottom, geometry.size.height > mid + clearance {
                    path.move(to: CGPoint(x: x, y: mid + clearance))
                    path.addLine(to: CGPoint(x: x, y: geometry.size.height))
                }
            }
            .stroke(Color.primary.opacity(0.18), lineWidth: 2)
            ZStack {
                if isCurrent {
                    Circle().fill(Color.primary.opacity(0.24)).frame(width: 22, height: 22)
                    Circle().fill(Color.primary.opacity(0.92)).frame(width: 12, height: 12)
                } else {
                    Circle().fill(Color.primary.opacity(0.45)).frame(width: 9, height: 9)
                }
            }
            .position(x: x, y: mid)
        }
        .frame(width: 24)
        .accessibilityHidden(true)
    }
}
