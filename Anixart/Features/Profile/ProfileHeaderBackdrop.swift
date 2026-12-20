import SwiftUI

/// The coloured top of a profile: the cover picture, or, without one, a wash of the
/// avatar's own colours, as the Android beta 3 profile draws it.
@MainActor
struct ProfileHeaderBackdrop: View {
    let coverURL: URL?
    let avatarURL: URL?
    /// Draw upwards behind the status and navigation bars (not under the own-profile
    /// search header, which has a background of its own).
    var extendsUnderBar: Bool
    @State private var wash: [Color] = []

    private static let height: CGFloat = 142
    private static let reach: CGFloat = 130

    var body: some View {
        Color.clear
            .frame(height: Self.height)
            .background(alignment: .bottom) {
                Group {
                    if let coverURL {
                        CachedAsyncImage(url: coverURL, maxPixelSize: 1200) { image in
                            image.resizable().scaledToFill()
                        } placeholder: { Rectangle().fill(.quaternary) }
                    } else {
                        // Android: a dark base of the avatar's main colour, lit from the
                        // top-left corner and, softer, from the bottom-right one.
                        GeometryReader { geometry in
                            let reach = max(geometry.size.width, geometry.size.height)
                            let main = wash.first ?? PosterTint.neutral.top
                            ZStack {
                                Color.black
                                main.opacity(0.24)
                                RadialGradient(colors: [main.opacity(0.36), .clear], center: .topLeading,
                                               startRadius: 0, endRadius: reach * 0.75)
                                RadialGradient(colors: [(wash.last ?? main).opacity(0.24), .clear], center: .bottomTrailing,
                                               startRadius: 0, endRadius: reach * 0.7)
                            }
                        }
                    }
                }
                .frame(maxWidth: .infinity)
                .frame(height: Self.height + (extendsUnderBar ? Self.reach : 0))
                .clipped()
            }
            .accessibilityHidden(true)
            .task(id: avatarURL) {
                guard coverURL == nil, let avatarURL,
                      let thumbnail = await ImageLoader.shared.image(for: avatarURL, pixelSize: 64) else { return }
                // The hue that covers most of the picture (blue hair outweighs the pinks
                // around it); skin and warm backgrounds count for less.
                let main = PosterColorExtractor.widestHue(of: thumbnail)
                let average = PosterColorExtractor.tint(of: thumbnail)
                wash = [main ?? average.top, main ?? average.bottom]
            }
    }
}
