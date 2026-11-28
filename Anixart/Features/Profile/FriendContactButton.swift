import SwiftUI
import UIKit
import AnixartKit

/// The message bubble of a friend row. Anixart has no private messages, so it offers
/// the networks the friend has published.
@MainActor
struct FriendContactButton: View {
    @Environment(AppEnvironment.self) private var env
    @Environment(\.openURL) private var openURL
    let profile: Profile
    let viewer: ProfileViewerKey
    @State private var contacts: [(name: String, value: String)] = []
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
        .confirmationDialog("Связаться с \(profile.displayLogin)", isPresented: $showsContacts, titleVisibility: .visible) {
            ForEach(contacts, id: \.name) { contact in
                Button(contact.name) {
                    if let url = ProfileSocialAddress.url(contact.value, service: contact.name) { openURL(url) }
                    else {
                        UIPasteboard.general.string = contact.value
                        message = "\(contact.name): имя скопировано"
                    }
                }
            }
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
            contacts = [("VK", response.vkPage), ("Telegram", response.tgPage),
                        ("Discord", response.discordPage), ("TikTok", response.ttPage)]
                .compactMap { name, value in
                    guard let value = value?.trimmingCharacters(in: .whitespacesAndNewlines), !value.isEmpty else { return nil }
                    return (name, value)
                }
            if contacts.isEmpty { message = "Пользователь не указал публичные контакты." }
            else { showsContacts = true }
        } catch {
            if !ProfileRequestFailure.isCancellation(error) { message = Paginator<Profile>.message(for: error) }
        }
    }
}
