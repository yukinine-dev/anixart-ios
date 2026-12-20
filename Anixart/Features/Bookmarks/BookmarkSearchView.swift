import SwiftUI
import AnixartKit

/// Searches the selected saved list, including pages that have not been opened.
/// Uses the existing read-only endpoints without inventing a server search API.
@MainActor
struct BookmarkSearchView: View {
    @Environment(AppEnvironment.self) private var env
    let tab: BookmarksView.BookmarkTab
    let sort: BookmarkSort

    var body: some View {
        Group {
            if env.session.isSignedIn {
                results.id(env.session.viewerKey)
            } else {
                SignInPromptView(message: "Войдите, чтобы искать в своих закладках.")
            }
        }
        .navigationTitle("Поиск · \(tab.title)")
        .navigationBarTitleDisplayMode(.inline)
        .toolbar(.visible, for: .navigationBar)
    }

    @ViewBuilder private var results: some View {
        let session = env.session
        let viewer = session.viewerKey
        let selectedTab = tab
        let selectedSort = sort
        switch tab {
        case .collections:
            SavedItemsSearchView(
                paginator: Paginator<ReleaseCollection> { page in
                    try await session.sendViewerRequest(CollectionEndpoints.favorites(page: page), for: viewer)
                },
                matches: { $0.title ?? "" }
            ) { collection in
                NavigationLink { CollectionDetailView(collection: collection, viewer: viewer) } label: { CollectionRow(collection: collection) }
            }
        default:
            SavedItemsSearchView(
                paginator: Paginator<Release>(rawPageSize: 25) { page in
                    let endpoint: Endpoint<PageableResponse<Release>>
                    switch selectedTab {
                    case .favorites: endpoint = BookmarkEndpoints.favorites(page: page, sort: selectedSort)
                    case .history: endpoint = BookmarkEndpoints.history(page: page)
                    case .list(let status): endpoint = BookmarkEndpoints.list(status, page: page, sort: selectedSort)
                    case .collections: preconditionFailure("Collections use their own paginator")
                    }
                    return try await session.sendViewerRequest(endpoint, for: viewer)
                },
                matches: { [$0.titleRu, $0.titleOriginal, $0.titleAlt].compactMap { $0 }.joined(separator: " ") }
            ) { release in
                NavigationLink { ReleaseDetailView(releaseID: release.id, preloaded: release, viewer: viewer) } label: { ReleaseRow(release: release) }
            }
        }
    }
}

@MainActor
private struct SavedItemsSearchView<Item: Identifiable & Codable & Sendable, Row: View>: View {
    @State var paginator: Paginator<Item>
    let matches: (Item) -> String
    @ViewBuilder let row: (Item) -> Row
    @State private var query = ""

    private var normalizedQuery: String { query.trimmingCharacters(in: .whitespacesAndNewlines) }
    private var items: [Item] {
        guard !normalizedQuery.isEmpty else { return [] }
        return paginator.items.filter { matches($0).localizedStandardContains(normalizedQuery) }
    }

    var body: some View {
        List {
            ForEach(items) { row($0) }
            if normalizedQuery.isEmpty {
                Text("Введите название для поиска в выбранном списке").foregroundStyle(.secondary)
            } else if let error = paginator.errorMessage {
                StatusMessageView(title: "Поиск не завершён", message: error, retry: {
                    await paginator.retry()
                    await loadRemainingPages()
                })
            } else if paginator.hasMore || paginator.state == .loading {
                ProgressView("Поиск по страницам списка…")
            } else if items.isEmpty {
                Text("Ничего не найдено").foregroundStyle(.secondary)
            }
        }
        .listStyle(.plain)
        .searchable(text: $query, placement: .navigationBarDrawer(displayMode: .always), prompt: "Название")
        .task {
            await paginator.loadFirstPageIfNeeded()
            await loadRemainingPages()
        }
    }

    private func loadRemainingPages() async {
        while !Task.isCancelled, paginator.hasLoaded, paginator.hasMore, paginator.state == .idle {
            await paginator.loadNextPage()
        }
    }
}
