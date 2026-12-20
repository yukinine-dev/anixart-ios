import SwiftUI
import AnixartKit

/// "Выберите вариант": the voice-over list, with the Все / Озвучки / Субтитры
/// filter, the per-variant episode count and view count, and the СУБТИТРЫ and
/// НОВИНКА badges the Android screen shows.
@MainActor
struct EpisodePickerView: View {
    @Environment(AppEnvironment.self) private var env
    @Environment(\.accessibilityReduceMotion) private var reduceMotion
    @AppStorage(DeviceAppearancePreferenceKey.resourceSaving) private var resourceSaving = false

    let release: Release
    @State private var viewer: ProfileViewerKey?
    @State private var model: EpisodePickerViewModel?
    @State private var isHintVisible = true
    @AppStorage("episodePicker.pinnedVoiceovers") private var pinnedRaw = ""
    @Namespace private var kindHighlight
    @State private var kindMotion = SelectionMotionIntent<EpisodePickerViewModel.Kind>()
    @AppStorage(PlaybackPreferenceKey.continuesFromLast) private var continuesFromLast = true
    @State private var resumedType: EpisodeType?
    /// Once per visit: coming back from the list must show the choice.
    @State private var didResume = false

    private var motion: AppMotionPolicy { AppMotionPolicy(reduceMotion: reduceMotion, resourceSaving: resourceSaving) }

    init(release: Release, viewer: ProfileViewerKey? = nil) {
        self.release = release
        _viewer = State(initialValue: viewer)
    }

    var body: some View {
        Group {
            if let viewer, viewer != env.session.viewerKey {
                ProfileViewerNotice(viewer: viewer)
            } else if let model {
                content(model)
            } else {
                ProgressView()
            }
        }
        .navigationTitle("Выберите вариант")
        .navigationBarTitleDisplayMode(.inline)
        .toolbar {
            ToolbarItem(placement: .topBarTrailing) {
                Button {
                    Task { await model?.reload() }
                } label: {
                    Image(systemName: "clock.arrow.circlepath")
                }
                .disabled(viewer != env.session.viewerKey)
            }
        }
        .task {
            if viewer == nil { viewer = env.session.viewerKey }
            guard let viewer, viewer == env.session.viewerKey else { return }
            if model == nil {
                model = EpisodePickerViewModel(release: release, session: env.session, viewer: viewer)
            }
            await model?.loadTypes()
            if continuesFromLast, !didResume, let types = model?.types, !types.isEmpty {
                didResume = true
                if let last = LastPlaybackPick.typeID(releaseID: release.id) {
                    resumedType = types.first { $0.id == last }
                }
            }
        }
        .navigationDestination(item: $resumedType) { type in
            EpisodeListView(release: release, type: type, viewer: viewer)
        }
        .onChange(of: env.session.viewerKey) { _, current in
            if viewer != current { model?.invalidate(); kindMotion.reset(); resumedType = nil }
        }
    }

    @ViewBuilder
    private func content(_ model: EpisodePickerViewModel) -> some View {
        if model.isLoadingTypes && model.types.isEmpty {
            ProgressView().frame(maxWidth: .infinity).padding(.vertical, 60)
        } else if model.types.isEmpty {
            StatusMessageView(
                title: "Нет доступных озвучек",
                message: model.errorMessage ?? "Для этого релиза пока нет серий",
                systemImage: "film"
            )
        } else {
            ScrollView {
                VStack(spacing: 0) {
                    kindChips(model)
                    Group {
                        if isHintVisible { hint }
                        if model.isCheckingPlayability {
                            Label("Проверяем, какие варианты откроются во встроенном плеере…", systemImage: "clock")
                                .font(.ax(.caption))
                                .foregroundStyle(.secondary)
                                .padding(.horizontal)
                                .padding(.bottom, 8)
                        }

                        ForEach(pinnedFirst(model.visibleTypes)) { type in
                            NavigationLink {
                                EpisodeListView(release: release, type: type, viewer: viewer)
                            } label: {
                                typeRow(type, model: model)
                                    .overlay(alignment: .topTrailing) {
                                        if isPinned(type) {
                                            Image(systemName: "pin.fill")
                                                .font(.system(size: 12))
                                                .foregroundStyle(.secondary)
                                                .padding(10)
                                        }
                                    }
                            }
                            .buttonStyle(.plain)
                            // Swipe the row to the left to pin or unpin the voice-over.
                            .simultaneousGesture(
                                DragGesture(minimumDistance: 40)
                                    .onEnded { value in
                                        guard value.translation.width < -80,
                                              abs(value.translation.height) < 40 else { return }
                                        withAnimation { togglePin(type) }
                                    }
                            )
                            .contextMenu {
                                Button(isPinned(type) ? "Открепить" : "Закрепить",
                                       systemImage: isPinned(type) ? "pin.slash" : "pin") {
                                    withAnimation { togglePin(type) }
                                }
                            }
                            Divider().padding(.leading, 96)
                        }
                    }
                    .transaction {
                        if kindMotion.shouldAnimate(model.kind) {
                            $0.animation = nil; $0.disablesAnimations = true
                        }
                    }
                }
            }
        }
    }

    private var pinnedIDs: Set<String> { Set(pinnedRaw.split(separator: ",").map(String.init)) }
    private func isPinned(_ type: EpisodeType) -> Bool { pinnedIDs.contains("(type.id)") }

    private func togglePin(_ type: EpisodeType) {
        var ids = pinnedIDs
        if !ids.insert("(type.id)").inserted { ids.remove("(type.id)") }
        pinnedRaw = ids.sorted().joined(separator: ",")
    }

    /// Pinned voice-overs first; the server order is otherwise kept.
    private func pinnedFirst(_ types: [EpisodeType]) -> [EpisodeType] {
        types.filter(isPinned) + types.filter { !isPinned($0) }
    }

    private func kindChips(_ model: EpisodePickerViewModel) -> some View {
        ScrollViewReader { proxy in
            ScrollView(.horizontal, showsIndicators: false) {
                HStack(spacing: 12) {
                    ForEach(EpisodePickerViewModel.Kind.allCases) { kind in
                        let isSelected = model.kind == kind
                        Button { selectKind(kind, model: model) } label: {
                            SelectionLabel(title: kind.title, isSelected: isSelected, showsCheckmark: true)
                                .padding(.horizontal, 18)
                                .padding(.vertical, 12)
                                .background {
                                    SelectionChipBackground(isSelected: isSelected, shape: Capsule(),
                                                            color: Theme.accent.opacity(0.3), namespace: kindHighlight)
                                }
                                .foregroundStyle(.primary)
                                .contentShape(Capsule())
                        }
                        .buttonStyle(.plain)
                        .onKeyPress(.return) { selectKind(kind, model: model, fromKeyboard: true); return .handled }
                        .onKeyPress(.space) { selectKind(kind, model: model, fromKeyboard: true); return .handled }
                        .accessibilityAddTraits(isSelected ? [.isSelected] : [])
                        .id(kind.id)
                    }
                }
                .padding(.horizontal)
                .padding(.vertical, Theme.Spacing.row)
            }
            .onAppear { proxy.scrollTo(model.kind.id, anchor: .center) }
            .onChange(of: model.kind) { _, kind in
                guard kind == model.kind else { return }
                motion.perform(animated: kindMotion.shouldAnimate(kind)) { proxy.scrollTo(kind.id, anchor: .center) }
                kindMotion.complete(kind)
            }
        }
    }

    private func selectKind(_ kind: EpisodePickerViewModel.Kind, model: EpisodePickerViewModel, fromKeyboard: Bool = false) {
        guard model.hasCurrentViewer, model.kind != kind else { return }
        kindMotion.register(kind, fromKeyboard: fromKeyboard)
        motion.perform(animated: !fromKeyboard) { model.select(kind: kind) }
    }

    private func hideHint(fromKeyboard: Bool = false) {
        guard isHintVisible else { return }
        motion.perform(animated: !fromKeyboard, using: .default) { isHintVisible = false }
    }

    private var hint: some View {
        HStack(alignment: .top, spacing: 12) {
            Text("Напротив каждого варианта озвучки указано общее количество доступных серий. Статистика просмотров обновляется ежедневно.")
                .font(.ax(.subheadline))
                .foregroundStyle(.secondary)
                .fixedSize(horizontal: false, vertical: true)
            Button { hideHint() } label: {
                Image(systemName: "xmark.circle")
                    .font(.ax(.title3))
                    .foregroundStyle(.secondary)
            }
            .buttonStyle(.plain)
            .onKeyPress(.return) { hideHint(fromKeyboard: true); return .handled }
            .onKeyPress(.space) { hideHint(fromKeyboard: true); return .handled }
        }
        .padding(16)
        .overlay(RoundedRectangle(cornerRadius: 14, style: .continuous).stroke(.quaternary, lineWidth: 1))
        .padding(.horizontal)
        .padding(.bottom, Theme.Spacing.row)
    }

    private func typeRow(_ type: EpisodeType, model: EpisodePickerViewModel) -> some View {
        HStack(spacing: 14) {
            CachedAsyncImage(url: type.iconURL, maxPixelSize: 120) { image in
                image.resizable().scaledToFill()
            } placeholder: {
                ZStack {
                    Rectangle().fill(.quaternary)
                    Image(systemName: "mic.fill").foregroundStyle(.secondary)
                }
            }
            .frame(width: 56, height: 56)
            .clipShape(RoundedRectangle(cornerRadius: 14, style: .continuous))

            VStack(alignment: .leading, spacing: 4) {
                HStack(spacing: 8) {
                    Text(type.displayName)
                        .font(.ax(.title3))
                        .foregroundStyle(.primary)
                        .lineLimit(1)
                    if type.isSubtitles { badge("СУБТИТРЫ", color: .secondary) }
                    // Most voice-overs sit on a hosting that only serves its own
                    // player page; this marks the ones the built-in player can
                    // actually take, so the choice is informed.
                    if model.playableTypeIDs.contains(type.id) {
                        badge("ПЛЕЕР", color: Theme.listColor(.watching))
                    }
                    // The variant that received the release's newest episode is
                    // the one the Android picker marks as new.
                    if type.id == release.episodeLastUpdate?.lastEpisodeTypeUpdateId {
                        badge("НОВИНКА", color: Theme.newBadge)
                    }
                }
                if let count = type.episodeCountLine {
                    Text(count)
                        .font(.ax(.subheadline))
                        .foregroundStyle(.secondary)
                }
            }

            Spacer(minLength: 8)

            if let views = type.viewCount, views > 0 {
                HStack(spacing: 6) {
                    Text(Format.compactCount(views))
                        .font(.ax(.subheadline))
                        .monospacedDigit()
                    Image(systemName: "eye")
                }
                .foregroundStyle(.secondary)
            }
        }
        .padding(.horizontal)
        .padding(.vertical, 12)
        .contentShape(Rectangle())
    }

    private func badge(_ text: String, color: Color) -> some View {
        Text(text)
            .font(.ax(fixed: 10))
            .foregroundStyle(color)
            // On a narrow row the name shortens; a badge never breaks mid-word.
            .lineLimit(1)
            .fixedSize()
            .padding(.horizontal, 5)
            .padding(.vertical, 2)
            .overlay(RoundedRectangle(cornerRadius: 4, style: .continuous).stroke(color, lineWidth: 1))
    }
}

/// "Выберите серию": the chosen voice-over's episodes, with the hosting picker
/// and the hint card the Android screen shows above them.
@MainActor
struct EpisodeListView: View {
    @Environment(AppEnvironment.self) private var env
    @Environment(\.accessibilityReduceMotion) private var reduceMotion
    @AppStorage(DeviceAppearancePreferenceKey.resourceSaving) private var resourceSaving = false

    let release: Release
    let type: EpisodeType

    @State private var viewer: ProfileViewerKey?
    @State private var model: EpisodePickerViewModel?
    @State private var launcher: EpisodeLauncher?
    @State private var isHintVisible = true
    @Namespace private var sourceHighlight
    @State private var sourceMotion = SelectionMotionIntent<Int>()
    @State private var sourceSelectionTask: Task<Void, Never>?
    /// What the last download or hint command has to say; shown as an alert, so a
    /// command never looks like it did nothing.
    @State private var notice: EpisodeNotice?
    @State private var showsDownloads = false
    @State private var isPreparingDownload = false
    @State private var report: ProfileReportPresentation?
    /// Episodes waiting for the answer to «Качество загрузки».
    @State private var askedDownload: [Episode] = []
    /// Set while that question is about the link for another app.
    @State private var askedLinkVariants: [StreamVariant] = []
    /// One episode waiting for the answer to «Выберите способ».
    @State private var askedMethod: (episode: Episode, variants: [StreamVariant])?
    @State private var sharedLink: SharedLink?

    private var motion: AppMotionPolicy { AppMotionPolicy(reduceMotion: reduceMotion, resourceSaving: resourceSaving) }

    private func playNext(model: EpisodePickerViewModel, launcher: EpisodeLauncher) {
        guard UserDefaults.standard.bool(forKey: PlaybackPreferenceKey.autoNext),
              case .playing(let current, let choice, _) = launcher.stage,
              let position = current.position else { return }
        let next = model.episodes
            .filter { ($0.position ?? 0) > position && $0.playbackURL != nil }
            .min { ($0.position ?? 0) < ($1.position ?? 0) }
        guard let next else { return }
        Task {
            // A beat for the end of the episode to register before the next opens.
            try? await Task.sleep(for: .seconds(1))
            // Only if the viewer has not left the player in the meantime.
            guard launcher.pendingEpisode?.id == current.id else { return }
            launcher.open(next, choiceOverride: choice)
        }
    }

    init(release: Release, type: EpisodeType, viewer: ProfileViewerKey? = nil) {
        self.release = release
        self.type = type
        _viewer = State(initialValue: viewer)
    }

    var body: some View {
        Group {
            if let viewer, viewer != env.session.viewerKey {
                ProfileViewerNotice(viewer: viewer)
            } else if let model, let launcher {
                content(model)
                    .episodePlayback(
                        launcher,
                        releaseTitle: model.releaseTitle,
                        alternativeSourceName: model.sourceWithDirectStream.map(\.displayName),
                        onProgress: { episode, seconds in
                            Task { await model.saveProgress(for: episode, seconds: seconds) }
                        },
                        onFinished: { episode in
                            Task { await model.markWatched(episode, watched: true) }
                        }
                    )
                    .onChange(of: launcher.pendingEpisode?.id) { _, playing in
                        guard playing != nil, let source = model.selectedSource else { return }
                        LastPlaybackPick.store(typeID: type.id, sourceID: source.id, releaseID: release.id)
                    }
                    .confirmationDialog("Качество загрузки", isPresented: Binding(
                        get: { !askedDownload.isEmpty }, set: { if !$0 { askedDownload = []; askedLinkVariants = [] } }
                    ), titleVisibility: .visible) {
                        ForEach(Self.askedQualities, id: \.0) { quality in
                            Button(quality.1) {
                                if askedLinkVariants.isEmpty { add(askedDownload, quality: quality.0) }
                                else { share(askedLinkVariants, quality: quality.0) }
                                askedDownload = []
                                askedLinkVariants = []
                            }
                        }
                        Button("Отмена", role: .cancel) { askedDownload = []; askedLinkVariants = [] }
                    }
                    .confirmationDialog("Выберите способ", isPresented: Binding(
                        get: { askedMethod != nil }, set: { if !$0 { askedMethod = nil } }
                    ), titleVisibility: .visible, presenting: askedMethod) { asked in
                        Button(DownloadMethod.builtIn.title) { afterDialog { queue([asked.episode]) } }
                        Button(DownloadMethod.external.title) { afterDialog { sendOutside(asked.episode, asked.variants) } }
                        Button("Отмена", role: .cancel) { }
                    }
                    // The built-in player reports a natural end here; with
                    // «Следующая серия автоматически» on, the next one opens.
                    .onChange(of: PlaybackEvents.shared.endedCount) { _, _ in
                        playNext(model: model, launcher: launcher)
                    }
            } else {
                ProgressView()
            }
        }
        .navigationBarTitleDisplayMode(.inline)
        .toolbar {
            // The Android bar carries the screen name over the source name.
            ToolbarItem(placement: .principal) {
                VStack(spacing: 0) {
                    Text("Выберите серию").font(.ax(.headline))
                    if let source = model?.selectedSource?.displayName {
                        Text("Источник \(source)")
                            .font(.ax(.caption))
                            .foregroundStyle(.secondary)
                    }
                }
            }
            ToolbarItem(placement: .topBarTrailing) {
                Button {
                    Task { await model?.toggleSortOrder() }
                } label: {
                    Image(systemName: "arrow.up.arrow.down")
                        .foregroundStyle(model?.sortDescending == true ? Theme.accent : .primary)
                }
                .disabled(viewer != env.session.viewerKey)
            }
            ToolbarItem(placement: .topBarTrailing) {
                Menu {
                    Button {
                        requestDownload(model?.episodes ?? [], empty: "Список серий ещё не загрузился.")
                    } label: {
                        Label("Скачать все серии", systemImage: "arrow.down.circle")
                    }
                    Button {
                        requestDownload((model?.episodes ?? []).filter { $0.isWatched != true },
                                        empty: "Непросмотренных серий нет.")
                    } label: {
                        Label("Скачать непросмотренные", systemImage: "arrow.down.circle.dotted")
                    }
                    Divider()
                    Button {
                        Task { await model?.markAllWatched() }
                    } label: {
                        Label("Отметить все просмотренными", systemImage: "checkmark.circle")
                    }
                    Button {
                        Task { await model?.markAllUnwatched() }
                    } label: {
                        Label("Снять отметки", systemImage: "xmark.circle")
                    }
                    Divider()
                    Button {
                        isHintVisible = true
                        // The card sits at the top of the list and may be off screen.
                        notice = EpisodeNotice(title: "Подсказка", message: Self.hintText)
                    } label: {
                        Label("Показать подсказку", systemImage: "info.circle")
                    }
                } label: {
                    Image(systemName: "ellipsis")
                }
                .disabled(viewer != env.session.viewerKey || model?.isUpdatingWatched == true)
            }
        }
        .task {
            if viewer == nil { viewer = env.session.viewerKey }
            guard let viewer, viewer == env.session.viewerKey else { return }
            if model == nil {
                let fresh = EpisodePickerViewModel(release: release, session: env.session, viewer: viewer)
                model = fresh
                launcher = EpisodeLauncher(preferences: PlaybackPreferences())
                await fresh.select(type: type, preferredSourceID: LastPlaybackPick.sourceID(releaseID: release.id, typeID: type.id))
            }
        }
        .onChange(of: env.session.viewerKey) { _, current in
            guard viewer != current else { return }
            sourceSelectionTask?.cancel()
            sourceSelectionTask = nil
            sourceMotion.reset()
            launcher?.cancel()
            model?.invalidate()
        }
        .onDisappear { sourceMotion.reset() }
        .alert(notice?.title ?? "", isPresented: Binding(get: { notice != nil }, set: { if !$0 { notice = nil } }),
               presenting: notice) { current in
            if current.offersDownloads { Button("Открыть загрузки") { showsDownloads = true } }
            Button("Понятно", role: .cancel) { }
        } message: { current in Text(current.message) }
        .navigationDestination(isPresented: $showsDownloads) { DownloadsView() }
        .popupSheet(item: $report) { ProfileReportView(target: $0) }
        .sheet(item: $sharedLink) { ActivitySheet(items: [$0.url]) }
    }

    private static let hintText = "Если серия не запускается ни через какой видеоплеер, попробуйте сменить источник, "
        + "если это доступно. Любая реклама в видео к приложению отношения не имеет."

    /// Only a direct stream can be saved, so the first episode is resolved before
    /// anything is queued; otherwise every download would fail out of sight.
    private func requestDownload(_ episodes: [Episode], empty: String) {
        guard !isPreparingDownload else { return }
        let wanted = episodes.filter { ($0.position ?? 0) > 0 }
        guard let first = wanted.first else {
            notice = EpisodeNotice(title: "Загрузки", message: empty)
            return
        }
        isPreparingDownload = true
        Task {
            defer { isPreparingDownload = false }
            let target = await PlaybackResolver.shared.target(for: first)
            guard !target.variants.isEmpty else {
                notice = EpisodeNotice(title: "Скачать нельзя",
                                       message: "Этот источник не отдаёт прямую ссылку на видео. Выберите источник со значком ▶ рядом с названием: скачать можно только то, что открывается во встроенном плеере.")
                return
            }
            let method = DownloadMethod.stored()
            // Another app takes one link at a time, so a batch stays here.
            if wanted.count > 1 {
                queue(wanted, remark: method == .external ? " Внешний загрузчик принимает по одной серии." : "")
                return
            }
            switch method {
            case .ask: askedMethod = (first, target.variants)
            case .builtIn: queue(wanted)
            case .external: sendOutside(first, target.variants)
            }
        }
    }

    private func queue(_ episodes: [Episode], remark: String = "") {
        if UserDefaults.standard.integer(forKey: DownloadPreferenceKey.quality) == StreamQualityPick.ask {
            askedDownload = episodes
        } else {
            add(episodes, quality: nil, remark: remark)
        }
    }

    private func sendOutside(_ episode: Episode, _ variants: [StreamVariant]) {
        let wanted = UserDefaults.standard.integer(forKey: DownloadPreferenceKey.quality)
        if wanted == StreamQualityPick.ask {
            askedLinkVariants = variants
            askedDownload = [episode]
        } else {
            share(variants, quality: wanted)
        }
    }

    private func share(_ variants: [StreamVariant], quality: Int) {
        sharedLink = StreamQualityPick.pick(variants, wanted: quality).map { SharedLink(url: $0.url) }
    }

    /// A second dialog asked for while the first is still closing never appears.
    private func afterDialog(_ action: @escaping @MainActor () -> Void) {
        Task { @MainActor in
            try? await Task.sleep(for: .milliseconds(400))
            action()
        }
    }

    private func add(_ episodes: [Episode], quality: Int?, remark: String = "") {
        let added = EpisodeDownloadCenter.shared.enqueue(release: release, episodes: episodes, quality: quality)
        notice = EpisodeNotice(title: "Загрузки",
                               message: (added > 0 ? "Добавлено серий: \(added)." : "Эти серии уже есть в загрузках.") + remark,
                               offersDownloads: true)
    }

    private static let askedQualities = [(StreamQualityPick.highest, "Максимально доступное"),
                                         (StreamQualityPick.lowest, "Минимально доступное"),
                                         (360, "360p"), (480, "480p"), (720, "720p"), (1080, "1080p")]

    private func reportEpisode(_ episode: Episode) {
        guard viewer == env.session.viewerKey else { return }
        guard let account = viewer?.account else { env.session.isPresentingAuth = true; return }
        report = ProfileReportPresentation(kind: .episode, entityID: episode.id,
                                           title: "\(release.displayTitle), \(episode.displayName)",
                                           account: account, episode: episode)
    }

    @ViewBuilder
    private func content(_ model: EpisodePickerViewModel) -> some View {
        VStack(spacing: 0) {
            if model.sources.count > 1 {
                ScrollViewReader { proxy in
                    ScrollView(.horizontal, showsIndicators: false) {
                        HStack(spacing: 10) {
                            ForEach(model.sources) { source in
                                let isSelected = model.selectedSource?.id == source.id
                                Button { selectSource(source, model: model) } label: {
                                    HStack(spacing: 5) {
                                        SelectionLabel(title: source.displayName, isSelected: isSelected, style: .subheadline)
                                        // Only these can go to the built-in player.
                                        if model.hasDirectStream(source) {
                                            Image(systemName: "play.circle.fill").font(.ax(.caption))
                                        }
                                    }
                                    .padding(.horizontal, 14)
                                    .padding(.vertical, 9)
                                    .frame(minHeight: 44)
                                    .background {
                                        SelectionChipBackground(isSelected: isSelected, shape: Capsule(),
                                                                color: Theme.accent.opacity(0.22), namespace: sourceHighlight)
                                    }
                                    .foregroundStyle(isSelected ? Theme.accent : .primary)
                                    .contentShape(Capsule())
                                }
                                .buttonStyle(.plain)
                                .onKeyPress(.return) { selectSource(source, model: model, fromKeyboard: true); return .handled }
                                .onKeyPress(.space) { selectSource(source, model: model, fromKeyboard: true); return .handled }
                                .accessibilityAddTraits(isSelected ? [.isSelected] : [])
                                .id(source.id)
                            }
                        }
                        // The async model owns selection/data. Animate only the
                        // strip, and only when it publishes the explicit target.
                        .animation(sourceMotion.animation(for: model.selectedSource?.id, policy: motion), value: model.selectedSource?.id)
                        .padding(.horizontal)
                        .padding(.vertical, 10)
                    }
                    .onAppear {
                        if let id = model.selectedSource?.id { proxy.scrollTo(id, anchor: .center) }
                    }
                    .onChange(of: model.selectedSource?.id) { _, id in
                        guard id == model.selectedSource?.id else { return }
                        if let id {
                            motion.perform(animated: sourceMotion.shouldAnimate(id)) { proxy.scrollTo(id, anchor: .center) }
                        }
                        sourceMotion.complete(id)
                    }
                }
                Divider()
            }

            if model.isLoadingEpisodes && model.episodes.isEmpty {
                ProgressView().frame(maxWidth: .infinity).padding(.vertical, 60)
                Spacer()
            } else if model.episodes.isEmpty {
                StatusMessageView(
                    title: "Нет серий",
                    message: model.errorMessage ?? "В этом варианте пока нет серий",
                    systemImage: "film"
                )
            } else {
                List {
                    Section {
                        Text(type.displayName)
                            .font(.ax(.largeTitle, .bold))
                            .foregroundStyle(.primary)
                            .listRowSeparator(.hidden)

                        if isHintVisible { hint }
                    }

                    ForEach(model.episodes) { episode in
                        episodeRow(episode, model: model)
                    }
                }
                .listStyle(.plain)
            }
        }
    }

    private func selectSource(_ source: EpisodeSource, model: EpisodePickerViewModel, fromKeyboard: Bool = false) {
        guard model.hasCurrentViewer, model.sources.contains(where: { $0.id == source.id }), !sourceMotion.isPending(source.id),
               model.selectedSource?.id != source.id || sourceMotion.hasPendingSelection else { return }
        sourceMotion.register(source.id, fromKeyboard: fromKeyboard)
        sourceSelectionTask?.cancel()
        sourceSelectionTask = Task { await model.select(source: source) }
    }

    private func hideHint(fromKeyboard: Bool = false) {
        guard isHintVisible else { return }
        motion.perform(animated: !fromKeyboard, using: .default) { isHintVisible = false }
    }

    private var hint: some View {
        HStack(alignment: .top, spacing: 12) {
            Text(Self.hintText)
                .font(.ax(.subheadline))
                .foregroundStyle(.secondary)
                .fixedSize(horizontal: false, vertical: true)
            Button { hideHint() } label: {
                Image(systemName: "xmark.circle")
                    .font(.ax(.title3))
                    .foregroundStyle(.secondary)
            }
            .buttonStyle(.plain)
            .onKeyPress(.return) { hideHint(fromKeyboard: true); return .handled }
            .onKeyPress(.space) { hideHint(fromKeyboard: true); return .handled }
        }
        .padding(16)
        .overlay(RoundedRectangle(cornerRadius: 14, style: .continuous).stroke(.quaternary, lineWidth: 1))
        .listRowSeparator(.hidden)
    }

    /// The download control of one row: an arrow, the progress, or a filled tick.
    private func downloadButton(_ episode: Episode) -> some View {
        let record = EpisodeDownloadCenter.shared.record(releaseID: release.id, episodeNumber: episode.position ?? 0)
        return Button {
            if record == nil || record?.state == .failed {
                requestDownload([episode], empty: "У этой серии нет номера, скачать её нельзя.")
            } else {
                showsDownloads = true
            }
        } label: {
            Group {
                switch record?.state {
                case .downloading?: ProgressView(value: record?.progress ?? 0).progressViewStyle(.circular)
                case .queued?: Image(systemName: "clock")
                case .finished?: Image(systemName: "arrow.down.circle.fill")
                case .failed?: Image(systemName: "exclamationmark.circle")
                case nil: Image(systemName: "arrow.down.circle")
                }
            }
            .font(.ax(.title3))
            .foregroundStyle(record?.state == .finished ? Theme.accent : Color.secondary)
            .frame(width: 36, height: 44)
            .contentShape(Rectangle())
        }
        .buttonStyle(.borderless)
        .accessibilityLabel(record?.state == .finished ? "Серия скачана" : "Загрузить")
    }

    private func episodeRow(_ episode: Episode, model: EpisodePickerViewModel) -> some View {
        HStack(spacing: 4) {
            Button {
                launcher?.open(episode)
            } label: {
                HStack(spacing: 12) {
                    VStack(alignment: .leading, spacing: 3) {
                        Text(episode.displayName)
                            .font(.ax(.title3))
                            .foregroundStyle(episode.isWatched == true ? .secondary : .primary)
                        HStack(spacing: 8) {
                            if episode.isFiller == true {
                                Text("филлер")
                                    .font(.ax(.caption2))
                                    .padding(.horizontal, 6).padding(.vertical, 2)
                                    .background(Color.primary.opacity(0.08), in: Capsule())
                            }
                            if let quality = episode.quality, quality > 0 {
                                Text("\(quality)p").font(.ax(.caption)).foregroundStyle(.secondary)
                            }
                            if episode.isEmbed {
                                Label("плеер источника", systemImage: "globe")
                                    .labelStyle(.compact)
                                    .font(.ax(.caption))
                                    .foregroundStyle(.secondary)
                            }
                            if let resume = episode.resumePosition, resume > 1 {
                                Label(Format.duration(resume), systemImage: "arrow.clockwise")
                                    .labelStyle(.compact)
                                    .font(.ax(.caption))
                                    .foregroundStyle(Theme.accent)
                            }
                        }
                    }
                    Spacer(minLength: 0)
                }
                .contentShape(Rectangle())
            }
            .buttonStyle(.plain)

            // Watched first, set apart from the download and the menu.
            Button {
                Task { await model.markWatched(episode, watched: !(episode.isWatched ?? false)) }
            } label: {
                Image(systemName: episode.isWatched == true ? "checkmark.circle.fill" : "checkmark.circle")
                    .font(.ax(.title3))
                    .foregroundStyle(episode.isWatched == true ? Theme.accent : Color.secondary)
                    .frame(width: 36, height: 44)
                    .contentShape(Rectangle())
            }
            .buttonStyle(.borderless)
            .accessibilityLabel(episode.isWatched == true ? "Снять пометку «Просмотрено»" : "Отметить просмотренной")
            .padding(.trailing, 12)

            downloadButton(episode)

            // The Android row keeps a per-episode overflow next to it.
            Menu {
                Button {
                    Task { await model.markWatched(episode, watched: !(episode.isWatched ?? false)) }
                } label: {
                    Label(
                        episode.isWatched == true ? "Снять пометку «Просмотрено»" : "Отметить просмотренной",
                        systemImage: episode.isWatched == true ? "xmark.circle" : "checkmark.circle"
                    )
                }
                Button {
                    requestDownload([episode], empty: "У этой серии нет номера, скачать её нельзя.")
                } label: {
                    Label("Скачать", systemImage: "arrow.down.circle")
                }
                Button(role: .destructive) { reportEpisode(episode) } label: {
                    ReportMenuLabel()
                }
            } label: {
                Image(systemName: "ellipsis")
                    .foregroundStyle(.secondary)
                    .frame(width: 30, height: 44)
                    .contentShape(Rectangle())
            }
            .menuOrder(.fixed)
        }
        .swipeActions(edge: .trailing) {
            Button {
                Task { await model.markWatched(episode, watched: !(episode.isWatched ?? false)) }
            } label: {
                Label(
                    episode.isWatched == true ? "Не просмотрено" : "Просмотрено",
                    systemImage: episode.isWatched == true ? "xmark.circle" : "checkmark.circle"
                )
            }
            .tint(Theme.accent)
        }
    }
}

private struct EpisodeNotice: Identifiable {
    let id = UUID()
    let title: String
    let message: String
    var offersDownloads = false
}

private struct SharedLink: Identifiable {
    let url: URL
    var id: URL { url }
}

/// The system share sheet, which is how a link reaches another downloader.
private struct ActivitySheet: UIViewControllerRepresentable {
    let items: [Any]

    func makeUIViewController(context: Context) -> UIActivityViewController {
        UIActivityViewController(activityItems: items, applicationActivities: nil)
    }

    func updateUIViewController(_ controller: UIActivityViewController, context: Context) { }
}
