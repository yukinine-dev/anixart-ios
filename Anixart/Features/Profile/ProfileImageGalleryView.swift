import ImageIO
import SwiftUI

struct ProfileGalleryPresentation: Identifiable {
    let id = UUID()
    let urls: [URL]
    let initialIndex: Int
}

/// Pictures full screen: sideways to page, up or down to close, pinch or double tap to
/// zoom (with the same smoothing upscale as release frames). A single picture has no
/// counter.
@MainActor
struct ProfileImageGalleryView: View {
    @Environment(\.dismiss) private var dismiss
    let urls: [URL]
    @State private var index: Int
    @State private var controlsVisible = true
    @State private var dragOffset: CGFloat = 0

    init(urls: [URL], initialIndex: Int = 0) {
        self.urls = urls
        _index = State(initialValue: max(0, min(initialIndex, urls.count - 1)))
    }

    var body: some View {
        ZStack(alignment: .top) {
            Color.black.opacity(backdropOpacity).ignoresSafeArea()
            TabView(selection: $index) {
                ForEach(Array(urls.enumerated()), id: \.offset) { offset, url in
                    ProfileGalleryPage(url: url, onDrag: { distance in
                        if distance == 0 {
                            withAnimation(.spring(response: 0.3, dampingFraction: 0.85)) { dragOffset = 0 }
                        } else { dragOffset = distance }
                    }, onDismiss: { dismiss() })
                    .tag(offset)
                }
            }
            .tabViewStyle(.page(indexDisplayMode: .never))
            .offset(y: dragOffset)
            .simultaneousGesture(TapGesture().onEnded { controlsVisible.toggle() })
            if controlsVisible, dragOffset == 0 {
                HStack {
                    Button { dismiss() } label: { Image(systemName: "xmark").frame(width: 44, height: 44) }
                        .accessibilityLabel("Закрыть изображение")
                    Spacer()
                    if urls.count > 1 {
                        Text("\(index + 1) из \(urls.count)").font(.ax(.headline)).monospacedDigit()
                        Spacer()
                    }
                    if urls.indices.contains(index) {
                        ShareLink(item: urls[index]) { Image(systemName: "square.and.arrow.up").frame(width: 44, height: 44) }
                    }
                }
                .foregroundStyle(.white).padding(.horizontal, 12).background(.black.opacity(0.65))
            }
        }
        .presentationBackground(.clear)
        .statusBarHidden(!controlsVisible)
    }

    private var backdropOpacity: Double {
        let progress = Double(abs(dragOffset)) / 500
        return 1 - min(0.6, progress)
    }
}

/// One page. An animated picture keeps playing in the plain image view; a still one
/// gets the zoomable view.
@MainActor
private struct ProfileGalleryPage: View {
    let url: URL
    let onDrag: (CGFloat) -> Void
    let onDismiss: () -> Void
    @State private var image: UIImage?
    @State private var isAnimated = false
    @State private var failed = false

    var body: some View {
        Group {
            if isAnimated {
                ProfileThemeTexture(url: url, pixelSize: 1200, isAnimating: true) { frame, _ in
                    Image(uiImage: frame).renderingMode(.original).resizable().scaledToFit()
                } placeholder: { ProgressView().tint(.white) }
            } else if let image {
                ZoomableFrameView(image: image, onDrag: onDrag, onDismiss: onDismiss)
            } else if failed {
                Text("Не удалось загрузить изображение").font(.ax(.subheadline)).foregroundStyle(.white)
            } else {
                ProgressView().tint(.white)
            }
        }
        .frame(maxWidth: .infinity, maxHeight: .infinity)
        .task(id: url) {
            if let data = await ImageLoader.shared.data(for: url),
               let source = PhotoImageDecoder.source(from: data), CGImageSourceGetCount(source) > 1 {
                isAnimated = true
                return
            }
            image = await ImageLoader.shared.image(for: url, pixelSize: 2048)
            failed = image == nil
        }
    }
}
