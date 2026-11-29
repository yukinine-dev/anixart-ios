import SwiftUI
import AnixartKit

/// The original record inside a repost, as Android shows it: no frame, a forward arrow
/// beside the original author and date, then its beginning. The caller makes the whole
/// block a link to it.
@MainActor
struct RepostedArticleCard: View {
    @Environment(AppEnvironment.self) private var env
    let articleID: Int
    /// What the repost carried; the server sometimes sends only the number.
    var preloaded: Article?
    let viewer: ProfileViewerKey?
    @State private var loaded: Article?
    @State private var failed = false

    private var article: Article? {
        if let preloaded, preloaded.isDeleted == true || preloaded.payload?.blocks?.isEmpty == false { return preloaded }
        return loaded ?? preloaded
    }

    var body: some View {
        VStack(alignment: .leading, spacing: 12) {
            if let article, article.isDeleted != true {
                header(article)
                let blocks = article.payload?.blocks ?? []
                ForEach(Array(blocks.prefix(3).enumerated()), id: \.offset) { _, block in
                    ProfileArticleBlockView(block: block, articleID: article.id)
                        .lineLimit(6)
                }
                if blocks.count > 3 {
                    Text("Показать ещё").font(.ax(.subheadline, .medium))
                }
            } else if let article, article.isDeleted == true {
                header(article)
                Text("Запись удалена").font(.ax(.subheadline)).italic().foregroundStyle(.secondary)
            } else if failed {
                Text("Не удалось загрузить исходную запись. Нажмите, чтобы открыть её.")
                    .font(.ax(.subheadline)).foregroundStyle(.secondary)
            } else {
                ProgressView().frame(maxWidth: .infinity)
            }
        }
        // The pictures and inline links must not take the tap from the card.
        .allowsHitTesting(false)
        .frame(maxWidth: .infinity, alignment: .leading)
        .contentShape(Rectangle())
        .task(id: articleID) { await load() }
    }

    private func header(_ article: Article) -> some View {
        HStack(spacing: 10) {
            Image(systemName: "arrowshape.turn.up.right").font(.ax(.subheadline)).foregroundStyle(.secondary)
                .padding(.leading, 6)
                .accessibilityLabel("Репост записи")
            Avatar(url: AnixartURL.image(article.channel?.avatar ?? article.author?.avatar), size: 28)
            Text(article.channel?.title ?? article.author?.login ?? "Запись")
                .font(.ax(.subheadline, .semibold)).lineLimit(1)
            CommentAuthorBadge(url: article.channel?.badgeUrl, type: article.channel?.badgeType,
                               name: article.channel?.badgeName)
            Text(ProfileDate.dateTime(article.creationDate)).font(.ax(.caption)).foregroundStyle(.secondary).lineLimit(1)
        }
    }

    private func load() async {
        guard article?.isDeleted != true, article?.payload?.blocks?.isEmpty != false,
              let viewer, viewer == env.session.viewerKey else { return }
        do {
            let response = try await env.session.sendViewerRequest(ArticleEndpoints.article(id: articleID), for: viewer)
            if response.article?.id == articleID { loaded = response.article } else { failed = true }
        } catch {
            if !ProfileRequestFailure.isCancellation(error) { failed = true }
        }
    }
}
