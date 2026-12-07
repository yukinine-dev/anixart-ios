import SwiftUI
import UIKit
import AnixartKit

/// The original feed renders full-width post blocks, not release cards. Header,
/// media, comments and votes are separate controls so a nested button cannot be
/// swallowed by a surrounding NavigationLink.
@MainActor
struct FeedArticleRow: View {
    @Environment(AppEnvironment.self) private var env
    let source: Article
    let actions: FeedActionsModel
    var showsAbsoluteDate = false
    /// On a profile each record is a rounded card of its own.
    var isCard = false
    @State private var confirmsHide = false
    @State private var showsPopularComment = false
    @State private var gallery: ProfileGalleryPresentation?
    @State private var report: ProfileReportPresentation?
    /// Previewed blocks whose text really is cut off, as measured on screen.
    @State private var cutBlocks: Set<Int> = []

    private var article: Article { actions.article(source) }
    private var blocks: [ArticleBlock] { article.payload?.blocks ?? [] }

    var body: some View {
        VStack(alignment: .leading, spacing: 16) {
            header.padding(.horizontal, 16)
            if article.isDeleted == true {
                Text("Запись удалена").font(.ax(.subheadline)).foregroundStyle(.secondary).padding(.horizontal, 16)
            } else {
                ForEach(Array(blocks.prefix(3).enumerated()), id: \.offset) { offset, block in
                    previewBlock(block, at: offset)
                    // «Показать ещё» belongs under the text that was cut, above any picture.
                    if offset == cutBlocks.min() { showMore }
                }
                if let repost = article.repostArticle, let originalID = repost.id, originalID != article.id {
                    NavigationLink(value: FeedRouteContext(route: repost.value.map(FeedRoute.article) ?? .articleID(originalID), viewer: actions.viewer)) {
                        RepostedArticleCard(articleID: originalID, preloaded: repost.value, viewer: actions.viewer)
                    }.buttonStyle(.plain).padding(.horizontal, 16)
                }
                if blocks.count > 3, cutBlocks.isEmpty { showMore }
                if article.isSigned == true, let author = article.author {
                    NavigationLink(value: FeedRouteContext(route: .profile(author.id), viewer: actions.viewer)) {
                        Text("Автор: \(author.login ?? "Пользователь")")
                            .font(.ax(.subheadline)).foregroundStyle(.secondary)
                            .frame(maxWidth: .infinity, alignment: .leading).contentShape(Rectangle())
                    }.buttonStyle(.plain).padding(.horizontal, 16)
                }
                footer.padding(.horizontal, 16)
                    .background {
                        ScreenVisibilityProbe { shown in
                            // The best comment slides in a moment after the record is reached.
                            guard shown, !showsPopularComment else { return }
                            withAnimation(.easeOut(duration: 0.45).delay(0.6)) { showsPopularComment = true }
                        }
                    }
                if showsPopularComment, let comment = article.popularComment, let message = comment.message, !message.isEmpty {
                    popularComment(comment, message: message).padding(.horizontal, 16)
                        .transition(.opacity.combined(with: .move(edge: .top)))
                }
                if actions.articleRefreshNeeded.contains(article.id) {
                    Button("Повторить обновление записи") { Task { await actions.refreshArticle(id: article.id) } }
                        .font(.ax(.caption)).padding(.horizontal, 16)
                        .disabled(actions.pendingArticles.contains(article.id))
                }
            }
        }
        .padding(.vertical, 16)
        // Every record is a rounded card of its own.
        .background(Color.primary.opacity(0.08), in: RoundedRectangle(cornerRadius: 24, style: .continuous))
        .clipShape(RoundedRectangle(cornerRadius: 24, style: .continuous))
        .padding(.horizontal, 8)
        .padding(.bottom, isCard ? 0 : 8)
        .confirmationDialog("Скрыть запись?", isPresented: $confirmsHide, titleVisibility: .visible) {
            Button("Скрыть запись", role: .destructive) { Task { _ = await actions.hideArticle(article) } }
            Button("Отмена", role: .cancel) { }
        } message: { Text("Запись перестанет отображаться в ленте, а также в поиске. Вы уверены, что хотите скрыть запись?") }
        .popupSheet(item: $report) { ProfileReportView(target: $0) }
        .fullScreenCover(item: $gallery) { ProfileImageGalleryView(urls: $0.urls, initialIndex: $0.initialIndex) }
        .onChange(of: env.session.viewerKey) { _, current in if actions.viewer != current { confirmsHide = false; gallery = nil } }
    }

    private var showMore: some View {
        NavigationLink(value: FeedRouteContext(route: .article(article), viewer: actions.viewer)) {
            Text("Показать ещё").font(.ax(.body)).foregroundStyle(.secondary)
                .frame(maxWidth: .infinity, alignment: .leading)
                .padding(.vertical, 2).contentShape(Rectangle())
        }
        .buttonStyle(.plain)
        .padding(.horizontal, 16)
    }

    /// A text block opens the record when tapped; pictures keep their own tap.
    @ViewBuilder
    private func previewBlock(_ block: ArticleBlock, at offset: Int) -> some View {
        let content = ProfileArticleBlockView(block: block, articleID: article.id, onOpenMedia: { index in
            let preceding = ProfileArticleMedia.urls(in: Array(blocks.prefix(offset))).count
            gallery = ProfileGalleryPresentation(urls: ProfileArticleMedia.urls(in: blocks), initialIndex: preceding + index)
        })
        .modifier(RecordBlockPreview(block: block, articleID: article.id) { isCut in
            if isCut { cutBlocks.insert(offset) } else { cutBlocks.remove(offset) }
        })
        if ["paragraph", "header", "quote", "list"].contains(block.type) {
            NavigationLink(value: FeedRouteContext(route: .article(article), viewer: actions.viewer)) {
                content.frame(maxWidth: .infinity, alignment: .leading).contentShape(Rectangle())
            }
            .buttonStyle(.plain)
            .padding(.horizontal, 16)
        } else {
            content.padding(.horizontal, block.type == "media" ? 0 : 16)
        }
    }

    /// The six entries of a record's menu, and no others.
    private var cardMenu: some View {
        Menu {
            NavigationLink(value: FeedRouteContext(route: .voters(article.id), viewer: actions.viewer)) {
                Label("Оценили", systemImage: "hand.thumbsup")
            }
            NavigationLink(value: FeedRouteContext(route: .reposts(article.id), viewer: actions.viewer)) {
                Label("Репостнули", systemImage: "arrowshape.turn.up.left")
            }
            ShareLink(item: AnixartEnvironment.webBaseURL.appendingPathComponent("article/\(article.id)")) {
                Label("Поделиться", systemImage: "square.and.arrow.up")
            }
            Button { UIPasteboard.general.url = AnixartEnvironment.webBaseURL.appendingPathComponent("article/\(article.id)") } label: {
                Label("Скопировать ссылку", systemImage: "doc.on.doc")
            }
            if article.isDeleted != true, let account = actions.viewer.account {
                Button { confirmsHide = true } label: { Label("Скрыть запись", systemImage: "eye.slash") }
                Button(role: .destructive) {
                    report = ProfileReportPresentation(kind: .article, entityID: article.id,
                                                       title: "Запись из канала \(article.channel?.title ?? "пользователя")",
                                                       account: account)
                } label: { ReportMenuLabel() }
            }
        } label: {
            Image(systemName: "ellipsis").rotationEffect(.degrees(90)).frame(width: 44, height: 44).contentShape(Rectangle())
        }
        .menuOrder(.fixed)
        .foregroundStyle(.primary)
        .accessibilityLabel("Действия с записью")
        .disabled(!actions.hasCurrentViewer)
    }

    private var commentsRoute: FeedRoute {
        .comments(article.id, authorID: article.author?.id ?? article.channel?.blogProfileId)
    }

    private var header: some View {
        HStack(spacing: 12) {
            // Android marks the pinned record of a profile before the avatar.
            if article.isPinned == true, isCard {
                Image(systemName: "pin.fill").font(.ax(.subheadline)).foregroundStyle(.secondary)
                    .rotationEffect(.degrees(45))
                    .accessibilityLabel("Закреплено")
            }
            if let source = article.channel {
                let channel = actions.channel(source)
                NavigationLink(value: FeedRouteContext(route: FeedChannelNavigation.route(for: channel), viewer: actions.viewer)) {
                    HStack(spacing: 12) {
                        Avatar(url: AnixartURL.image(channel.avatar), size: 40)
                        VStack(alignment: .leading, spacing: 4) {
                            HStack(spacing: 4) {
                                Text(channel.title ?? "Канал").font(.ax(.subheadline, .medium)).lineLimit(1)
                                if channel.isVerified == true { VerifiedMark(size: 16) }
                                CommentAuthorBadge(url: channel.badgeUrl, type: channel.badgeType, name: channel.badgeName)
                            }
                            if let timestamp = article.creationDate, timestamp > 0 {
                                let date = Date(timeIntervalSince1970: TimeInterval(timestamp))
                                Text((showsAbsoluteDate ? Format.dateTime(date) : Format.relativeDate(date)) ?? "")
                                    .font(.ax(.caption)).foregroundStyle(.secondary)
                            }
                        }
                    }.foregroundStyle(.primary).contentShape(Rectangle())
                }.buttonStyle(.plain)
                Spacer(minLength: 0)
                if !isCard, channel.isSubscribed != true {
                    FeedSubscribeButton(channel: channel, actions: actions)
                } else if !isCard, actions.blogRequestsSent.contains(channel.id) {
                    Text("Заявка отправлена").font(.ax(.caption)).foregroundStyle(.secondary)
                }
            } else {
                Text("Запись").font(.ax(.headline))
                Spacer()
            }
            cardMenu
        }
    }

    private var footer: some View {
        HStack(spacing: 8) {
            NavigationLink(value: FeedRouteContext(route: commentsRoute, viewer: actions.viewer)) {
                footerPill { Label(Format.count(article.commentCount), systemImage: "bubble.left") }
            }.buttonStyle(.plain)
            NavigationLink(value: FeedRouteContext(route: .reposts(article.id), viewer: actions.viewer)) {
                footerPill { Label(Format.count(article.repostCount), systemImage: "arrowshape.turn.up.left") }
            }.buttonStyle(.plain)
            Spacer(minLength: 0)
            voteButton(-1, symbol: "chevron.down")
            Text(Format.count(article.voteCount)).monospacedDigit()
                .foregroundStyle(Theme.scoreColor(article.voteCount ?? 0))
            voteButton(1, symbol: "chevron.up")
        }.font(.ax(.subheadline)).foregroundStyle(.secondary)
    }

    private func footerPill<Content: View>(@ViewBuilder content: () -> Content) -> some View {
        content()
            .padding(.horizontal, 12).padding(.vertical, 8)
            .background(Color.primary.opacity(0.08), in: Capsule())
            .overlay(Capsule().strokeBorder(Color.primary.opacity(0.12), lineWidth: 1))
    }

    /// The comment the server picked for this record: the avatar and the words.
    private func popularComment(_ comment: PopularComment, message: String) -> some View {
        // A tap anywhere on it opens the record, as on Android.
        NavigationLink(value: FeedRouteContext(route: .article(article), viewer: actions.viewer)) {
            HStack(spacing: 12) {
                Avatar(url: AnixartURL.image(comment.profile?.avatar), size: 32)
                Text(message).font(.ax(.subheadline)).foregroundStyle(.primary).lineLimit(2)
                    .multilineTextAlignment(.leading)
                Spacer(minLength: 0)
            }
            .contentShape(Rectangle())
        }
        .buttonStyle(.plain)
    }

    private func voteButton(_ value: Int, symbol: String) -> some View {
        Button { Task { _ = await actions.vote(article, value: value) } } label: {
            Image(systemName: symbol).foregroundStyle(article.vote == value ? Theme.accent : Color.secondary)
                .frame(width: 44, height: 44).contentShape(Rectangle())
        }.buttonStyle(.plain)
        .accessibilityLabel(value == 1 ? "Нравится" : "Не нравится")
        .disabled(!actions.hasCurrentViewer || actions.pendingArticles.contains(article.id) || actions.articleRefreshNeeded.contains(article.id))
    }

}

/// Cuts a text block of a feed preview to nine lines and reports whether that hid
/// anything: the same block is laid out unlimited behind it and the heights compared.
/// Pictures and embeds are left alone.
private struct RecordBlockPreview: ViewModifier {
    let block: ArticleBlock
    let articleID: Int
    let onChange: (Bool) -> Void

    private var isText: Bool { ["paragraph", "header", "quote", "list"].contains(block.type) }

    func body(content: Content) -> some View {
        if isText {
            content
                .lineLimit(9)
                .background {
                    GeometryReader { geometry in
                        Color.clear.preference(key: RecordBlockHeights.self, value: ["visible": geometry.size.height])
                    }
                }
                .background(alignment: .top) {
                    ProfileArticleBlockView(block: block, articleID: articleID)
                        .lineLimit(nil)
                        .fixedSize(horizontal: false, vertical: true)
                        .background {
                            GeometryReader { geometry in
                                Color.clear.preference(key: RecordBlockHeights.self, value: ["full": geometry.size.height])
                            }
                        }
                        .hidden()
                        .accessibilityHidden(true)
                        .allowsHitTesting(false)
                }
                .onPreferenceChange(RecordBlockHeights.self) { heights in
                    onChange(ReleaseTextTruncation.needsExpansion(fullHeight: heights["full"] ?? 0,
                                                                  visibleHeight: heights["visible"] ?? 0))
                }
        } else {
            content
        }
    }
}

private struct RecordBlockHeights: PreferenceKey {
    static var defaultValue: [String: CGFloat] = [:]
    static func reduce(value: inout [String: CGFloat], nextValue: () -> [String: CGFloat]) {
        value.merge(nextValue(), uniquingKeysWith: { _, new in new })
    }
}

