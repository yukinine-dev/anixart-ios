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
    @Environment(\.horizontalSizeClass) private var horizontalSizeClass
    @Environment(\.verticalSizeClass) private var verticalSizeClass
    @Environment(\.dynamicTypeSize) private var dynamicTypeSize
    let login: String
    let score: Int
    let isOwn: Bool
    let viewer: ProfileViewerKey?
    @Binding var infoPresentation: ProfileInfoPresentation?
    let onOwnInfo: () -> Void

    var body: some View {
        Button {
            guard viewer == env.session.viewerKey else { return }
            if infoPresentation != nil { infoPresentation = nil; return }
            if isOwn { onOwnInfo() }
            else {
                infoPresentation = ProfileInfoPresentation(source: .reputation, kind: ProfileInfoPresentationPolicy.kind(
                    horizontal: horizontalSizeClass, vertical: verticalSizeClass, dynamicType: dynamicTypeSize))
            }
        } label: {
            Text("\(score)")
                .font(.ax(.subheadline, .medium)).monospacedDigit()
                .padding(.horizontal, 8).padding(.vertical, 3)
                .foregroundStyle(Theme.listColor(.watching))
                .overlay(RoundedRectangle(cornerRadius: 6).strokeBorder(Theme.listColor(.watching), lineWidth: 1))
                .contentShape(Rectangle())
        }
        .buttonStyle(.plain)
        .accessibilityLabel("Уровень репутации \(login): \(score)")
        .profileInfoPresentation($infoPresentation, source: .reputation, title: "Репутация пользователя") {
            Text(ProfileReputationCopy.foreign(login: login, score: score))
                .font(.ax(.body)).fixedSize(horizontal: false, vertical: true)
        }
        .onChange(of: env.session.viewerKey) { _, current in if viewer != current { infoPresentation = nil } }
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
    /// Set on the viewer's own profile, where the same popup edits the links.
    var editAccount: ProfileAccountKey? = nil
    var isOwn = false
    @State private var copiedDiscord = false
    @State private var showsEditor = false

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
                if !isOwn {
                    Text("Связаться с \(profile.displayLogin)").font(.ax(.headline))
                        .fixedSize(horizontal: false, vertical: true)
                }
                if contacts.isEmpty {
                    Text(profile.isSocialHidden == true ? "Пользователь скрыл публичные контакты."
                         : (isOwn ? "Вы не указали публичные контакты." : "Пользователь не указал публичные контакты."))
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
                            contactRow(contact.name, value: contact.value) {
                                Image(contact.icon).resizable().scaledToFit().frame(width: 28, height: 28)
                            }
                        }.buttonStyle(.plain)
                    }
                }
                if copiedDiscord { Text("Имя Discord скопировано").font(.ax(.caption)).foregroundStyle(.secondary) }
                if isOwn, editAccount != nil {
                    Button {
                        infoPresentation = nil
                        showsEditor = true
                    } label: {
                        contactRow("Изменить социальные сети", value: nil) {
                            Image(systemName: "plus").font(.ax(.headline)).frame(width: 28, height: 28)
                        }
                    }.buttonStyle(.plain)
                }
            }
            .frame(maxWidth: .infinity, alignment: .leading)
        }
        .navigationDestination(isPresented: $showsEditor) {
            ProfileSocialEditorView(profileID: profile.id, account: editAccount)
        }
        .onChange(of: env.session.viewerKey) { _, current in if viewer != current { infoPresentation = nil; copiedDiscord = false } }
    }

    /// One network per card, aligned to the leading edge.
    private func contactRow<Icon: View>(_ title: String, value: String?, @ViewBuilder icon: () -> Icon) -> some View {
        HStack(spacing: 14) {
            icon()
            VStack(alignment: .leading, spacing: 2) {
                Text(title).font(.ax(.body, .medium))
                if let value { Text(value).font(.ax(.caption)).foregroundStyle(.secondary).lineLimit(1) }
            }
            Spacer(minLength: 0)
        }
        .padding(.horizontal, 14)
        .frame(maxWidth: .infinity, minHeight: 56, alignment: .leading)
        .background(Color.primary.opacity(0.1), in: RoundedRectangle(cornerRadius: 16, style: .continuous))
        .contentShape(Rectangle())
    }
}
