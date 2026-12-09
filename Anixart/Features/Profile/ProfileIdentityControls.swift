import SwiftUI
import UIKit
import AnixartKit

enum ProfileReputationCopy {
    static func foreign(login: String, score: Int) -> String {
        "Уровень репутации пользователя \(login): \(score). Это репутация владельца этого профиля."
    }
}

@MainActor
struct ProfileReputationBadge: View {
    @Environment(AppEnvironment.self) private var env
    let login: String
    let score: Int
    let isOwn: Bool
    let viewer: ProfileViewerKey?
    @Binding var infoPresentation: ProfileInfoPresentation?
    let onOwnInfo: () -> Void
    @State private var showsHint = false

    var body: some View {
        Button {
            guard viewer == env.session.viewerKey else { return }
            infoPresentation = nil
            if isOwn { onOwnInfo() }
            else { showsHint.toggle() }
        } label: {
            Text("\(score)")
                .font(.ax(.subheadline)).monospacedDigit()
                .padding(.horizontal, 11).padding(.vertical, 3)
                .foregroundStyle(Theme.listColor(.watching))
                // As on Android: a hairline in a quieter shade than the number.
                .overlay(RoundedRectangle(cornerRadius: 8, style: .continuous)
                    .strokeBorder(Theme.listColor(.watching).opacity(0.65), lineWidth: 1))
                .contentShape(Rectangle())
        }
        .buttonStyle(.plain)
        .accessibilityLabel("Уровень репутации \(login): \(score)")
        .calloutBubble(isPresented: $showsHint, text: "Уровень репутации пользователя")
        .onChange(of: env.session.viewerKey) { _, current in if viewer != current { showsHint = false } }
    }
}

/// Published contact methods are not a guessed Anixart direct-message endpoint.
/// Nothing is sent or copied until the user chooses a public contact explicitly.
@MainActor
struct ProfileContactButton: View {
    @Environment(AppEnvironment.self) private var env
    @Environment(\.openURL) private var openURL
    @Environment(\.horizontalSizeClass) private var horizontalSizeClass
    @Environment(\.verticalSizeClass) private var verticalSizeClass
    @Environment(\.dynamicTypeSize) private var dynamicTypeSize
    let profile: Profile
    let viewer: ProfileViewerKey?
    @Binding var infoPresentation: ProfileInfoPresentation?
    @State private var copiedDiscord = false

    private var contacts: [(name: String, icon: String, value: String)] { ProfileSocialService.contacts(of: profile) }

    var body: some View {
        Button {
            guard viewer == env.session.viewerKey else { return }
            if infoPresentation != nil { infoPresentation = nil; return }
            copiedDiscord = false
            infoPresentation = ProfileInfoPresentation(source: .contacts, kind: ProfileInfoPresentationPolicy.kind(
                horizontal: horizontalSizeClass, vertical: verticalSizeClass, dynamicType: dynamicTypeSize))
        } label: {
            Image(systemName: "bubble.left")
                .font(.ax(.headline)).foregroundStyle(.secondary)
                .frame(width: 46, height: 46)
                .background(Theme.raisedSurface, in: Circle()).contentShape(Circle())
        }
        .buttonStyle(.plain).accessibilityLabel("Связаться")
        .disabled(viewer != env.session.viewerKey)
        .profileInfoPresentation($infoPresentation, source: .contacts, title: "Контакты") {
            VStack(alignment: .leading, spacing: 10) {
                Text("Отправить сообщение").font(.ax(.title2))
                    .fixedSize(horizontal: false, vertical: true).padding(.bottom, 8)
                if contacts.isEmpty {
                    Text(profile.isSocialHidden == true ? "Пользователь скрыл публичные контакты." : "Пользователь не указал публичные контакты.")
                        .font(.ax(.subheadline)).foregroundStyle(.secondary)
                        .frame(maxWidth: .infinity, alignment: .leading)
                } else {
                    ForEach(contacts, id: \.name) { contact in
                        Button {
                            guard viewer == env.session.viewerKey else { return }
                            if let url = ProfileSocialAddress.url(contact.value, service: contact.name) {
                                infoPresentation = nil
                                openURL(url)
                            }
                            else if contact.name == "Discord" { UIPasteboard.general.string = contact.value; copiedDiscord = true }
                        } label: {
                            contactRow(contact.name) {
                                Image(contact.icon).resizable().scaledToFit().frame(width: 28, height: 28)
                            }
                        }.buttonStyle(.plain)
                    }
                }
                if copiedDiscord { Text("Имя Discord скопировано").font(.ax(.caption)).foregroundStyle(.secondary) }
            }
            .frame(maxWidth: .infinity, alignment: .leading)
        }
        .onChange(of: env.session.viewerKey) { _, current in if viewer != current { infoPresentation = nil; copiedDiscord = false } }
    }

    /// One network per line, the way Android lists them: icon and the network's name.
    private func contactRow<Icon: View>(_ title: String, @ViewBuilder icon: () -> Icon) -> some View {
        HStack(spacing: 24) {
            icon().frame(width: 28, height: 28)
            Text(title == "VK" ? "ВКонтакте" : title).font(.ax(.title3))
            Spacer(minLength: 0)
        }
        .frame(maxWidth: .infinity, minHeight: 52, alignment: .leading)
        .contentShape(Rectangle())
    }
}
