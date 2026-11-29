import SwiftUI
import Lottie

/// One of the stickers of the Android app (`res/raw/sticker_N`), looping while visible.
/// Android uses 1 in the «Еще не с нами?!» window, 2 on the guest pages, 6 for the own
/// tab of Главная and 7 for a feed without subscriptions.
@MainActor
struct StickerView: View {
    let name: String
    var size: CGFloat = 180
    @Environment(\.scenePhase) private var scenePhase
    @Environment(\.accessibilityReduceMotion) private var reduceMotion
    @AppStorage(DeviceAppearancePreferenceKey.resourceSaving) private var resourceSaving = false
    @State private var isVisible = false
    @State private var animation: LottieAnimation?

    var body: some View {
        Group {
            if let animation {
                ProfileBadgeLottieView(animation: animation, isAnimating: ProfileBadgePlayback.allowsAnimation(
                    isVisible: isVisible, isActive: scenePhase == .active,
                    reduceMotion: reduceMotion, resourceSaving: resourceSaving))
            } else {
                Color.clear
            }
        }
        .frame(width: size, height: size)
        .clipped()
        .accessibilityHidden(true)
        .task(id: name) { animation = LottieAnimation.named(name) }
        .onAppear { isVisible = true }
        .onDisappear { isVisible = false }
    }
}
