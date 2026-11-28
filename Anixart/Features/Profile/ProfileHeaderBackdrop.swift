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

    private static let height: CGFloat = 190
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
                        ZStack {
                            Color.black
                            LinearGradient(colors: [(wash.first ?? PosterTint.neutral.top).opacity(0.55),
                                                    (wash.last ?? PosterTint.neutral.bottom).opacity(0.22)],
                                           startPoint: .topLeading, endPoint: .bottomTrailing)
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
                // The most vivid hue (the blue of blue hair), then that of the right edge.
                let main = PosterColorExtractor.dominantAccent(of: thumbnail)
                let side = PosterColorExtractor.dominantAccent(of: thumbnail, in: PosterColorExtractor.rightEdge)
                let average = PosterColorExtractor.tint(of: thumbnail)
                wash = [main ?? average.top, side ?? main ?? average.bottom]
            }
    }
}
