import SwiftUI
import AnixartKit

@MainActor
struct DiscoverView: View {
    var searchRequest = 0
    @Environment(AppEnvironment.self) private var env
    @State private var model: DiscoverViewModel?
    @State private var isShowingSearch = false
    /// The colour of the banner on screen: the top of the page and the header take it.
    @State private var bannerTint: Color?
    @State private var headerHidden = false
    @State private var isShowingSettings = false
    @State private var isShowingFilter = false
    @State private var filter = FilterRequest()
    @State private var appliedFilter: FilterRequest?
    @State private var opened: Release?
    @State private var commentsRoute: OverviewCommentsRoute?
    @AppStorage(DeviceAppearancePreferenceKey.showsSocialLinks) private var showsSocialLinks = true
    @State private var actionTarget: Release?
    @State private var isShowingWatchingNow = false
    @State private var isShowingRecommendationHelp = false

    var body: some View {
        NavigationStack {
            VStack(spacing: 0) {
                BrowsingHeader(onSettings: { isShowingSettings = true }, iconTint: bannerTint)
                    .collapsible(headerHidden)
                ScrollView {
                    LazyVStack(alignment: .leading, spacing: Theme.Spacing.section) {
                        if let model, model.hasCurrentViewer, !model.banners.isEmpty {
                            BannerCarousel(banners: model.banners, viewer: model.viewer, onTint: { tint in
                                withAnimation(.easeInOut(duration: 0.6)) { bannerTint = tint }
                            })
                        }
                        shortcuts
                        if let model, model.hasCurrentViewer { content(model) }
                    }
                    .padding(.top, 8)
                    // Room for the floating tab bar.
                    .padding(.bottom, 120)
                }
                .refreshable { await model?.load() }
            }
            .background(alignment: .top) {
                LinearGradient(colors: [(bannerTint ?? .clear).opacity(0.24), .clear], startPoint: .top, endPoint: .bottom)
                    .frame(height: 460)
                    .frame(maxHeight: .infinity, alignment: .top)
                    .ignoresSafeArea()
                    .allowsHitTesting(false)
            }
            .collapsesHeader($headerHidden)
            .marksTabRoot()
            .onChange(of: searchRequest) { _, _ in isShowingSearch = true }
            .navigationTitle("Обзор")
            .toolbar(.hidden, for: .navigationBar)
            .navigationDestination(isPresented: $isShowingSearch) { HomeSearchView() }
            .navigationDestination(item: $appliedFilter) { request in
                FilteredReleasesView(filter: request, title: "Результаты фильтра")
            }
            .navigationDestination(item: $opened) { release in
                ReleaseDetailView(releaseID: release.id, preloaded: release, viewer: model?.viewer)
            }
            .navigationDestination(item: $commentsRoute) { route in
                CommentsView(releaseID: route.release.id, releaseTitle: route.release.displayTitle,
                             viewer: model?.viewer, initialReplyTo: route.replyTo)
            }
            .navigationDestination(isPresented: $isShowingWatchingNow) {
                if let viewer = model?.viewer {
                    DiscoverWatchingView(viewer: viewer)
                }
            }
            .popupSheet(item: $actionTarget) { release in
                if let viewer = model?.viewer { ReleaseQuickActionsSheet(release: release, viewer: viewer) }
            }
            .popupSheet(isPresented: $isShowingSettings) { SettingsView() }
            .alert(RecommendationHelp.title, isPresented: $isShowingRecommendationHelp) {
                Button(RecommendationHelp.dismissTitle, role: .cancel) { }
            } message: { Text(RecommendationHelp.message) }
            .popupSheet(isPresented: $isShowingFilter) {
                DiscoverFilterSheet(current: filter, onApply: {
                    filter = $0
                    appliedFilter = $0
                }, onReset: { filter = FilterRequest() })
            }
            .task(id: env.session.viewerKey) {
                if model?.viewer != env.session.viewerKey {
                    model = DiscoverViewModel(session: env.session)
                }
                await model?.loadIfNeeded()
                await env.session.refreshNotificationCount()
            }
            .onChange(of: env.session.viewerKey) { _, _ in
                opened = nil; commentsRoute = nil; actionTarget = nil; isShowingWatchingNow = false; isShowingRecommendationHelp = false
            }
        }
    }

    private var shortcuts: some View {
        LazyVGrid(columns: [GridItem(.flexible(), spacing: 12), GridItem(.flexible())], spacing: 12) {
            NavigationLink { PopularReleasesView() } label: { OverviewTile(title: "Популярное", systemImage: "flame") }
            NavigationLink { ScheduleView() } label: { OverviewTile(title: "Расписание", systemImage: "calendar") }
            NavigationLink { PublicCollectionsView() } label: { OverviewTile(title: "Коллекции", systemImage: "rectangle.stack") }
            Button { isShowingFilter = true } label: { OverviewTile(title: "Фильтр", systemImage: "slider.horizontal.3") }
            NavigationLink { RandomReleaseScreen() } label: { OverviewTile(title: "Рандом", systemImage: "shuffle") }
        }
        .buttonStyle(.plain)
        .padding(.horizontal)
    }

    private var socialLinks: some View {
        LazyVGrid(columns: [GridItem(.flexible(), spacing: 12), GridItem(.flexible())], spacing: 12) {
            Link(destination: URL(string: "https://vk.com/anixart_app")!) {
                OverviewTile(title: "Мы ВКонтакте", systemImage: "person.2.fill")
            }
            Link(destination: URL(string: "https://t.me/anixart_app")!) {
                OverviewTile(title: "Мы в Telegram", systemImage: "paperplane.fill")
            }
        }
        .buttonStyle(.plain)
        .padding(.horizontal)
    }

    @ViewBuilder
    private func content(_ model: DiscoverViewModel) -> some View {
        if model.isLoading && model.isEmpty {
            ProgressView().frame(maxWidth: .infinity, minHeight: 260)
        } else if let error = model.errorMessage, model.isEmpty {
            StatusMessageView(
                title: "Не удалось загрузить",
                message: error,
                systemImage: "wifi.exclamationmark",
                retry: { await model.load() }
            )
        } else {
            LazyVStack(alignment: .leading, spacing: Theme.Spacing.section) {
                if let error = model.partialErrorMessage {
                    StatusMessageView(title: "Некоторые разделы не загрузились", message: error,
                                      systemImage: "wifi.exclamationmark", retry: { await model.load() })
                } else if model.isEmpty, model.viewer.account == nil {
                    StatusMessageView(title: "Пока ничего нет", message: "Обновите обзор позже")
                }

                if !model.recommendations.isEmpty {
                    OverviewDivider()
                    carousel("Рекомендации", subtitle: "На основе ваших оценок", releases: model.recommendations, viewer: model.viewer)
                } else if model.showsRecommendationExplanation {
                    OverviewDivider()
                    recommendationExplanation
                }

                if !model.discussing.isEmpty {
                    OverviewDivider()
                    VStack(alignment: .leading, spacing: 20) {
                        SectionHeader(title: "Обсуждаемое сегодня")
                        ForEach(model.discussing) { release in
                            OverviewDiscussionRow(release: release) { actionTarget = release }
                                .onTapGesture { opened = release }
                                .padding(.horizontal)
                        }
                    }
                }

                if showsSocialLinks {
                    OverviewDivider()
                    socialLinks
                }

                if !model.watchingNow.isEmpty {
                    OverviewDivider()
                    VStack(alignment: .leading, spacing: Theme.Spacing.row) {
                        SectionHeader(title: "Смотрят сейчас") {
                            Button("Показать все") { isShowingWatchingNow = true }
                                .font(.ax(.subheadline, .medium))
                                .foregroundStyle(.primary)
                        }
                        ScrollView(.horizontal, showsIndicators: false) {
                            HStack(alignment: .top, spacing: Theme.Spacing.row) {
                                ForEach(model.watchingNow) { release in
                                    NavigationLink {
                                        ReleaseDetailView(releaseID: release.id, preloaded: release, viewer: model.viewer)
                                    } label: {
                                        ReleaseCard(release: release, width: 132)
                                    }
                                    .buttonStyle(.plain)
                                }
                            }
                            .padding(.horizontal)
                        }
                    }
                }

                if !model.collectionsOfTheWeek.isEmpty {
                    OverviewDivider()
                    VStack(alignment: .leading, spacing: Theme.Spacing.row) {
                        SectionHeader(title: "Коллекции недели") {
                            NavigationLink { PublicCollectionsView() } label: {
                                Text("Показать все").font(.ax(.subheadline, .medium))
                            }
                            .buttonStyle(.plain)
                        }
                        ScrollView(.horizontal, showsIndicators: false) {
                            LazyHStack(spacing: Theme.Spacing.row) {
                                ForEach(model.collectionsOfTheWeek) { collection in
                                    NavigationLink {
                                        CollectionByIDView(collectionID: collection.id, viewer: model.viewer)
                                    } label: { OverviewCollectionCard(collection: collection) }
                                    .buttonStyle(.plain)
                                }
                            }
                            .padding(.horizontal)
                        }
                    }
                }

                if !model.commentsOfTheWeek.isEmpty {
                    OverviewDivider()
                    VStack(alignment: .leading, spacing: 16) {
                        SectionHeader(title: "Комментарии недели")
                        ForEach(model.commentsOfTheWeek) { comment in
                            OverviewCommentCard(comment: comment,
                                                onOpenRelease: { opened = $0 },
                                                onOpenComments: { commentsRoute = OverviewCommentsRoute(release: $0) },
                                                onReply: { commentsRoute = OverviewCommentsRoute(release: $0, replyTo: comment) },
                                                onVote: { vote in Task { await model.vote(comment, vote) } },
                                                isVoting: model.votingIDs.contains(comment.id))
                                .padding(.horizontal)
                        }
                    }
                }
            }
        }
    }

    private var recommendationExplanation: some View {
        VStack(alignment: .leading, spacing: 12) {
            SectionHeader(title: "Рекомендации")
            Text("На основе ваших оценок")
                .font(.ax(.body)).foregroundStyle(.secondary).padding(.horizontal)
            VStack(spacing: 16) {
                Text("Продолжайте смотреть и оценивать аниме. Чем честнее выставлены оценки, тем точнее будут подобраны рекомендации.")
                    .font(.ax(.body)).foregroundStyle(.secondary)
                Button { isShowingRecommendationHelp = true } label: {
                    Text("Узнать подробнее")
                        .font(.ax(.headline, .medium))
                        .frame(maxWidth: .infinity, minHeight: 52)
                        .background(Color.primary.opacity(0.09), in: Capsule())
                }
                .buttonStyle(.plain)
            }
            .padding(18)
            .overlay(RoundedRectangle(cornerRadius: 24, style: .continuous).strokeBorder(Color.primary.opacity(0.12)))
            .padding(.horizontal)
        }
    }

    private func carousel(_ title: String, subtitle: String? = nil, releases: [Release], viewer: ProfileViewerKey) -> some View {
        VStack(alignment: .leading, spacing: Theme.Spacing.row) {
            SectionHeader(title: title)
            if let subtitle { Text(subtitle).font(.ax(.body)).foregroundStyle(.secondary).padding(.horizontal) }
            ScrollView(.horizontal, showsIndicators: false) {
                HStack(alignment: .top, spacing: Theme.Spacing.row) {
                    ForEach(releases) { release in
                        NavigationLink {
                            ReleaseDetailView(releaseID: release.id, preloaded: release, viewer: viewer)
                        } label: {
                            ReleaseCard(release: release, width: 132)
                        }
                        .buttonStyle(.plain)
                    }
                }
                .padding(.horizontal)
            }
        }
    }
}

/// Editorial banners from `discover/interesting`. The new Android beta shows a
/// wide card with its title and text underneath, advances on its own and draws the
/// time to the next banner as a line along the bottom of the card.
@MainActor
struct BannerCarousel: View {
    @Environment(\.accessibilityReduceMotion) private var reduceMotion
    @AppStorage(DeviceAppearancePreferenceKey.resourceSaving) private var resourceSaving = false
    let banners: [Interesting]
    let viewer: ProfileViewerKey
    var onTint: ((Color?) -> Void)?
    @Environment(\.scenePhase) private var scenePhase
    /// The films play only while this page is the one on screen.
    @State private var isOnScreen = false

    @State private var current: Interesting.ID?
    @State private var progress: CGFloat = 0
    @State private var isInteracting = false
    private let interval: Double = 6

    private var currentID: Interesting.ID? { current ?? banners.first?.id }
    @AppStorage(DeviceAppearancePreferenceKey.bannerAutoplay) private var autoplayEnabled = true
    private var autoAdvances: Bool { autoplayEnabled && !reduceMotion && !resourceSaving && banners.count > 1 }

    var body: some View {
        ScrollView(.horizontal, showsIndicators: false) {
            LazyHStack(alignment: .top, spacing: 0) {
                ForEach(banners) { banner in
                    bannerCard(banner)
                        .padding(.horizontal)
                        .containerRelativeFrame(.horizontal)
                        .id(banner.id)
                }
            }
            .scrollTargetLayout()
        }
        .scrollTargetBehavior(.paging)
        .scrollPosition(id: $current)
        .simultaneousGesture(DragGesture(minimumDistance: 8).onChanged { _ in isInteracting = true })
        .task(id: TimerKey(id: currentID.map { "\($0)" } ?? "", interacting: isInteracting)) { await run() }
        .task(id: currentID) { await readTint() }
        .onAppear { isOnScreen = true }
        .onDisappear { isOnScreen = false }
    }

    private func readTint() async {
        guard let banner = banners.first(where: { $0.id == currentID }), let url = AnixartURL.image(banner.image),
              let thumbnail = await ImageLoader.shared.image(for: url, pixelSize: 64), !Task.isCancelled else { return }
        onTint?(PosterColorExtractor.dominantAccent(of: thumbnail) ?? PosterColorExtractor.tint(of: thumbnail).top)
    }

    private struct TimerKey: Hashable { let id: String; let interacting: Bool }

    private func run() async {
        progress = 0
        guard autoAdvances else { return }
        if isInteracting {
            // Give a manual swipe time to settle before the timer restarts.
            try? await Task.sleep(for: .seconds(1.2))
            isInteracting = false
            return
        }
        withAnimation(.linear(duration: interval)) { progress = 1 }
        try? await Task.sleep(for: .seconds(interval))
        guard !Task.isCancelled,
              let position = banners.firstIndex(where: { $0.id == currentID }) else { return }
        let next = banners[(position + 1) % banners.count].id
        withAnimation(.easeInOut(duration: 0.45)) { current = next }
    }

    @ViewBuilder
    private func bannerCard(_ banner: Interesting) -> some View {
        switch banner.destination {
        case .release(let id):
            NavigationLink { ReleaseDetailView(releaseID: id, viewer: viewer) } label: { bannerContent(banner) }
                .buttonStyle(.plain)
        case .collection(let id):
            NavigationLink { CollectionByIDView(collectionID: id, viewer: viewer) } label: { bannerContent(banner) }
                .buttonStyle(.plain)
        case .web(let url):
            Link(destination: url) { bannerContent(banner) }.buttonStyle(.plain)
        case nil:
            bannerContent(banner).accessibilityHint("Ссылка недоступна")
        }
    }

    private func bannerContent(_ banner: Interesting) -> some View {
        let isCurrent = banner.id == currentID
        return VStack(alignment: .leading, spacing: 10) {
            Color.clear
                .aspectRatio(2.2, contentMode: .fit)
                .overlay {
                    CachedAsyncImage(url: AnixartURL.image(banner.image), maxPixelSize: 900) { image in
                        image.resizable().scaledToFill()
                    } placeholder: {
                        Rectangle().fill(.quaternary)
                    }
                }
                .overlay {
                    // Only the banner on screen keeps a player.
                    if isCurrent, !reduceMotion, !resourceSaving, let film = AnixartURL.image(banner.imageAnimation) {
                        BannerVideoView(url: film, isPlaying: isOnScreen && scenePhase == .active)
                            .allowsHitTesting(false)
                    }
                }
                .overlay(alignment: .bottomLeading) {
                    GeometryReader { geometry in
                        Capsule().fill(.white)
                            .frame(width: geometry.size.width * (isCurrent && autoAdvances ? progress : 0), height: 4)
                            .frame(maxHeight: .infinity, alignment: .bottom)
                    }
                }
                .clipShape(RoundedRectangle(cornerRadius: 24, style: .continuous))
                .overlay(RoundedRectangle(cornerRadius: 24, style: .continuous).strokeBorder(Color.primary.opacity(0.12)))

            VStack(alignment: .leading, spacing: 4) {
                Text(banner.title ?? "")
                    .font(.ax(.headline))
                    .lineLimit(2)
                if let description = banner.description, !description.isEmpty {
                    Text(description)
                        .font(.ax(.subheadline))
                        .foregroundStyle(.secondary)
                        .lineLimit(2)
                }
            }
            .multilineTextAlignment(.leading)
            .padding(.horizontal, 6)
        }
    }
}

/// Where «Комментарии недели» sends the viewer: a release's comments, optionally
/// with a reply to one comment already started.
struct OverviewCommentsRoute: Hashable, Identifiable {
    let release: Release
    var replyTo: ReleaseComment?
    var id: String { "\(release.id)-\(replyTo?.id ?? 0)" }
}
