import SwiftUI

/// A choice drawn as Android draws it: a small picture of the layout in a frame of one
/// fixed shape, a check mark on the chosen one and the name under it.
struct PictureChoiceCard<Picture: View>: View {
    let title: String
    let isSelected: Bool
    let action: () -> Void
    @ViewBuilder var picture: Picture

    var body: some View {
        Button(action: action) {
            VStack(spacing: 8) {
                // The frame decides the size, so every card of a row is alike whatever
                // is drawn inside.
                Color.clear
                    .aspectRatio(0.75, contentMode: .fit)
                    .frame(maxWidth: 100)
                    .overlay { picture.padding(14) }
                    .background(Color.primary.opacity(isSelected ? 0.12 : 0.03),
                                in: RoundedRectangle(cornerRadius: 18, style: .continuous))
                    .overlay(RoundedRectangle(cornerRadius: 18, style: .continuous)
                        .strokeBorder(isSelected ? Theme.accent : Color.primary.opacity(0.25), lineWidth: 2))
                    .overlay(alignment: .bottomTrailing) {
                        if isSelected {
                            Image(systemName: "checkmark.circle.fill").foregroundStyle(Theme.accent).padding(8)
                        }
                    }
                Text(title).font(.ax(.caption)).foregroundStyle(isSelected ? Color.primary : Color.secondary)
                    .multilineTextAlignment(.center).lineLimit(2, reservesSpace: true)
            }
            .frame(maxWidth: .infinity)
        }
        .buttonStyle(.plain)
        .accessibilityLabel(title)
        .accessibilityAddTraits(isSelected ? [.isSelected] : [])
    }
}

/// Lines of text: a list.
struct ListLayoutPicture: View {
    /// How many of the four lines are drawn bright.
    var bright = 4

    var body: some View {
        VStack(spacing: 9) {
            ForEach(0..<4, id: \.self) { row in
                Capsule().fill(Color.primary.opacity(row < bright ? 0.45 : 0.2)).frame(height: 7)
            }
        }
        .frame(maxHeight: .infinity, alignment: .top)
    }
}

/// Two by two tiles: a grid.
struct GridLayoutPicture: View {
    var body: some View {
        VStack(spacing: 8) {
            ForEach(0..<2, id: \.self) { row in
                HStack(spacing: 8) {
                    ForEach(0..<2, id: \.self) { column in
                        RoundedRectangle(cornerRadius: 4).fill(Color.primary.opacity(row == column ? 0.45 : 0.2))
                    }
                }
            }
        }
    }
}
