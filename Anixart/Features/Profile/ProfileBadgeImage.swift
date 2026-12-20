import SwiftUI
import UIKit
import Lottie
import AnixartKit

@MainActor
struct ProfileBadgeImage: View {
    let badge: Badge
    var size: CGFloat = 88
    @Environment(\.scenePhase) private var scenePhase
    @Environment(\.accessibilityReduceMotion) private var reduceMotion
    @AppStorage(DeviceAppearancePreferenceKey.resourceSaving) private var resourceSaving = false
    @State private var isVisible = false

    var body: some View {
        Group {
            if badge.isAnimated, let url = badge.artworkURL {
                ProfileAnimatedBadgeImage(url: url, isAnimating: ProfileBadgePlayback.allowsAnimation(
                    isVisible: isVisible, isActive: scenePhase == .active,
                    reduceMotion: reduceMotion, resourceSaving: resourceSaving))
            } else {
                CachedAsyncImage(url: badge.artworkURL, maxPixelSize: size) {
                    $0.resizable().scaledToFit()
                } placeholder: { ProfileBadgeImagePlaceholder() }
            }
        }
        .frame(width: size, height: size)
        .clipped()
        .background {
            GeometryReader { geometry in
                Color.clear.preference(key: ProfileBadgeImageVisibility.self,
                                       value: geometry.frame(in: .global).intersects(UIScreen.main.bounds))
            }
        }
        .onPreferenceChange(ProfileBadgeImageVisibility.self) { isVisible = $0 }
        .onDisappear { isVisible = false }
        .accessibilityLabel(badge.name ?? "Значок")
    }
}

/// The badge beside a comment author's name, the size of an emoji. Type 0 is a flat
/// picture; the others (the pumpkin among them) are Lottie files.
@MainActor
struct CommentAuthorBadge: View {
    let url: String?
    let type: Int?
    var name: String?
    @Environment(\.scenePhase) private var scenePhase
    @Environment(\.accessibilityReduceMotion) private var reduceMotion
    @AppStorage(DeviceAppearancePreferenceKey.resourceSaving) private var resourceSaving = false
    @State private var isVisible = false

    var body: some View {
        if let url = AnixartURL.image(url) {
            Group {
                if (type ?? 0) == 0 {
                    CachedAsyncImage(url: url, maxPixelSize: 66) { $0.resizable().scaledToFit() } placeholder: { Color.clear }
                } else {
                    ProfileAnimatedBadgeImage(url: url, isAnimating: ProfileBadgePlayback.allowsAnimation(
                        isVisible: isVisible, isActive: scenePhase == .active,
                        reduceMotion: reduceMotion, resourceSaving: resourceSaving), showsPlaceholder: false)
                }
            }
            // The height of the name's letters, as Android sizes it.
            .frame(width: 20, height: 20)
            .clipped()
            .onAppear { isVisible = true }
            .onDisappear { isVisible = false }
            .accessibilityLabel(name ?? "Значок")
        }
    }
}

private struct ProfileBadgeImageVisibility: PreferenceKey {
    static var defaultValue = false
    static func reduce(value: inout Bool, nextValue: () -> Bool) { value = value || nextValue() }
}

private struct ProfileBadgeImagePlaceholder: View {
    var body: some View {
        Image(systemName: "seal").resizable().scaledToFit().foregroundStyle(.tertiary).padding(12)
    }
}

@MainActor
private struct ProfileAnimatedBadgeImage: View {
    let url: URL
    let isAnimating: Bool
    var showsPlaceholder = true
    @State private var animation: LottieAnimation?
    @State private var loadedURL: URL?

    var body: some View {
        Group {
            if let animation, loadedURL == url {
                ProfileBadgeLottieView(animation: animation, isAnimating: isAnimating)
            } else if showsPlaceholder {
                // Its inset leaves nothing visible at the size of an emoji.
                ProfileBadgeImagePlaceholder()
            } else {
                Color.clear
            }
        }
        .task(id: url) {
            animation = nil
            loadedURL = nil
            let loaded = await ProfileBadgeAnimationLoader.shared.animation(for: url)
            guard !Task.isCancelled else { return }
            animation = loaded
            loadedURL = url
        }
    }
}

/// Keep the authored JSON timeline. Visibility/power preferences only pause it;
/// unrelated SwiftUI updates must not recreate the layer or restart its clock.
@MainActor
enum ProfileBadgePlayback {
    static func allowsAnimation(isVisible: Bool, isActive: Bool, reduceMotion: Bool, resourceSaving: Bool) -> Bool {
        isVisible && isActive && !reduceMotion && !resourceSaving
    }

    static func update(_ view: LottieAnimationView, animation: LottieAnimation, isAnimating: Bool) {
        if view.animation !== animation {
            view.animation = animation
            view.currentProgress = 0
        }
        if isAnimating {
            if !view.isAnimationPlaying && !view.isAnimationQueued { view.play() }
        } else {
            view.pause()
        }
    }
}

@MainActor
struct ProfileBadgeLottieView: UIViewRepresentable {
    let animation: LottieAnimation
    let isAnimating: Bool

    func makeUIView(context: Context) -> LottieAnimationView {
        let view = LottieAnimationView(animation: nil)
        view.contentMode = .scaleAspectFit
        // A sticker can draw outside its canvas (the «Я вижу матрицу» X fills the whole screen
        // otherwise); Android clips to the composition, so do the same.
        view.clipsToBounds = true
        view.backgroundBehavior = .pause
        view.loopMode = .loop
        view.respectAnimationFrameRate = true
        view.animateLayoutChangesWithCurrentCoreAnimationContext = false
        view.isUserInteractionEnabled = false
        view.isAccessibilityElement = false
        view.setContentHuggingPriority(.defaultLow, for: .horizontal)
        view.setContentHuggingPriority(.defaultLow, for: .vertical)
        view.setContentCompressionResistancePriority(.defaultLow, for: .horizontal)
        view.setContentCompressionResistancePriority(.defaultLow, for: .vertical)
        ProfileBadgePlayback.update(view, animation: animation, isAnimating: isAnimating)
        return view
    }

    func sizeThatFits(_ proposal: ProposedViewSize, uiView: LottieAnimationView, context: Context) -> CGSize? {
        proposal.replacingUnspecifiedDimensions(by: CGSize(width: 22, height: 22))
    }

    func updateUIView(_ view: LottieAnimationView, context: Context) {
        ProfileBadgePlayback.update(view, animation: animation, isAnimating: isAnimating)
    }

    static func dismantleUIView(_ view: LottieAnimationView, coordinator: ()) {
        view.pause()
        view.animation = nil
    }
}
