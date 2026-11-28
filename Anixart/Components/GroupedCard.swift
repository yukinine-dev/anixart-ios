import SwiftUI

/// The grouped card of Material 3: the ends of a group are rounded, the joints between
/// neighbouring cards are nearly square.
enum GroupedCard {
    static let outer: CGFloat = 24
    static let inner: CGFloat = 6
    static let spacing: CGFloat = 3

    enum Position { case first, middle, last, single }

    static func shape(_ position: Position) -> UnevenRoundedRectangle {
        let top = position == .first || position == .single ? outer : inner
        let bottom = position == .last || position == .single ? outer : inner
        return UnevenRoundedRectangle(topLeadingRadius: top, bottomLeadingRadius: bottom,
                                      bottomTrailingRadius: bottom, topTrailingRadius: top, style: .continuous)
    }
}

extension View {
    func groupedCard(_ position: GroupedCard.Position, fill: Color = Theme.cardOnTint) -> some View {
        background(fill, in: GroupedCard.shape(position))
    }
}

extension View {
    /// A settings page built from `Form` or `List`: rounded groups on a black page.
    func settingsCardStyle() -> some View {
        scrollContentBackground(.hidden)
            .background(Theme.popupBackground.ignoresSafeArea())
            .environment(\.defaultMinListRowHeight, 58)
    }
}

/// The wide dark pill under a profile section: «Все списки», «Все оценки».
struct WideCardLabel: View {
    let title: String

    var body: some View {
        Text(title)
            .font(.ax(.headline)).foregroundStyle(.primary)
            .frame(maxWidth: .infinity, minHeight: 52)
            .background(Theme.cardOnTint, in: Capsule())
            .contentShape(Capsule())
    }
}
