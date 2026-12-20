import SwiftUI
import AnixartKit

/// Search inside the open bookmark section, as the Android search button does:
/// «Поиск в «Избранное»».
@MainActor
struct BookmarkSearchView: View {
    @Environment(AppEnvironment.self) private var env
    let kind: BookmarkReleaseList.Kind
    let sectionTitle: String

    @State private var query = ""
    @State private var results: Paginator<Release>?
    @State private var resultsKey: Key?
    @State private var opened: Release?
    @State private var isSearching = true

    private struct Key: Equatable {
        let query: String
        let viewer: ProfileViewerKey
    }

    private var key: Key {
        Key(query: query.trimmingCharacters(in: .whitespacesAndNewlines), viewer: env.session.viewerKey)
    }

    var body: some View {
        List {
            if let results, resultsKey == key {
                PaginatedContent(paginator: results, emptyTitle: "Ничего не найдено") { release in
                    ReleaseListRow(release: release, style: .plain)
                        .contentShape(Rectangle())
                        .onTapGesture { opened = release }
                        .listRowSeparator(.hidden)
                        .listRowBackground(Color.clear)
                        .listRowInsets(EdgeInsets(top: 16, leading: 16, bottom: 16, trailing: 12))
                }
            }
        }
        .listStyle(.plain)
        .navigationTitle("Поиск")
        .navigationBarTitleDisplayMode(.inline)
        .toolbar(.visible, for: .navigationBar)
        .searchable(text: $query, isPresented: $isSearching,
                    placement: .navigationBarDrawer(displayMode: .always),
                    prompt: "Поиск в «\(sectionTitle)»")
        .navigationDestination(item: $opened) { release in
            ReleaseDetailView(releaseID: release.id, preloaded: release, viewer: env.session.viewerKey)
        }
        .task(id: key) { await search(key) }
    }

    private func search(_ key: Key) async {
        guard !key.query.isEmpty else { results = nil; resultsKey = nil; return }
        if resultsKey == key { return }
        // Let typing settle before asking the server.
        try? await Task.sleep(for: .milliseconds(350))
        guard !Task.isCancelled, key == self.key else { return }
        let session = env.session
        let kind = kind
        let paginator = Paginator<Release> { page in
            let endpoint: Endpoint<PageableResponse<Release>>
            switch kind {
            case .favorites: endpoint = CatalogEndpoints.searchFavorites(key.query, page: page)
            case .history: endpoint = CatalogEndpoints.searchHistory(key.query, page: page)
            case .list(let status): endpoint = CatalogEndpoints.searchList(key.query, status: status, page: page)
            }
            return try await session.sendViewerRequest(endpoint, for: key.viewer)
        }
        results = paginator
        resultsKey = key
        await paginator.loadFirstPageIfNeeded()
    }
}
