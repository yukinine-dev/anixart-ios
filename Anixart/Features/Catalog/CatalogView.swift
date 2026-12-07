import SwiftUI
import AnixartKit

@MainActor
struct CatalogView: View {
    @Environment(AppEnvironment.self) private var env
    @Environment(\.scenePhase) private var scenePhase
    @State private var model: CatalogViewModel?
    @State private var isShowingFilter = false

    private let columns = [GridItem(.adaptive(minimum: Theme.Poster.gridWidth), spacing: Theme.Spacing.row)]

    var body: some View {
        NavigationStack {
            Group {
                if let model, model.hasCurrentViewer {
                    content(model)
                } else {
                    LoadingSpinner()
                }
            }
            .navigationTitle("Каталог")
            .searchable(
                text: Binding(
                    get: { model?.query ?? "" },
                    set: { model?.query = $0 }
                ),
                placement: .navigationBarDrawer(displayMode: .always),
                prompt: "Название аниме"
            )
            .toolbar {
                ToolbarItem(placement: .topBarTrailing) {
                    if let model { ReleaseSearchScopeMenu(model: model) }
                }
                ToolbarItem(placement: .topBarTrailing) {
                    if let model { ReleaseSearchInputButton(model: model) }
                }
                ToolbarItem(placement: .topBarTrailing) {
                    Button {
                        isShowingFilter = true
                    } label: {
                        Image(systemName: (model?.activeFilterCount ?? 0) > 0
                              ? "line.3.horizontal.decrease.circle.fill"
                              : "line.3.horizontal.decrease.circle")
                    }
                    .accessibilityLabel("Полный фильтр")
                    .disabled(model?.hasCurrentViewer != true)
                }
            }
            .popupSheet(isPresented: $isShowingFilter) {
                if let model {
                    FilterSheet(
                        current: model.filter,
                        onApply: { model.apply(filter: $0) },
                        onReset: { model.resetFilter() }
                    )
                }
            }
            .popupSheet(isPresented: voiceSearchPresentationBinding(model)) {
                if let input = model?.voiceInput {
                    VoiceSearchSheet(model: input, onCancel: { model?.closeVoiceSearch(ifCurrent: input) },
                                     onRetry: { model?.retryVoiceSearch(ifCurrent: input) })
                }
            }
            .task(id: env.session.viewerKey) {
                if model?.viewer != env.session.viewerKey {
                    model?.setVoiceSearchActive(false)
                    model = CatalogViewModel(session: env.session, filter: model?.filter ?? FilterRequest(),
                                             query: model?.query ?? "", searchScope: model?.searchScope ?? .all)
                    isShowingFilter = false
                }
                model?.setVoiceSearchActive(scenePhase == .active)
            }
            .onAppear { model?.setVoiceSearchActive(scenePhase == .active) }
            .onDisappear { model?.setVoiceSearchActive(false) }
            .onChange(of: scenePhase) { _, phase in model?.setVoiceSearchActive(phase == .active) }
            // Re-runs (and cancels the previous run) on every keystroke; the debounce
            // lives in `search()`.
            .task(id: model?.searchKey) {
                await model?.search()
            }
        }
    }

    @ViewBuilder
    private func content(_ model: CatalogViewModel) -> some View {
        if model.isShowingSearch {
            ReleaseSearchResultsView(model: model)
        } else {
            ScrollView {
                LazyVGrid(columns: columns, alignment: .leading, spacing: Theme.Spacing.section) {
                    PaginatedContent(
                        paginator: model.browse,
                        emptyTitle: "Ничего не найдено",
                        emptyMessage: "Попробуйте изменить фильтры"
                    ) { release in
                        NavigationLink {
                            ReleaseDetailView(releaseID: release.id, preloaded: release, viewer: model.viewer)
                        } label: {
                            ReleaseCard(release: release)
                        }
                        .buttonStyle(.plain)
                    }
                }
                .padding()
            }
            .pullToRefresh { await model.browse.reload() }
            .task(id: ObjectIdentifier(model.browse)) { await model.browse.loadFirstPageIfNeeded() }
        }
    }
}

/// Everything in one franchise, from `related/{relatedId}/{page}`.
@MainActor
struct RelatedReleasesView: View {
    @Environment(AppEnvironment.self) private var env
    let related: Related
    let context: RelatedReleasesContext
    @State private var viewer: ProfileViewerKey?
    @State private var paginator: Paginator<Release>?
    @State private var opened: Release?
    @State private var actionTarget: Release?

    init(related: Related, viewer: ProfileViewerKey? = nil, context: RelatedReleasesContext = .franchise) {
        self.related = related
        self.context = context
        _viewer = State(initialValue: viewer)
    }

    var body: some View {
        List {
            ProfileViewerNotice(viewer: viewer)
            if viewer == env.session.viewerKey, let paginator {
                if context.showsFranchiseHeader {
                    RelatedFranchiseHeader(related: related)
                        .listRowSeparator(.hidden)
                        .listRowBackground(Color.clear)
                }
                PaginatedContent(paginator: paginator, emptyTitle: "Нет связанных релизов") { release in
                    ReleaseListRow(release: release, style: .plain, showsSeasonAndCategory: true) { actionTarget = release }
                        .onTapGesture { opened = release }
                        .listRowSeparator(.hidden)
                        .listRowBackground(FranchiseConnectionLine(
                            visible: context.showsFranchiseHeader,
                            first: paginator.items.first?.id == release.id,
                            last: paginator.items.last?.id == release.id && !paginator.hasMore
                        ))
                        .listRowInsets(EdgeInsets(top: 16, leading: 16, bottom: 16, trailing: 12))
                }
            }
        }
        .listStyle(.plain)
        .navigationTitle(context.title(for: related))
        .navigationBarTitleDisplayMode(.inline)
        .toolbar(.visible, for: .navigationBar)
        .pullToRefresh { await paginator?.reload() }
        .navigationDestination(item: $opened) { release in
            ReleaseDetailView(releaseID: release.id, preloaded: release, viewer: viewer)
        }
        .popupSheet(item: $actionTarget) { release in
            if let viewer { ReleaseQuickActionsSheet(release: release, viewer: viewer) }
        }
        .task {
            if viewer == nil { viewer = env.session.viewerKey }
            guard let viewer, viewer == env.session.viewerKey else { return }
            if paginator == nil {
                paginator = BrowsingPaginators.related(relatedID: related.id, viewer: viewer, session: env.session)
            }
            await paginator?.loadFirstPageIfNeeded()
        }
        .onChange(of: env.session.viewerKey) { _, current in
            if viewer != current { paginator = nil; opened = nil; actionTarget = nil }
        }
    }
}

enum RelatedReleasesContext: Equatable {
    case franchise
    case release(Int)

    var showsFranchiseHeader: Bool { self == .franchise }
    func title(for related: Related) -> String {
        showsFranchiseHeader ? related.displayName : "Связанные релизы"
    }
}
