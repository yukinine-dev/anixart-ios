import SwiftUI
import AnixartKit

/// The Android «Написать» face: a lilac block with a pencil. Its colour was measured there.
struct WriteButtonFace: View {
    var isBusy = false

    var body: some View {
        HStack(spacing: 14) {
            if isBusy {
                ProgressView().tint(.white)
            } else {
                Image(systemName: "pencil").font(.system(size: 18, weight: .semibold))
            }
            Text("Написать").font(.ax(.body, .semibold))
        }
        .foregroundStyle(.white.opacity(0.92))
        .padding(.horizontal, 24).frame(height: 56)
        .background(Color(red: 73 / 255, green: 68 / 255, blue: 88 / 255),
                    in: RoundedRectangle(cornerRadius: 18, style: .continuous))
        .shadow(color: .black.opacity(0.35), radius: 8, y: 3)
    }
}

/// «Написать» of the feed. It reads the viewer's profile and blog only when tapped,
/// then opens the same editor or reputation notice as the own profile does.
@MainActor
struct FeedWriteButton: View {
    @Environment(AppEnvironment.self) private var env
    let viewer: ProfileViewerKey
    let isShown: Bool
    var onPublished: () async -> Void
    @State private var isOpening = false
    @State private var editor: Editor?
    @State private var upgrade: Upgrade?
    @State private var errorMessage: String?

    private struct Editor: Identifiable {
        let id = UUID()
        let channelID: Int?
        let account: ProfileAccountKey
    }

    private struct Upgrade: Identifiable {
        let id = UUID()
        let score: Int
        let minimum: Int
    }

    var body: some View {
        ZStack {
            if isShown {
                Button { Task { await open() } } label: { WriteButtonFace(isBusy: isOpening) }
                    .buttonStyle(.plain)
                    .disabled(isOpening)
                    .transition(.scale.combined(with: .opacity))
                    .accessibilityLabel("Написать запись")
            }
        }
        .padding(.trailing, 16)
        .padding(.bottom, 10)
        .fullScreenCover(item: $upgrade) { ProfileBlogUpgradeDialog(score: $0.score, minimum: $0.minimum) }
        .popupSheet(item: $editor) { target in
            ArticleEditorView(channelID: target.channelID, account: target.account) { await onPublished() }
        }
        .alert("Не удалось открыть редактор", isPresented: Binding(get: { errorMessage != nil },
                                                                 set: { if !$0 { errorMessage = nil } })) {
            Button("Понятно", role: .cancel) { }
        } message: { Text(errorMessage ?? "") }
        .onChange(of: env.session.viewerKey) { _, current in
            if viewer != current { editor = nil; upgrade = nil; errorMessage = nil }
        }
    }

    private func open() async {
        guard !isOpening, let account = viewer.account, env.session.viewerKey == viewer else { return }
        isOpening = true
        defer { isOpening = false }
        let id = account.profileID
        do {
            let own = try await env.session.sendViewerRequest(ProfileEndpoints.profile(id: id), for: viewer)
            guard let profile = own.profile, profile.id == id else {
                throw AnixartError.decoding(message: "Ответ не содержит профиль", path: "profile/\(id)")
            }
            let blog = try await env.session.sendViewerRequest(ChannelEndpoints.blog(profileID: id), for: viewer)
            // Code 2 says there is no blog yet; anything else without a channel is a failed read.
            guard blog.channel != nil || blog.code == 0 || blog.code == 2,
                  blog.channel?.blogProfileId == nil || blog.channel?.blogProfileId == id else {
                throw AnixartError.decoding(message: "Сервер не сообщил, существует ли блог", path: "channel/blog/\(id)")
            }
            guard env.session.viewerKey == viewer else { return }
            let minimum = ProfileCapabilities.minimumBlogReputation(toggles: env.session.toggles)
            if ProfileBlogEntryPolicy.requiresUpgrade(profile: profile, channel: blog.channel, minimum: minimum) {
                upgrade = Upgrade(score: profile.ratingScore ?? 0, minimum: minimum)
            } else {
                editor = Editor(channelID: blog.channel?.isDeleted == true ? nil : blog.channel?.id, account: account)
            }
        } catch {
            guard env.session.viewerKey == viewer, !ProfileRequestFailure.isCancellation(error) else { return }
            errorMessage = Paginator<Release>.message(for: error)
        }
    }
}
