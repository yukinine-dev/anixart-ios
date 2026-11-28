import SwiftUI
import UIKit
import AnixartKit

/// The message bubble of a friend row. Anixart has no private messages, so it offers
/// the networks the friend has published.
@MainActor
struct FriendContactButton: View {
    @Environment(AppEnvironment.self) private var env
    let profile: Profile
    let viewer: ProfileViewerKey
    @State private var contacts: [FriendContact] = []
    @State private var showsContacts = false
    @State private var message: String?
    @State private var isLoading = false

    var body: some View {
        Button { Task { await load() } } label: {
            Group {
                if isLoading { ProgressView() }
                else { Image(systemName: "bubble.left").font(.ax(.title3)) }
            }
            .frame(width: 44, height: 44)
            .contentShape(Rectangle())
        }
        .buttonStyle(.borderless)
        .foregroundStyle(.primary)
        .accessibilityLabel("Связаться с \(profile.displayLogin)")
        .popupSheet(isPresented: $showsContacts) {
            FriendContactSheet(contacts: contacts)
        }
        .alert("Связаться", isPresented: Binding(get: { message != nil }, set: { if !$0 { message = nil } })) {
            Button("Понятно", role: .cancel) { }
        } message: { Text(message ?? "") }
    }

    private func load() async {
        guard !isLoading, viewer == env.session.viewerKey else { return }
        isLoading = true
        defer { isLoading = false }
        do {
            let response = try await env.session.sendViewerRequest(ProfileEndpoints.social(id: profile.id), for: viewer)
            contacts = [("VK", "SocialVK", response.vkPage), ("Telegram", "SocialTelegram", response.tgPage),
                        ("Discord", "SocialDiscord", response.discordPage), ("TikTok", "SocialTikTok", response.ttPage)]
                .compactMap { name, icon, value in
                    guard let value = value?.trimmingCharacters(in: .whitespacesAndNewlines), !value.isEmpty else { return nil }
                    return FriendContact(name: name, icon: icon, value: value)
                }
            if contacts.isEmpty { message = "Пользователь не указал публичные контакты." }
            else { showsContacts = true }
        } catch {
            if !ProfileRequestFailure.isCancellation(error) { message = Paginator<Profile>.message(for: error) }
        }
    }
}

private struct FriendContact: Identifiable {
    let name: String
    let icon: String
    let value: String
    var id: String { name }
}

/// «Отправить сообщение»: one row per published network and a wide close button.
@MainActor
private struct FriendContactSheet: View {
    @Environment(\.dismiss) private var dismiss
    @Environment(\.openURL) private var openURL
    let contacts: [FriendContact]
    /// A network without a page to open gets its name copied instead.
    @State private var copied: String?

    private var height: CGFloat { 168 + CGFloat(contacts.count) * 52 }

    var body: some View {
        VStack(alignment: .leading, spacing: 0) {
            Text("Отправить сообщение")
                .font(.ax(.title2, .semibold))
                .padding(.horizontal, 24)
                .padding(.bottom, 8)
            ScrollView {
                VStack(spacing: 0) {
                    ForEach(contacts) { contact in row(contact) }
                }
            }
            .scrollBounceBehavior(.basedOnSize)
            Button { dismiss() } label: {
                Text("Закрыть")
                    .font(.ax(.body, .semibold))
                    .frame(maxWidth: .infinity, minHeight: 48)
                    .background(Color.primary.opacity(0.14), in: Capsule())
                    .contentShape(Capsule())
            }
            .buttonStyle(.plain)
            .padding(.horizontal, 24)
            .padding(.vertical, 12)
        }
        .padding(.top, 28)
        .presentationDetents([.height(height), .large])
        .presentationDragIndicator(.visible)
    }

    private func row(_ contact: FriendContact) -> some View {
        Button {
            if let url = ProfileSocialAddress.url(contact.value, service: contact.name) {
                dismiss()
                openURL(url)
            } else {
                UIPasteboard.general.string = contact.value
                copied = contact.name
            }
        } label: {
            HStack(spacing: 20) {
                Image(contact.icon).resizable().scaledToFit().frame(width: 24, height: 24)
                Text(contact.name).font(.ax(.body))
                Spacer()
                if copied == contact.name {
                    Text("Имя скопировано").font(.ax(.subheadline)).foregroundStyle(.secondary)
                }
            }
            .padding(.horizontal, 28)
            .frame(minHeight: 52)
            .contentShape(Rectangle())
        }
        .buttonStyle(.plain)
    }
}
