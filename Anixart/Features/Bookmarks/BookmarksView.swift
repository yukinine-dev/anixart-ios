import SwiftUI
import AnixartKit

/// Bookmarks tab. Tab order and titles follow `BookmarkTabsFragment` in the APK:
/// collections, history, favourites, then the five watch lists.
@MainActor
struct BookmarksView: View {
    var searchRequest = 0
    @Environment(AppEnvironment.self) private var env
    @State private var showsListSearch = false
    @State private var showsReleaseSearch = false
    @State private var tab = BookmarkTab.defaultSelection(storageKey: UserDefaults.standard.string(forKey: DeviceAppearancePreferenceKey.defaultBookmarks))
    @AppStorage(DeviceAppearancePreferenceKey.defaultBookmarks) private var defaultTab = BookmarkTab.favorites.storageKey
    @State private var sort: BookmarkSort = .addedDescending
    @State private var isShowingSettings = false
    @State private var headerHidden = false
    @Environment(\.accessibilityReduceMotion) private var reduceMotion
    @AppStorage(DeviceAppearancePreferenceKey.resourceSaving) private var resourceSaving = false
    @Namespace private var tabIndicator
    @State private var selectionMotion = SelectionMotionIntent<BookmarkTab>()
    private var motion: AppMotionPolicy { AppMotionPolicy(reduceMotion: reduceMotion, resourceSaving: resourceSaving) }

    enum BookmarkTab: Hashable, CaseIterable {
        case collections, history, favorites
        case list(ProfileListStatus)

        static var allCases: [BookmarkTab] {
            [.collections, .history, .favorites] + ProfileListStatus.allCases.map(BookmarkTab.list)
        }

        var title: String {
            switch self {
            case .collections: return "Коллекции"
            case .history: return "История"
            case .favorites: return "Избранное"
            case .list(let status): return status.title
            }
        }

        var storageKey: String {
            switch self {
            case .collections: return "collections"
            case .history: return "history"
            case .favorites: return "favorites"
            case .list(let status): return "list.\(status.rawValue)"
            }
        }

        init?(storageKey: String) {
            guard let tab = Self.allCases.first(where: { $0.storageKey == storageKey }) else { return nil }
            self = tab
        }

        static func defaultSelection(storageKey: String?) -> BookmarkTab {
            storageKey.flatMap { BookmarkTab(storageKey: $0) } ?? .favorites
        }

        /// Only the watch lists and favourites accept a sort order.
        var supportsSorting: Bool {
            switch self {
            case .collections, .history: return false
            case .favorites, .list: return true
            }
        }
    }

    var body: some View {
        NavigationStack {
            VStack(spacing: 0) {
                BrowsingHeader(onSettings: { isShowingSettings = true })
                    .collapsible(headerHidden)
                Group {
                    if env.session.isSignedIn {
                        signedInContent
                    } else {
                        SignInPromptView()
                    }
                }
            }
            .collapsesHeader($headerHidden)
            .marksTabRoot()
            .onChange(of: searchRequest) { _, _ in
                if env.session.isSignedIn, searchKind != nil { showsListSearch = true }
                else { showsReleaseSearch = true }
            }
            .navigationDestination(isPresented: $showsListSearch) {
                if let searchKind { BookmarkSearchView(kind: searchKind, sectionTitle: tab.title) }
            }
            // Collections have no search of their own here yet: releases are searched.
            .navigationDestination(isPresented: $showsReleaseSearch) { HomeSearchView() }
            .navigationTitle("Закладки")
            .toolbar(.hidden, for: .navigationBar)
            .popupSheet(isPresented: $isShowingSettings) { SettingsView() }
            .onChange(of: defaultTab) { _, value in tab = BookmarkTab.defaultSelection(storageKey: value) }
        }
    }

    /// What the search button looks through; nil for the saved collections.
    private var searchKind: BookmarkReleaseList.Kind? {
        switch tab {
        case .collections: return nil
        case .history: return .history
        case .favorites: return .favorites
        case .list(let status): return .list(status)
        }
    }

    private var signedInContent: some View {
        VStack(spacing: 0) {
            HStack(spacing: 0) {
            ScrollViewReader { proxy in
                ScrollView(.horizontal, showsIndicators: false) {
                    HStack(spacing: 4) {
                        ForEach(BookmarkTab.allCases, id: \.self) { candidate in
                            Button { select(candidate) } label: {
                                SelectionLabel(title: candidate.title, isSelected: tab == candidate)
                                    .foregroundStyle(tab == candidate ? Color.primary : Color.secondary)
                                    .padding(.horizontal, 18)
                                    .padding(.vertical, 10)
                                    .background {
                                        SelectionChipBackground(isSelected: tab == candidate, shape: Capsule(),
                                                                color: Theme.accent.opacity(0.3), namespace: tabIndicator)
                                    }
                                    .fixedSize()
                                    .contentShape(Capsule())
                            }
                            .buttonStyle(.plain)
                            .onKeyPress(.return) { select(candidate, fromKeyboard: true); return .handled }
                            .onKeyPress(.space) { select(candidate, fromKeyboard: true); return .handled }
                            .id(candidate)
                            .accessibilityAddTraits(tab == candidate ? [.isSelected] : [])
                        }
                    }
                    // The same room around the chips as in the strips of Главная and
                    // Лента; the trailing part keeps the last chip off the rounded end.
                    .padding(.leading, 2)
                    .padding(.trailing, 22)
                    .padding(.vertical, 4)
                }
                .clipShape(Capsule())
                .onAppear { proxy.scrollTo(tab, anchor: .center) }
                .onChange(of: tab) { _, selected in
                    guard selected == tab else { return }
                    motion.perform(animated: selectionMotion.shouldAnimate(selected)) { proxy.scrollTo(selected, anchor: .center) }
                    selectionMotion.complete(selected)
                }
            }
            }
            .floatingStrip()
            ContinueWatchingCard()


            Group {
                switch tab {
                case .collections:
                    FavoriteCollectionsList()
                case .history:
                    BookmarkReleaseList(kind: .history, sort: sort)
                case .favorites:
                    BookmarkReleaseList(kind: .favorites, sort: sort, sortSelection: $sort)
                case .list(let status):
                    BookmarkReleaseList(kind: .list(status), sort: sort, sortSelection: $sort)
                }
            }
            .transaction {
                if selectionMotion.shouldAnimate(tab) {
                    $0.animation = nil; $0.disablesAnimations = true
                }
            }
        }
    }

    private func select(_ candidate: BookmarkTab, fromKeyboard: Bool = false) {
        guard tab != candidate else { return }
        selectionMotion.register(candidate, fromKeyboard: fromKeyboard)
        motion.perform(animated: !fromKeyboard) { tab = candidate }
    }
}

/// One paginated release list inside the bookmarks tab.
@MainActor
struct BookmarkReleaseList: View {
    @Environment(AppEnvironment.self) private var env

    enum Kind: Hashable, Sendable {
        case favorites
        case history
        case list(ProfileListStatus)
    }

    let kind: Kind
    let sort: BookmarkSort
    /// When set, the list header offers the sort menu (favourites and watch lists).
    var sortSelection: Binding<BookmarkSort>?

    @State private var model: BookmarkReleaseListModel?
    @State private var opened: Release?
    @State private var actionTarget: Release?

    private var taskID: BookmarkReleaseListKey {
        BookmarkReleaseListKey(kind: kind, sort: sort, viewer: env.session.viewerKey)
    }

    var body: some View {
        List {
            if let model, model.hasCurrentViewer, model.kind == kind, model.sort == sort {
                listHeader(model)
                    .listRowSeparator(.hidden)
                    .listRowBackground(Color.clear)
                    .listRowInsets(EdgeInsets(top: 4, leading: 16, bottom: 4, trailing: 16))
                if let error = model.actionError {
                    Text(error).font(.ax(.subheadline)).foregroundStyle(.red)
                }
                ReleasePaginatedContent(
                    paginator: model.paginator,
                    emptyTitle: emptyTitle,
                    emptyMessage: emptyMessage,
                    onOpen: { opened = $0 },
                    onActions: { actionTarget = $0 },
                    allowsCards: kind != .history
                ) { release in
                    ReleaseListRow(release: release, style: .plain, showsWatchHistory: kind == .history) { actionTarget = release }
                    .onTapGesture { opened = release }
                    .listRowSeparator(.hidden)
                    .listRowBackground(Color.clear)
                    .listRowInsets(EdgeInsets(top: 16, leading: 16, bottom: 16, trailing: 12))
                    .swipeActions(edge: .trailing) {
                        if case .history = kind {
                            Button("Убрать", role: .destructive) {
                                Task { await model.removeFromHistory(releaseID: release.id) }
                            }
                            .disabled(model.removingIDs.contains(release.id))
                        }
                    }
                }
            }
        }
        .listStyle(.plain)
        .refreshable { await model?.reload() }
        .navigationDestination(item: $opened) { release in
            ReleaseDetailView(releaseID: release.id, preloaded: release, viewer: model?.viewer)
        }
        .popupSheet(item: $actionTarget, onDismiss: { Task { await model?.reload() } }) { release in
            if let model { ReleaseQuickActionsSheet(release: release, viewer: model.viewer) }
        }
        .task(id: taskID) {
            if model?.viewer != taskID.viewer || model?.kind != kind || model?.sort != sort {
                model = BookmarkReleaseListModel(kind: kind, sort: sort, session: env.session)
                opened = nil
                actionTarget = nil
            }
            await model?.paginator.loadFirstPageIfNeeded()
        }
        .onChange(of: env.session.viewerKey) { _, _ in opened = nil; actionTarget = nil }
    }

    private func listHeader(_ model: BookmarkReleaseListModel) -> some View {
        ReleaseListHeader(totalCount: model.paginator.totalCount, sort: sortSelection,
                          canShuffle: !model.paginator.items.isEmpty) {
            if let random = model.paginator.items.randomElement() { opened = random }
        }
    }

    private var emptyTitle: String {
        switch kind {
        case .favorites: return "В избранном пусто"
        case .history: return "История пуста"
        case .list(let status): return "В списке «\(status.title)» пусто"
        }
    }

    private var emptyMessage: String? {
        switch kind {
        case .favorites: return "Добавляйте сюда то, к чему захочется вернуться"
        case .history: return "Здесь появится всё, что вы смотрели"
        case .list: return "Добавьте релиз в этот список с его страницы"
        }
    }

}

/// Shown instead of content that needs a session, as the Android guest pages: the
/// sticker, «Еще не с нами?!» and «Авторизация».
@MainActor
struct SignInPromptView: View {
    @Environment(AppEnvironment.self) private var env

    var body: some View {
        ScrollView {
            VStack(spacing: 14) {
                StickerView(name: "sticker_2", size: 220)
                Text("Еще не с нами?!").font(.ax(.title2, .semibold))
                Text("Войдите или создайте профиль, чтобы открыть для себя весь функционал приложения!")
                    .font(.ax(.body)).foregroundStyle(.secondary)
                    .multilineTextAlignment(.center)
                Button { env.session.promptSignIn(direct: true) } label: {
                    Text("Авторизация").font(.ax(.headline)).foregroundStyle(Theme.popupBackground)
                        .padding(.horizontal, 36).frame(minHeight: 48)
                        .background(Color.primary.opacity(0.9), in: Capsule())
                }
                .buttonStyle(.plain)
                .padding(.top, 6)
            }
            .padding(32)
            .frame(maxWidth: .infinity)
            .containerRelativeFrame(.vertical, alignment: .center) { height, _ in height }
        }
    }
}

/// Android groups the eight sort orders into four fields, each with a direction.
enum BookmarkSortField: CaseIterable, Identifiable {
    case added, year, alphabet, rating
    var id: Self { self }

    init(_ sort: BookmarkSort) {
        switch sort {
        case .addedDescending, .addedAscending: self = .added
        case .releaseDateDescending, .releaseDateAscending: self = .year
        case .titleDescending, .titleAscending: self = .alphabet
        case .ratingDescending, .ratingAscending: self = .rating
        }
    }

    var title: String {
        switch self {
        case .added: return "По добавлению"
        case .year: return "По году"
        case .alphabet: return "По алфавиту"
        case .rating: return "По рейтингу"
        }
    }

    var options: [BookmarkSort] {
        switch self {
        case .added: return [.addedDescending, .addedAscending]
        case .year: return [.releaseDateDescending, .releaseDateAscending]
        case .alphabet: return [.titleDescending, .titleAscending]
        case .rating: return [.ratingDescending, .ratingAscending]
        }
    }
}

extension BookmarkSort {
    /// The direction alone, once the field is named by the submenu.
    var directionTitle: String {
        switch self {
        case .addedDescending: return "Сначала новые"
        case .addedAscending: return "Сначала старые"
        case .releaseDateDescending: return "Сначала новые"
        case .releaseDateAscending: return "Сначала старые"
        case .titleDescending: return "А–Я"
        case .titleAscending: return "Я–А"
        case .ratingDescending: return "Сначала высокий"
        case .ratingAscending: return "Сначала низкий"
        }
    }
}
