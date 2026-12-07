import SwiftUI
import UIKit
import AnixartKit

/// The ⓘ next to the title: all three titles the release carries.
@MainActor
struct ReleaseTitlesView: View {
    @Environment(\.dismiss) private var dismiss
    let release: Release

    var body: some View {
        NavigationStack {
            List {
                ForEach(release.titleFields) { field in
                    HStack(alignment: .top, spacing: 12) {
                        VStack(alignment: .leading, spacing: 4) {
                            Text(field.label).font(.ax(.caption)).foregroundStyle(.secondary)
                            Text(field.value).font(.ax(.subheadline)).textSelection(.enabled)
                        }
                        Spacer(minLength: 0)
                        Button { UIPasteboard.general.string = field.value } label: {
                            Image(systemName: "doc.on.doc").font(.ax(.body))
                        }
                        .buttonStyle(.plain)
                        .accessibilityLabel("Скопировать: \(field.label)")
                    }
                    .padding(.vertical, 2)
                }
            }
            .navigationTitle("Названия")
            .navigationBarTitleDisplayMode(.inline)
            .toolbar { ToolbarItem(placement: .cancellationAction) { Button("Закрыть") { dismiss() } } }
        }
        .presentationDetents([.medium, .large])
    }
}

/// Public collections that contain this release.
@MainActor
struct ReleaseCollectionsView: View {
    @Environment(AppEnvironment.self) private var env

    let releaseID: Int
    let title: String
    @State private var viewer: ProfileViewerKey?
    @State private var paginator: Paginator<ReleaseCollection>?

    init(releaseID: Int, title: String, viewer: ProfileViewerKey? = nil) {
        self.releaseID = releaseID
        self.title = title
        _viewer = State(initialValue: viewer)
    }

    var body: some View {
        List {
            ProfileViewerNotice(viewer: viewer)
            if viewer == env.session.viewerKey, let paginator {
                PaginatedContent(paginator: paginator, emptyTitle: "Релиза пока нет ни в одной коллекции") { collection in
                    NavigationLink {
                        CollectionDetailView(collection: collection, viewer: viewer)
                    } label: {
                        HStack(spacing: Theme.Spacing.row) {
                            CachedAsyncImage(url: collection.coverURL, maxPixelSize: 120) { image in
                                image.resizable().scaledToFill()
                            } placeholder: {
                                Rectangle().fill(.quaternary)
                            }
                            .frame(width: 72, height: 54)
                            .clipShape(RoundedRectangle(cornerRadius: 8, style: .continuous))
                            VStack(alignment: .leading, spacing: 3) {
                                Text(collection.displayTitle).font(.ax(.headline)).lineLimit(2)
                                if let creator = collection.creator?.login {
                                    Text(creator).font(.ax(.caption)).foregroundStyle(.secondary)
                                }
                            }
                        }
                    }
                }
            }
        }
        .listStyle(.plain)
        .navigationTitle("В коллекциях")
        .navigationBarTitleDisplayMode(.inline)
        .toolbar(.visible, for: .navigationBar)
        .pullToRefresh { await paginator?.reload() }
        .task {
            if viewer == nil { viewer = env.session.viewerKey }
            guard let viewer, viewer == env.session.viewerKey else { return }
            if paginator == nil {
                paginator = BrowsingPaginators.releaseCollections(releaseID: releaseID, viewer: viewer, session: env.session)
            }
            await paginator?.loadFirstPageIfNeeded()
        }
        .onChange(of: env.session.viewerKey) { _, current in
            if viewer != current { paginator = nil }
        }
    }
}

/// "Добавить к себе в коллекцию": pick one of your own collections.
@MainActor
struct AddToCollectionSheet: View {
    @Environment(AppEnvironment.self) private var env
    @Environment(\.dismiss) private var dismiss

    let releaseID: Int
    @State private var viewer: ProfileViewerKey?
    @State private var model: AddToCollectionViewModel?

    init(releaseID: Int, viewer: ProfileViewerKey? = nil) {
        self.releaseID = releaseID
        _viewer = State(initialValue: viewer)
    }

    var body: some View {
        NavigationStack {
            Group {
                if let viewer, viewer != env.session.viewerKey {
                    ProfileViewerNotice(viewer: viewer)
                } else if let model {
                    if !model.isSignedIn {
                        SignInPromptView()
                    } else {
                        List {
                            if let paginator = model.paginator {
                                PaginatedContent(paginator: paginator, emptyTitle: "Коллекций пока нет",
                                                 emptyMessage: "Создайте коллекцию в приложении Anixart, и она появится здесь") { collection in
                                    Button {
                                        Task { await model.toggle(collection) }
                                    } label: {
                                        HStack {
                                            Text(collection.displayTitle)
                                            Spacer()
                                            if model.addingCollectionID == collection.id {
                                                ProgressView()
                                            } else {
                                                Image(systemName: model.memberIDs.contains(collection.id) ? "checkmark.circle.fill" : "circle")
                                                    .foregroundStyle(model.memberIDs.contains(collection.id) ? Theme.accent : .secondary)
                                            }
                                        }
                                    }
                                    .accessibilityAddTraits(model.memberIDs.contains(collection.id) ? [.isSelected] : [])
                                    .disabled(model.isAdding)
                                }
                            }
                        }
                        .listStyle(.plain)
                        .pullToRefresh { if !model.isAdding { await model.paginator?.reload() } }
                    }
                } else {
                    LoadingSpinner()
                }
            }
            .navigationTitle("Моя коллекция")
            .navigationBarTitleDisplayMode(.inline)
            .toolbar {
                ToolbarItem(placement: .cancellationAction) {
                    Button("Закрыть") { dismiss() }
                }
            }
            .task {
                if viewer == nil { viewer = env.session.viewerKey }
                guard let viewer, viewer == env.session.viewerKey else { return }
                if model == nil { model = AddToCollectionViewModel(releaseID: releaseID, viewer: viewer, session: env.session) }
                await model?.loadMembership()
                await model?.paginator?.loadFirstPageIfNeeded()
            }
            .onChange(of: env.session.viewerKey) { _, current in
                if viewer != current { model?.invalidate() }
            }
            .alert("Не удалось добавить релиз", isPresented: Binding(
                get: { model?.errorMessage != nil }, set: { if !$0 { model?.dismissError() } }
            )) {
                Button("Понятно", role: .cancel) { model?.dismissError() }
            } message: {
                Text(model?.errorMessage ?? "")
            }
        }
    }
}

/// Trailers and previews, behind "Видео → Показать все".
@MainActor
struct ReleaseVideosView: View {
    @Environment(AppEnvironment.self) private var env
    @Environment(\.scenePhase) private var scenePhase

    let release: Release
    let categoryID: Int?
    let categoryTitle: String?

    @State private var viewer: ProfileViewerKey?
    @State private var model: ReleaseVideosViewModel?
    @State private var overview: ReleaseVideoOverviewModel?
    @State private var playing: ReleaseVideo?
    @State private var informationVideo: ReleaseVideo?

    init(release: Release, categoryID: Int? = nil, categoryTitle: String? = nil, viewer: ProfileViewerKey? = nil) {
        self.release = release
        self.categoryID = categoryID
        self.categoryTitle = categoryTitle
        _viewer = State(initialValue: viewer)
    }

    var body: some View {
        List {
            ProfileViewerNotice(viewer: viewer)
            if viewer == env.session.viewerKey {
                if let overview {
                    ReleaseVideoOverviewContent(model: overview, onPlay: play, onInfo: showInfo)
                } else if let model {
                    PaginatedContent(paginator: model.paginator, emptyTitle: "Видео пока нет") { video in
                        ReleaseVideoListEntry(video: video, releaseTitle: release.displayTitle,
                                              onPlay: { play(video) }, onInfo: { showInfo(video) })
                    }
                } else { LoadingSpinner().frame(maxWidth: .infinity).padding() }
            }
        }
        .listStyle(.plain)
        .navigationTitle(categoryTitle ?? "Видео")
        .navigationBarTitleDisplayMode(.inline)
        .toolbar(.visible, for: .navigationBar)
        .pullToRefresh {
            if let overview { await overview.reload() }
            else { await model?.paginator.reload() }
        }
        .fullScreenCover(item: $playing) { video in
            if viewer == env.session.viewerKey, let url = video.playbackURL {
                WebPlayerSheet(url: url, title: video.title ?? "Видео")
            }
        }
        .popupSheet(item: $informationVideo) { video in
            NavigationStack {
                ProfileVideoDetailView(video: video, viewer: viewer)
                    .toolbar { ToolbarItem(placement: .cancellationAction) { Button("Закрыть") { informationVideo = nil } } }
            }
        }
        .task {
            if viewer == nil { viewer = env.session.viewerKey }
            guard let viewer, viewer == env.session.viewerKey else { return }
            if categoryID == nil {
                if overview == nil { overview = ReleaseVideoOverviewModel(releaseID: release.id, viewer: viewer, session: env.session) }
                await overview?.loadIfNeeded()
            } else {
                if model == nil {
                    model = ReleaseVideosViewModel(releaseID: release.id, categoryID: categoryID, viewer: viewer, session: env.session)
                }
                await model?.paginator.loadFirstPageIfNeeded()
            }
        }
        .onDisappear { overview?.cancelLoads() }
        .onChange(of: env.session.viewerKey) { _, current in
            if viewer != current { overview?.invalidate(); overview = nil; model = nil; playing = nil; informationVideo = nil }
        }
        .onChange(of: scenePhase) { _, phase in
            if phase != .active { playing = nil; informationVideo = nil }
        }
    }

    private func play(_ video: ReleaseVideo) {
        guard viewer == env.session.viewerKey, scenePhase == .active, video.playbackURL != nil else { return }
        playing = video
    }

    private func showInfo(_ video: ReleaseVideo) {
        guard viewer == env.session.viewerKey, scenePhase == .active else { return }
        informationVideo = video
    }
}

/// "Онлайн просмотр": the official streaming services Anixart knows about.
@MainActor
struct StreamingPlatformsView: View {
    @Environment(AppEnvironment.self) private var env
    @Environment(\.openURL) private var openURL

    let release: Release
    /// Shown on the way to watching: adds the step on to the other sources.
    let offersOtherSources: Bool

    @State private var viewer: ProfileViewerKey?
    @State private var resource = ProfileResource<PageableResponse<ReleaseStreamingPlatform>>()
    @State private var asksToRemember = false
    @State private var showsOtherSources = false

    init(release: Release, viewer: ProfileViewerKey? = nil, offersOtherSources: Bool = false) {
        self.release = release
        self.offersOtherSources = offersOtherSources
        _viewer = State(initialValue: viewer)
    }

    var body: some View {
        ScrollView {
            VStack(alignment: .leading, spacing: Theme.Spacing.row) {
                ProfileViewerNotice(viewer: viewer)
                if viewer == env.session.viewerKey {
                    Text("Результаты поиска")
                        .font(.ax(.title3))
                        .foregroundStyle(.secondary)
                        .padding(.horizontal)
                        .padding(.top, Theme.Spacing.row)

                    if resource.value != nil, let error = resource.errorMessage {
                        StatusMessageView(title: "Не удалось обновить сервисы", message: error,
                                          systemImage: "wifi.exclamationmark", retry: load)
                    }
                    if resource.value == nil {
                        ProfileResourceState(resource: resource, title: "Не удалось загрузить сервисы", retry: load)
                    } else if let page = resource.value, !page.items.isEmpty {
                        ForEach(page.items) { platform in
                            Button {
                                if let url = platform.destinationURL { openURL(url) }
                            } label: {
                                HStack {
                                    VStack(alignment: .leading, spacing: 3) {
                                        Text(platform.name ?? "Сервис")
                                            .font(.ax(.title3, .medium))
                                            .foregroundStyle(.primary)
                                        Text("Официальный источник")
                                            .font(.ax(.subheadline))
                                            .foregroundStyle(.secondary)
                                    }
                                    Spacer()
                                    Image(systemName: "chevron.right").foregroundStyle(.secondary)
                                }
                                .padding(16)
                                .background(Color.primary.opacity(0.08), in: RoundedRectangle(cornerRadius: 14, style: .continuous))
                                .padding(.horizontal)
                            }
                            .buttonStyle(.plain)
                            .disabled(platform.destinationURL == nil)
                            .accessibilityHint(platform.destinationURL == nil ? "Ссылка на сервис недоступна" : "")
                        }
                    } else {
                        Text("К сожалению, не удалось найти официальные проверенные стриминговые сервисы")
                            .font(.ax(.title3))
                            .foregroundStyle(.secondary)
                            .fixedSize(horizontal: false, vertical: true)
                            .padding(.horizontal)
                    }
                }
            }
        }
        .navigationTitle("Онлайн просмотр")
        .navigationBarTitleDisplayMode(.inline)
        .toolbar(.visible, for: .navigationBar)
        .pullToRefresh { await load() }
        .safeAreaInset(edge: .bottom) {
            if offersOtherSources, viewer == env.session.viewerKey {
                Button { asksToRemember = true } label: {
                    Text("Искать другие варианты")
                        .font(.ax(.headline))
                        .frame(maxWidth: .infinity)
                        .padding(.vertical, 16)
                        // Drawn like «Смотреть»: system white text vanishes on pale accents.
                        .background(Color.primary.opacity(0.92), in: Capsule())
                        .foregroundStyle(Color(.systemBackground))
                }
                .buttonStyle(.plain)
                .padding()
            }
        }
        .alert("Запомнить?", isPresented: $asksToRemember) {
            Button("Да") {
                UserDefaults.standard.set(true, forKey: PlaybackPreferenceKey.prefersUnofficialSources)
                showsOtherSources = true
            }
            Button("Нет", role: .cancel) { showsOtherSources = true }
        } message: {
            Text("Желаете запомнить выбор? По умолчанию вы всегда будете переходить к вариантам из непроверенных источников. Изменить выбор можно в настройках.")
        }
        .navigationDestination(isPresented: $showsOtherSources) {
            EpisodePickerView(release: release, viewer: viewer)
        }
        .task {
            if viewer == nil { viewer = env.session.viewerKey }
            await load()
        }
        .onChange(of: env.session.viewerKey) { _, current in
            if viewer != current { resource.reset() }
        }
    }

    private func load() async {
        guard let viewer, viewer == env.session.viewerKey else { return }
        await resource.load { try await env.session.sendViewerRequest(ReleaseEndpoints.streamingPlatforms(releaseID: release.id), for: viewer) }
    }
}

/// Full-screen web view for a trailer, which is always a hosting's player page.
@MainActor
struct WebPlayerSheet: View {
    @Environment(\.dismiss) private var dismiss

    let url: URL
    let title: String

    var body: some View {
        TrailerPlayerView(url: url)
            .accessibilityLabel(title)
            .frame(maxWidth: .infinity, maxHeight: .infinity)
            .overlay(alignment: .bottom) {
                VStack(spacing: 14) {
                    Text(title).font(.ax(.headline)).foregroundStyle(.white).multilineTextAlignment(.center).lineLimit(2)
                    if let watch = TrailerPage.watchURL(url) {
                        Link(destination: watch) {
                            Label("Открыть в YouTube", systemImage: "arrow.up.forward.app")
                                .font(.ax(.subheadline, .semibold)).foregroundStyle(.black)
                                .padding(.horizontal, 18).padding(.vertical, 11)
                                .background(Color(white: 0.88), in: Capsule())
                        }
                    }
                }
                .padding(.horizontal, 20).padding(.bottom, 28)
            }
            .background(.black)
            .overlay(alignment: .topLeading) {
                Button {
                    dismiss()
                } label: {
                    Image(systemName: "xmark")
                        .font(.ax(.headline))
                        .foregroundStyle(.white)
                        .padding(12)
                        .background(.black.opacity(0.5), in: Circle())
                }
                .padding()
            }
    }
}

/// Releases carrying one genre, reached by tapping a genre on the release page.
@MainActor
struct GenreReleasesView: View {
    @Environment(AppEnvironment.self) private var env

    let genres: [String]
    @State private var viewer: ProfileViewerKey?
    @State private var paginator: Paginator<Release>?
    /// Android shows the genre typed into the search field while the results are the genre
    /// filter's, so the field starts as the genre name; a different query is a text search.
    @State private var query: String
    @State private var showsTextSearch = false

    init(genres: [String], viewer: ProfileViewerKey? = nil) {
        self.genres = genres
        _viewer = State(initialValue: viewer)
        _query = State(initialValue: genres.joined(separator: ", "))
    }

    var body: some View {
        List {
            ProfileViewerNotice(viewer: viewer)
            if viewer == env.session.viewerKey, let paginator {
                PaginatedContent(paginator: paginator, emptyTitle: "Ничего не нашлось") { release in
                    NavigationLink {
                        ReleaseDetailView(releaseID: release.id, preloaded: release, viewer: viewer)
                    } label: {
                        ReleaseRow(release: release)
                    }
                }
            }
        }
        .listStyle(.plain)
        .navigationTitle("Поиск")
        .navigationBarTitleDisplayMode(.inline)
        .toolbar(.visible, for: .navigationBar)
        .searchable(text: $query, placement: .navigationBarDrawer(displayMode: .always), prompt: "Поиск аниме")
        .onSubmit(of: .search) {
            let text = query.trimmingCharacters(in: .whitespacesAndNewlines)
            if !text.isEmpty, text.lowercased() != genres.joined(separator: ", ").lowercased() { showsTextSearch = true }
        }
        .navigationDestination(isPresented: $showsTextSearch) {
            if let viewer {
                SourceMaterialSearchView(query: query.trimmingCharacters(in: .whitespacesAndNewlines),
                                         scope: .all, title: query, viewer: viewer)
            }
        }
        .pullToRefresh { await paginator?.reload() }
        .task {
            if viewer == nil { viewer = env.session.viewerKey }
            guard let viewer, viewer == env.session.viewerKey else { return }
            if paginator == nil {
                let session = env.session
                let request = FilterRequest(genres: genres)
                paginator = Paginator(rawPageSize: 25) { page in
                    try await session.sendViewerRequest(CatalogEndpoints.filter(request, page: page), for: viewer)
                }
            }
            await paginator?.loadFirstPageIfNeeded()
        }
        .onChange(of: env.session.viewerKey) { _, current in
            if viewer != current { paginator = nil }
        }
    }
}
