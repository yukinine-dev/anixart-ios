import SwiftUI
import AnixartKit

/// Shared main-section header with profile, settings and notifications.
@MainActor
struct BrowsingHeader: View {
    @Environment(AppEnvironment.self) private var env
    let onSettings: () -> Void

    var body: some View {
        GlassGroup(spacing: 12) {
            HStack(spacing: 12) {
                HStack(spacing: 6) {
                    Image("LaunchMark").resizable().scaledToFit().frame(width: 32, height: 32)
                    Text("Anixart").font(.ax(.title3, .bold)).lineLimit(1).minimumScaleFactor(0.7)
                }
                .accessibilityElement(children: .combine)
                Spacer(minLength: 0)
                profileButton
                Button(action: onSettings) {
                    Image(systemName: "gearshape").font(.ax(.title3)).foregroundStyle(.secondary)
                        .frame(width: 44, height: 44)
                        .contentShape(Rectangle())
                }
                .accessibilityLabel("Настройки")
                NavigationLink { NotificationsView() } label: {
                    Image(systemName: "bell").font(.ax(.title3)).foregroundStyle(.secondary)
                        .frame(width: 44, height: 44)
                        .contentShape(Rectangle())
                        .overlay(alignment: .topTrailing) {
                            if env.session.unreadNotifications > 0 {
                                Circle().fill(Theme.accent).frame(width: 8, height: 8).offset(x: 3, y: -2)
                            }
                        }
                }
                .accessibilityLabel("Уведомления")
            }
        }
        .padding(.horizontal)
        .padding(.vertical, 8)
    }

    @ViewBuilder
    private var profileButton: some View {
        if let id = env.session.currentProfileID {
            NavigationLink { ProfileView(profileID: id, isOwnProfile: true, viewer: env.session.viewerKey, showsBackButton: true) } label: {
                Avatar(url: AnixartURL.image(env.session.profile?.avatar), size: 36)
                    .frame(width: 44, height: 44)
                    .overlay(alignment: .topTrailing) {
                        if env.session.profile?.isBanned == true {
                            Image(systemName: "exclamationmark.circle.fill").foregroundStyle(.white, .red)
                        }
                    }
            }
            .accessibilityLabel("Мой профиль")
            .accessibilityIdentifier("browsing.profile")
            .contextMenu {
                NavigationLink { FriendsView(profileID: id, viewer: env.session.viewerKey) } label: {
                    Label("Мои друзья", systemImage: "person.2")
                }
                NavigationLink { ProfileEditorView(profileID: id, account: env.session.accountKey) } label: {
                    Label("Редактировать", systemImage: "pencil")
                }
            }
        } else {
            Button { env.session.promptSignIn() } label: {
                Image(systemName: "person.crop.circle").font(.system(size: 30)).frame(width: 44, height: 44)
            }
            .accessibilityLabel("Войти в профиль")
        }
    }
}
