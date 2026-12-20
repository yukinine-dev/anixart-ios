import SwiftUI
import AnixartKit

@MainActor
struct FeedView: View {
    var searchRequest = 0
    @Environment(AppEnvironment.self) private var env
    @State private var model: FeedViewModel?
    /// The feed opens on «Моя лента», as on Android.
    @State private var selection: FeedTab = .my
    @State private var headerHidden = false
    /// «Написать» comes with the drag back up and leaves with the drag down.
    @State private var showsWrite = false
    /// A type-erased path: a path of feed routes only would silently ignore the other
    /// links of the pages opened from here, comments among them.
    @State private var path = NavigationPath()
    @State private var showsSearch = false
    @State private var showsSettings = false
    @State private var onlySubscribedManaged = false
    @Environment(\.accessibilityReduceMotion) private var reduceMotion
    @AppStorage(DeviceAppearancePreferenceKey.resourceSaving) private var resourceSaving = false
    @Namespace private var tabIndicator
    @State private var selectionMotion = SelectionMotionIntent<FeedTab>()
    private var motion: AppMotionPolicy { AppMotionPolicy(reduceMotion: reduceMotion, resourceSaving: resourceSaving) }

    var body: some View {
        NavigationStack(path: $path) {
            VStack(spacing: 0) {
                BrowsingHeader(onSettings: { showsSettings = true })
                    .collapsible(headerHidden)
                HStack(spacing: 0) { tabs.floatingStrip(); Spacer(minLength: 0) }
                Group {
                    if let model, model.hasCurrentViewer {
                        if model.viewer.account == nil {
                            SignInPromptView()
                        } else {
                            content(model)
                        }
                    } else { ProgressView().frame(maxWidth: .infinity, maxHeight: .infinity) }
                }
                .transaction {
                    if selectionMotion.shouldAnimate(selection) {
                        $0.animation = nil; $0.disablesAnimations = true
                    }
                }
            }
            .collapsesHeader($headerHidden)
            .onChange(of: headerHidden) { _, hidden in showsWrite = !hidden }
            .overlay(alignment: .bottomTrailing) {
                if let model, model.hasCurrentViewer, model.viewer.account != nil {
                    FeedWriteButton(viewer: model.viewer, isShown: showsWrite && selection != .managed) {
                        await model.fresh.reload()
                        await model.my.reload()
                    }
                    .animation(reduceMotion ? nil : .snappy(duration: 0.25), value: showsWrite)
                }
            }
            .marksTabRoot()
            .onChange(of: searchRequest) { _, _ in showsSearch = true }
            .toolbar(.hidden, for: .navigationBar)
            .navigationDestination(for: FeedRouteContext.self) { context in
                if let model { FeedDestinationView(context: context, actions: model.actions) }
            }
            .navigationDestination(isPresented: $showsSearch) {
                if let model { FeedSearchView(viewer: model.viewer, actions: model.actions) }
            }
            .popupSheet(isPresented: $showsSettings) { SettingsView() }
            .task(id: env.session.viewerKey) {
                if model?.viewer != env.session.viewerKey {
                    model = FeedViewModel(session: env.session)
                    if selection == .managed, !env.session.isSignedIn { selection = .my }
                    onlySubscribedManaged = false
                }
            }
            .task(id: loadKey) { await model?.load(selection) }
            .onChange(of: model?.actions.membershipRevision) { _, revision in
                if let revision, revision > 0 { Task { await model?.rebaseAfterMembershipChange() } }
            }
            .onChange(of: env.session.viewerKey) { _, _ in path = NavigationPath(); showsSearch = false; selectionMotion.reset() }
        }
    }

    private var loadKey: FeedLoadKey { FeedLoadKey(viewer: model?.viewer, tab: selection, onlySubscribed: onlySubscribedManaged) }

    private var tabRow: some View {
        HStack(spacing: 4) {
            ForEach(FeedTab.visibleTabs(signedIn: env.session.isSignedIn)) { tab in
                Button { select(tab) } label: {
                    Group {
                        if tab == .managed { Image(systemName: "star").font(.ax(.title3)) }
                        else { SelectionLabel(title: tab.title, isSelected: selection == tab) }
                    }
                    .foregroundStyle(selection == tab ? Color.primary : Color.secondary)
                    .padding(.horizontal, 18).padding(.vertical, 10)
                    .background {
                        SelectionChipBackground(isSelected: selection == tab, shape: Capsule(),
                                                color: Theme.accent.opacity(0.3), namespace: tabIndicator)
                    }
                    .fixedSize().contentShape(Capsule())
                }
                .buttonStyle(.plain)
                .onKeyPress(.return) { select(tab, fromKeyboard: true); return .handled }
                .onKeyPress(.space) { select(tab, fromKeyboard: true); return .handled }
                .accessibilityLabel(tab.title)
                .accessibilityAddTraits(selection == tab ? [.isSelected] : [])
                .id(tab)
            }
        }
        .padding(4)
    }

    /// The panel hugs its tabs while they fit and scrolls once they do not.
    private var tabs: some View {
        ViewThatFits(in: .horizontal) {
            tabRow
            ScrollViewReader { proxy in
                ScrollView(.horizontal, showsIndicators: false) { tabRow }
                    .onAppear { proxy.scrollTo(selection, anchor: .center) }
                    .onChange(of: selection) { _, tab in
                        guard tab == selection else { return }
                        motion.perform(animated: selectionMotion.shouldAnimate(tab)) { proxy.scrollTo(tab, anchor: .center) }
                        selectionMotion.complete(tab)
                    }
            }
        }
    }

    private func select(_ tab: FeedTab, fromKeyboard: Bool = false) {
        guard selection != tab else { return }
        selectionMotion.register(tab, fromKeyboard: fromKeyboard)
        motion.perform(animated: !fromKeyboard) { selection = tab }
    }

    @ViewBuilder
    private func content(_ model: FeedViewModel) -> some View {
        switch selection {
        case .my:
            // Without subscriptions the suggestions say it all; no second «empty» notice.
            FeedTimelineView(model: model.my, actions: model.actions, isActive: selection == .my,
                             showsEmptyState: model.subscriptionCount.value?.subscriptionCount != 0) {
                myHeader(model)
            }
        case .fresh:
            FeedTimelineView(model: model.fresh, actions: model.actions, isActive: selection == .fresh) { EmptyView() }
        case .managed:
            VStack(spacing: 0) {
                // With nothing to manage only the empty notice is shown, without this row.
                if !model.managed.paginator.items.isEmpty {
                HStack {
                    Text("Управляемые").font(.ax(.headline))
                    Spacer()
                    Picker("Фильтр", selection: Binding(get: { onlySubscribedManaged }, set: { value in
                        onlySubscribedManaged = value
                        model.setManagedFilter(onlySubscribed: value)
                    })) {
                        Text("Все каналы").tag(false)
                        Text("Только с подпиской").tag(true)
                    }.pickerStyle(.menu)
                }.padding(.horizontal).padding(.vertical, 8)
                }
                FeedChannelListContent(model: model.managed, actions: model.actions, observesMembershipChanges: false)
            }
        }
    }

    private func myHeader(_ model: FeedViewModel) -> some View {
        VStack(alignment: .leading, spacing: 12) {
            // Without subscriptions Android shows neither this row nor its date filter.
            if !model.subscriptions.paginator.items.isEmpty {
                HStack {
                    NavigationLink(value: FeedRouteContext(route: .subscriptions, viewer: model.viewer)) {
                        Label("Мои подписки", systemImage: "person.2")
                    }.buttonStyle(.plain)
                    Spacer()
                    FeedDateFilterButton(model: model.my)
                }.font(.ax(.subheadline)).padding(.horizontal)
            }
            if model.subscriptions.paginator.items.isEmpty, let error = model.subscriptions.paginator.errorMessage {
                StatusMessageView(title: "Не удалось загрузить подписки", message: error, retry: { await model.subscriptions.reload() })
            } else if !model.subscriptions.paginator.items.isEmpty {
                ScrollView(.horizontal, showsIndicators: false) {
                    HStack(alignment: .top, spacing: 16) {
                        Button { model.my.apply(filter: FeedFilter(date: model.my.filter.date)) } label: {
                            VStack(spacing: 6) {
                                Image(systemName: "rectangle.stack").frame(width: 52, height: 52).background(.quaternary, in: Circle())
                                Text("Все").font(.ax(.caption))
                            }.frame(width: 76).contentShape(Rectangle())
                        }.buttonStyle(.plain)
                        ForEach(model.subscriptions.paginator.items) { channel in
                            Button { model.my.apply(filter: FeedFilter(channelID: channel.id, date: model.my.filter.date)) } label: {
                                VStack(spacing: 6) {
                                    Avatar(url: AnixartURL.image(channel.avatar), size: 52)
                                        .overlay { Circle().strokeBorder(model.my.filter.channelID == channel.id ? Color.primary : .clear, lineWidth: 2) }
                                    Text(channel.title ?? "Канал").font(.ax(.caption)).lineLimit(1)
                                }.frame(width: 76).contentShape(Rectangle())
                            }.buttonStyle(.plain)
                        }
                    }.padding(.horizontal)
                }
            }
            if model.subscriptionCount.value?.subscriptionCount == 0, model.subscriptionCount.errorMessage == nil,
               model.subscriptions.paginator.items.isEmpty {
                VStack(spacing: 12) {
                    StickerView(name: "sticker_7", size: 170)
                    Text("Ой, а подписок-то нет!").font(.ax(.title3, .semibold))
                    Text("Но ничего страшного, Вы можете подписаться на популярные каналы из списка ниже")
                        .font(.ax(.title3)).foregroundStyle(.secondary).multilineTextAlignment(.center)
                }
                .frame(maxWidth: .infinity).padding(.horizontal, 24).padding(.vertical, 32)
                OverviewDivider()
                FeedChannelRows(channels: model.recommendations.paginator.items, viewer: model.viewer, actions: model.actions)
                if let error = model.recommendations.paginator.errorMessage {
                    StatusMessageView(title: "Не удалось загрузить каналы", message: error, retry: { await model.recommendations.reload() })
                }
            }
        }.padding(.vertical, 12)
    }
}

@MainActor
struct FeedTimelineView<Header: View>: View {
    @Environment(\.scenePhase) private var scenePhase
    let model: FeedTimelineModel
    let actions: FeedActionsModel
    let isActive: Bool
    var showsEmptyState = true
    @ViewBuilder var header: Header

    var body: some View {
        ScrollView {
            LazyVStack(alignment: .leading, spacing: 16) {
                header
                if let error = actions.errorMessage {
                    Text(error).font(.ax(.subheadline)).foregroundStyle(.red).padding(.horizontal)
                }
                PaginatedContent(paginator: model.paginator, emptyTitle: "Похоже, нет ни одной записи",
                                 showsEmptyState: showsEmptyState) { article in
                    FeedArticleRow(source: article, actions: actions)
                }
                if let error = model.updateError {
                    StatusMessageView(title: "Не удалось проверить новые записи", message: error, retry: { await model.checkForUpdates() })
                }
            }
        }
        .pullToRefresh { await model.reload() }
        // Android floats «Новые записи» over the top of the list as a pale pill.
        .overlay(alignment: .top) {
            if model.hasNewArticles {
                Button { Task { await model.reload() } } label: {
                    Label("Новые записи", systemImage: "arrow.up")
                        .font(.ax(.subheadline, .medium))
                        .foregroundStyle(.black)
                        .padding(.horizontal, 22)
                        .padding(.vertical, 12)
                        .background(Color.white.opacity(0.94), in: Capsule())
                        .shadow(color: .black.opacity(0.25), radius: 8, y: 2)
                }
                .buttonStyle(.plain)
                .padding(.top, 12)
                .transition(.move(edge: .top).combined(with: .opacity))
            }
        }
        .animation(.easeOut(duration: 0.2), value: model.hasNewArticles)
        .task(id: ObjectIdentifier(model.paginator)) { if model.hasCurrentViewer { await model.paginator.loadFirstPageIfNeeded() } }
        .task(id: "\(isActive)-\(scenePhase == .active)") {
            guard isActive, scenePhase == .active, model.kind == .fresh else { return }
            while !Task.isCancelled, model.hasCurrentViewer {
                // Counted from the last check, so opening a record does not start the wait over.
                do { try await Task.sleep(for: .seconds(model.secondsUntilUpdateCheck())) } catch { return }
                await model.checkForUpdates()
            }
        }
    }
}

private struct FeedLoadKey: Equatable {
    let viewer: ProfileViewerKey?
    let tab: FeedTab
    let onlySubscribed: Bool
}

@MainActor
private struct FeedDateFilterButton: View {
    let model: FeedTimelineModel

    var body: some View {
        Menu {
            Picker("Период", selection: Binding(get: { model.filter.period }, set: { period in
                model.apply(filter: FeedFilter(channelID: model.filter.channelID, date: period.rawValue))
            })) {
                ForEach(FeedDatePeriod.allCases) { Text($0.title).tag($0) }
            }
        } label: {
            // The default period is not spelled out beside «Мои подписки».
            if model.filter.period == .latest {
                Image(systemName: "calendar").frame(width: 32, height: 32).accessibilityLabel("Период")
            } else {
                Label(model.filter.period.title, systemImage: "calendar")
            }
        }
        .buttonStyle(.plain)
    }
}
