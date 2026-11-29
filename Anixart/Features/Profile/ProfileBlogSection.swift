import SwiftUI
import UIKit
import AnixartKit

@MainActor
struct ProfileBlogSection: View {
    @Environment(AppEnvironment.self) private var env
    let profile: Profile
    let channel: Channel?
    let viewer: ProfileViewerKey?
    let errorMessage: String?
    var retry: () async -> Void
    /// Grows on every pull to refresh, so the records are read again.
    var refreshID = 0
    @State private var articles: Paginator<Article>?
    /// The same votes, reposts and record menu the feed has.
    @State private var actions: FeedActionsModel?
    @State private var showsEditor = false
    /// Grows when «Написать» in the top bar is tapped.
    var writeRequest = 0
    var onButtonVisibility: ((Bool) -> Void)?
    @State private var showsUpgradeDialog = false

    private var ownsProfile: Bool { viewer == env.session.viewerKey && viewer?.account?.profileID == profile.id }

    private func write() {
        let minimum = ProfileCapabilities.minimumBlogReputation(toggles: env.session.toggles)
        if ProfileBlogEntryPolicy.requiresUpgrade(profile: profile, channel: channel, minimum: minimum) { showsUpgradeDialog = true }
        else if viewer?.account != nil { showsEditor = true }
    }

    var body: some View {
        VStack(alignment: .leading, spacing: 20) {
            if let channel, channel.isDeleted != true, let articles, let actions {
                PaginatedContent(paginator: articles, emptyTitle: "Записей пока нет") { article in
                    FeedArticleRow(source: Self.attaching(channel, to: article), actions: actions, isCard: true)
                }
            }
            if let errorMessage {
                StatusMessageView(title: "Не удалось загрузить блог", message: errorMessage, retry: retry)
            }
            if ownsProfile {
                // As on Android: a note while there are no records, and «Написать».
                if errorMessage == nil, channel == nil || channel?.isDeleted == true || articles?.isEmpty == true {
                    Text("Здесь появятся ваши записи")
                        .font(.ax(.body)).foregroundStyle(.secondary)
                        .frame(maxWidth: .infinity).padding(.vertical, 28)
                }
                Button { write() } label: {
                    Label("Написать", systemImage: "pencil")
                        .font(.ax(.headline)).foregroundStyle(.primary)
                        .padding(.horizontal, 28).padding(.vertical, 18)
                        .background(Theme.accent.opacity(0.28), in: RoundedRectangle(cornerRadius: 22, style: .continuous))
                }
                .buttonStyle(.plain)
                .frame(maxWidth: .infinity, alignment: .trailing)
                .padding(.horizontal)
                .background { ScreenVisibilityProbe { onButtonVisibility?($0) } }
            }
        }
        .padding(.top, 24)
        .onChange(of: writeRequest) { _, _ in write() }
        .task(id: channel?.id) {
            articles = nil
            guard let channel, channel.isDeleted != true, let viewer, viewer == env.session.viewerKey else { return }
            if actions?.viewer != viewer { actions = FeedActionsModel(session: env.session) }
            let session = env.session
            let list = Paginator<Article> { page in
                try await session.sendViewerRequest(ChannelEndpoints.articles(channelID: channel.id, page: page), for: viewer)
            }
            articles = list
            await list.loadFirstPageIfNeeded()
        }
        .navigationDestination(for: FeedRouteContext.self) { context in
            if let actions { FeedDestinationView(context: context, actions: actions) }
        }
        .onChange(of: refreshID) { _, _ in
            if viewer == env.session.viewerKey { Task { await articles?.reload() } }
        }
        .onChange(of: env.session.profileRevision) { _, _ in
            if viewer == env.session.viewerKey { Task { await articles?.reload() } }
        }
        .onChange(of: env.session.viewerKey) { _, current in
            if viewer != current { articles = nil; actions = nil; showsEditor = false; showsUpgradeDialog = false }
        }
        .fullScreenCover(isPresented: $showsUpgradeDialog) {
            ProfileBlogUpgradeDialog(score: profile.ratingScore ?? 0,
                                     minimum: ProfileCapabilities.minimumBlogReputation(toggles: env.session.toggles))
        }
        .popupSheet(isPresented: $showsEditor) {
            // Opening the editor creates nothing; a blog appears only on publishing.
            if let account = viewer?.account {
                ArticleEditorView(channelID: channel?.isDeleted == true ? nil : channel?.id, account: account) {
                    await retry()
                    await articles?.reload()
                }
            }
        }
    }

    /// The blog list may leave the channel out of each record; the header needs it.
    private static func attaching(_ channel: Channel, to article: Article) -> Article {
        guard article.channel == nil else { return article }
        var result = article
        result.channel = channel
        return result
    }
}

/// Tells whether the view it sits behind is on screen, between the top bar and the
/// bottom one.
struct ScreenVisibilityProbe: View {
    let report: (Bool) -> Void

    var body: some View {
        GeometryReader { geometry in
            let frame = geometry.frame(in: .global)
            let shown = frame.maxY > 110 && frame.minY < UIScreen.main.bounds.height - 90
            Color.clear
                .onAppear { report(shown) }
                .onChange(of: shown) { _, value in report(value) }
        }
    }
}
