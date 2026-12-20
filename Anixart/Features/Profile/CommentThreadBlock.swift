import SwiftUI
import AnixartKit

/// A comment with the way to its replies: as on Android a thread line leaves the avatar
/// and bends into «Показать N ответов».
struct CommentThreadBlock<Row: View>: View {
    let replyCount: Int
    let onOpenReplies: () -> Void
    @ViewBuilder var row: Row

    var body: some View {
        VStack(alignment: .leading, spacing: 0) {
            row
            if replyCount > 0 {
                // A button, not a link: in a list a link would add its own chevron.
                Button(action: onOpenReplies) {
                    HStack(spacing: 8) {
                        Text("Показать \(Plural.replies(replyCount))")
                        Image(systemName: "chevron.right").font(.ax(.footnote, .semibold))
                    }
                    .font(.ax(.subheadline, .medium))
                    .foregroundStyle(.primary)
                    .frame(minHeight: 32)
                    .contentShape(Rectangle())
                }
                .buttonStyle(.borderless)
                .padding(.leading, 62)
                .padding(.top, 6)
            }
        }
        .background(alignment: .topLeading) {
            if replyCount > 0 {
                GeometryReader { geometry in
                    Path { path in
                        let radius: CGFloat = 14
                        let end = geometry.size.height - 16
                        let start: CGFloat = 8 + 44 + 6
                        guard end - radius > start else { return }
                        path.move(to: CGPoint(x: 22, y: start))
                        path.addLine(to: CGPoint(x: 22, y: end - radius))
                        path.addQuadCurve(to: CGPoint(x: 22 + radius, y: end), control: CGPoint(x: 22, y: end))
                        path.addLine(to: CGPoint(x: 52, y: end))
                    }
                    .stroke(Color.primary.opacity(0.2), lineWidth: 2)
                }
                .accessibilityHidden(true)
                .allowsHitTesting(false)
            }
        }
    }
}
