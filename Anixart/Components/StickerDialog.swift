import SwiftUI

/// The Android dialog with a sticker: the animation on a lighter band, the title and
/// text under it, then an outlined and a filled button side by side. Meant for a
/// full-screen cover with a clear background.
@MainActor
struct StickerDialog: View {
    let sticker: String
    let title: String
    let message: String
    var footnote: String?
    let secondaryTitle: String
    let primaryTitle: String
    let onSecondary: () -> Void
    let onPrimary: () -> Void

    var body: some View {
        ZStack {
            Color.black.opacity(0.6).ignoresSafeArea()
            ScrollView {
                VStack(spacing: 0) {
                    StickerView(name: sticker, size: 168)
                        .frame(maxWidth: .infinity)
                        .padding(.top, 16)
                        .background(Color.primary.opacity(0.14))
                    VStack(spacing: 14) {
                        Text(title).font(.ax(.title2, .semibold)).multilineTextAlignment(.center)
                        Text(message).font(.ax(.subheadline)).multilineTextAlignment(.center)
                        if let footnote {
                            Text(footnote).font(.ax(.caption)).foregroundStyle(.secondary).multilineTextAlignment(.center)
                        }
                        HStack(spacing: 10) {
                            Button(action: onSecondary) {
                                Text(secondaryTitle).font(.ax(.body, .semibold)).foregroundStyle(.primary)
                                    .frame(maxWidth: .infinity, minHeight: 48)
                                    .overlay(Capsule().strokeBorder(Color.primary.opacity(0.25)))
                                    .contentShape(Capsule())
                            }
                            Button(action: onPrimary) {
                                Text(primaryTitle).font(.ax(.body, .semibold)).foregroundStyle(Theme.popupBackground)
                                    .lineLimit(1).minimumScaleFactor(0.8)
                                    .frame(maxWidth: .infinity, minHeight: 48)
                                    .background(Color.primary.opacity(0.9), in: Capsule())
                            }
                        }
                        .buttonStyle(.plain)
                        .padding(.top, 6)
                    }
                    .padding(24)
                }
                .background(Color(.secondarySystemBackground))
                .clipShape(RoundedRectangle(cornerRadius: 28, style: .continuous))
                .frame(maxWidth: 380)
                .padding(24)
                .containerRelativeFrame(.vertical, alignment: .center) { height, _ in height }
            }
            .scrollBounceBehavior(.basedOnSize)
        }
        .presentationBackground(.clear)
    }
}

/// What the app's one sign-in presentation holds: «Еще не с нами?!» first when a guest
/// tried to do something, then the sign-in pages.
@MainActor
struct SignInFlowView: View {
    @Environment(AppEnvironment.self) private var env

    var body: some View {
        if env.session.asksBeforeSignIn {
            StickerDialog(
                sticker: "sticker_1", title: "Еще не с нами?!",
                message: "Войдите или создайте профиль, чтобы открыть для себя весь функционал приложения!",
                secondaryTitle: "Позже", primaryTitle: "Авторизация",
                onSecondary: { env.session.asksBeforeSignIn = false; env.session.isPresentingAuth = false },
                onPrimary: { env.session.asksBeforeSignIn = false })
        } else {
            AuthView().anixartAppearance()
        }
    }
}
