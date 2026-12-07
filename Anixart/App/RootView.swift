import SwiftUI
import UIKit
import AnixartKit

@MainActor
struct RootView: View {
    @Environment(AppEnvironment.self) private var env
    @State private var selection: Tab = RootView.initialTab()
    @AppStorage(DeviceAppearancePreferenceKey.hidesTabLabels) private var hidesTabLabels = false
    @State private var homeNavigationRevision = 0
    /// Sections are built when first opened and then kept, so each keeps its place.
    @State private var visited: Set<Tab> = []
    /// Grows each time the search button is tapped in that section.
    @State private var searchRequests: [Tab: Int] = [:]
    /// Sections whose first page is covered by a pushed one.
    @State private var coveredRoots: Set<Tab> = []
    /// Open pages of each section that show no bottom bar.
    @State private var barlessPages: [Tab: Set<UUID>] = [:]
    @State private var isKeyboardShown = false
    /// False after installing and after signing out: the start page then stays until
    /// «Пропустить» or a sign-in.
    @AppStorage("onboarding.welcomeShown") private var welcomeShown = false
    @Environment(\.scenePhase) private var scenePhase

    enum Tab: Hashable, CaseIterable {
        // Four root sections (the beta moved Профиль behind the avatar); search and catalogue
        // browsing are opened from the top panel, never from an additional root tab.
        case home, discover, bookmarks, feed

        var title: String {
            switch self {
            case .home: return "Главная"
            case .discover: return "Обзор"
            case .bookmarks: return "Закладки"
            case .feed: return "Лента"
            }
        }

        var systemImage: String {
            switch self {
            case .home: return "house"
            case .discover: return "safari"
            case .bookmarks: return "bookmark"
            case .feed: return "rectangle.topthird.inset.filled"
            }
        }
    }

    /// An explicit launch route wins; otherwise the section chosen in Настройки.
    static func initialTab() -> Tab {
        let route = LaunchScreen.current
        if route != .home { return route.tab }
        switch UserDefaults.standard.string(forKey: DeviceAppearancePreferenceKey.launchTab) {
        case "discover": return .discover
        case "bookmarks": return .bookmarks
        case "feed": return .feed
        default: return .home
        }
    }

    var body: some View {
        Group {
            switch LaunchScreen.current {
            case .release(let id):
                NavigationStack { ReleaseDetailView(releaseID: id) }
            case .randomRelease:
                NavigationStack { RandomReleaseScreen() }
            case .player(let id):
                PlayerSmokeScreen(releaseID: id)
            case .kodik(let id):
                KodikProbeScreen(releaseID: id)
            case .profile where env.session.currentProfileID == nil:
                NavigationStack { SampleProfileScreen() }
            case .profile:
                NavigationStack { ProfileTabView() }
            default:
                tabs
            }
        }
        .environment(\.returnToHome, homeAction)
        // The only way the sign-in page is shown. Two presentations of it (a cover and a
        // sheet) could close at once and leave the screen black.
        .fullScreenCover(isPresented: showsAuth) {
            SignInFlowView()
        }
        .sheet(isPresented: showsTappedNotifications) {
            NavigationStack { NotificationsView() }
        }
        .onChange(of: env.session.isSignedIn) { _, signedIn in
            if signedIn { welcomeShown = true; return }
            BackgroundNotifications.forgetAccount()
            // After signing out, once the pages under it have finished closing.
            Task { @MainActor in
                try? await Task.sleep(for: .milliseconds(600))
                if !env.session.isSignedIn { welcomeShown = false }
            }
        }
        .onChange(of: scenePhase, initial: true) { _, phase in
            ScreenDiagnostics.shared.setActive(phase == .active)
            if phase == .background { BackgroundNotifications.schedule() }
            if phase == .active { ScreenDiagnostics.shared.snapshot("app became active", after: 2) }
        }
        .anixartAppearance()
        .anixartColorScheme()
    }

    /// Any screen that needs a session asks through the session object; the start page
    /// asks by itself. Launch routes are for the CI screenshots and must open their
    /// screen.
    private var showsAuth: Binding<Bool> {
        Binding(get: {
            env.session.isPresentingAuth
                || (!welcomeShown && !env.session.isSignedIn && LaunchScreen.current == .home)
        }, set: { isShown in
            guard !isShown else { return }
            env.session.isPresentingAuth = false
            env.session.asksBeforeSignIn = false
            welcomeShown = true
        })
    }

    /// A tapped notification waits until there is an account and no sign-in page.
    private var showsTappedNotifications: Binding<Bool> {
        Binding(get: {
            NotificationTapRoute.shared.isRequested && env.session.isSignedIn && !showsAuth.wrappedValue
        }, set: { isShown in
            if !isShown { NotificationTapRoute.shared.isRequested = false }
        })
    }

    /// All sections share one place; the bar below them is the app's own.
    private var tabs: some View {
        ZStack {
            ForEach(Tab.allCases, id: \.self) { tab in
                if tab == selection || visited.contains(tab) {
                    tabContent(tab)
                        .environment(\.tabRootReport, TabRootReport(set: { isShown in
                            if isShown { coveredRoots.remove(tab) } else { coveredRoots.insert(tab) }
                        }, hidesBar: { page, hides in
                            if hides { barlessPages[tab, default: []].insert(page) } else { barlessPages[tab]?.remove(page) }
                        }))
                        .opacity(tab == selection ? 1 : 0)
                        .zIndex(tab == selection ? 1 : 0)
                        .allowsHitTesting(tab == selection)
                        .accessibilityHidden(tab != selection)
                }
            }
        }
        .frame(maxWidth: .infinity, maxHeight: .infinity)
        // The glass floats over the page. Room for it is added to every section's
        // navigation stack (`marksTabRoot`): a SwiftUI inset out here does not reach
        // the pages inside one.
        .overlay(alignment: .bottom) {
            if !isKeyboardShown, barlessPages[selection, default: []].isEmpty {
                BottomBar(selection: $selection, hidesLabels: hidesTabLabels,
                          showsSearch: !coveredRoots.contains(selection),
                          onReselect: { TabReselect.perform() },
                          onSearch: { searchRequests[selection, default: 0] += 1 })
            }
        }
        .background(SwipeBackInstaller().frame(width: 0, height: 0))
        .onAppear { visited.insert(selection) }
        .onChange(of: selection) { previous, current in
            visited.insert(previous)
            visited.insert(current)
        }
        .onReceive(NotificationCenter.default.publisher(for: UIResponder.keyboardWillShowNotification)) { _ in
            isKeyboardShown = true
        }
        .onReceive(NotificationCenter.default.publisher(for: UIResponder.keyboardWillHideNotification)) { _ in
            isKeyboardShown = false
        }
    }

    private var homeAction: RootHomeAction? {
        switch LaunchScreen.current {
        case .release, .randomRelease, .player, .kodik: return nil
        case .profile where env.session.currentProfileID == nil: return nil
        default:
            return RootHomeAction {
                homeNavigationRevision += 1
                selection = .home
            }
        }
    }

    @ViewBuilder
    private func tabContent(_ tab: Tab) -> some View {
        switch tab {
        case .home: HomeView(searchRequest: searchRequests[.home, default: 0]).id(homeNavigationRevision)
        case .discover: DiscoverView(searchRequest: searchRequests[.discover, default: 0])
        case .bookmarks: BookmarksView(searchRequest: searchRequests[.bookmarks, default: 0])
        case .feed: FeedView(searchRequest: searchRequests[.feed, default: 0])
        }
    }
}

/// Which screen to open on launch.
///
/// Normally `.home`. CI passes `-anixart-screen <name>` so the smoke test can
/// photograph a screen other than the one the app starts on -- there is no UI
/// automation in the workflow, and a screenshot is the only check that a screen
/// actually renders against live data.
enum LaunchScreen: Equatable {
    case home
    case profile
    case feed
    /// The first section with the settings popup open.
    case settings
    case release(Int)
    /// `release` with no id: the smoke test does not know a live release id, so
    /// the app asks the server for one.
    case randomRelease
    /// Resolves an episode and opens the built-in player on it, so the smoke
    /// test checks playback rather than only that the code compiles.
    case player(Int)
    /// Loads a Kodik episode through the advert screen and logs what the page
    /// played. The stream is not in that page's HTML, so this is the only way to
    /// measure it.
    case kodik(Int)

    static let current: LaunchScreen = {
        let arguments = ProcessInfo.processInfo.arguments
        guard let index = arguments.firstIndex(of: "-anixart-screen"),
              arguments.indices.contains(index + 1)
        else { return .home }

        let value = arguments[index + 1]
        switch value {
        case "profile": return .profile
        case "feed": return .feed
        case "settings": return .settings
        // Retire the old diagnostic route without resurrecting a nonexistent tab.
        case "catalog": return .home
        case "release": return .randomRelease
        // «Киберпанк: Бегущие по краю», the release the CI probe showed lists an
        // AniLibria hosting.
        case "player": return .player(18846)
        case "kodik": return .kodik(18846)
        default:
            if value.hasPrefix("release:"), let id = Int(value.dropFirst("release:".count)) {
                return .release(id)
            }
            if value.hasPrefix("player:"), let id = Int(value.dropFirst("player:".count)) {
                return .player(id)
            }
            if value.hasPrefix("kodik:"), let id = Int(value.dropFirst("kodik:".count)) {
                return .kodik(id)
            }
            return .home
        }
    }()

    var tab: RootView.Tab {
        switch self {
        case .profile: return .home
        case .feed: return .feed
        default: return .home
        }
    }
}

/// Opens a random release's detail, never a player. Used by Обзор and CI's
/// `-anixart-screen release` smoke route; a failure has an explicit retry.
@MainActor
struct RandomReleaseScreen: View {
    @Environment(AppEnvironment.self) private var env
    @State private var model: RandomReleaseViewModel?

    var body: some View {
        Group {
            if let model, !model.hasCurrentViewer {
                ProfileViewerNotice(viewer: model.viewer)
            } else if let model, let release = model.release {
                ReleaseDetailView(releaseID: release.id, preloaded: release, viewer: model.viewer).id(release.id)
            } else if let model, let error = model.errorMessage {
                StatusMessageView(title: "Не удалось выбрать релиз", message: error,
                                  systemImage: "wifi.exclamationmark", retry: { await model.load() })
            } else {
                ProgressView()
            }
        }
        .overlay(alignment: .bottomTrailing) {
            if let model, model.hasCurrentViewer, model.release != nil {
                Button {
                    model.invalidate()
                    Task { await model.load() }
                } label: {
                    Label("Еще случайный", systemImage: "shuffle")
                        .font(.ax(.subheadline, .semibold))
                        .padding(.horizontal, 16)
                        .padding(.vertical, 12)
                        .background(Theme.accent, in: Capsule())
                        .foregroundStyle(.white)
                        .shadow(color: .black.opacity(0.3), radius: 8, y: 3)
                }
                .buttonStyle(.plain)
                .padding(.trailing, 16)
                .padding(.bottom, 24)
            }
        }
        .task {
            if model == nil { model = RandomReleaseViewModel(session: env.session) }
            if model?.release == nil { await model?.load() }
        }
        .toolbar(.visible, for: .navigationBar)
        .onChange(of: env.session.viewerKey) { _, current in if model?.viewer != current { model?.invalidate() } }
    }
}

/// Someone's public profile, for the smoke test only: CI has no credentials, so
/// the Профиль tab would photograph the sign-in prompt rather than the screen
/// this is meant to check. Reached only through `-anixart-screen profile`.
@MainActor
struct SampleProfileScreen: View {
    @Environment(AppEnvironment.self) private var env
    @State private var profileID: Int?

    var body: some View {
        Group {
            if let profileID {
                ProfileView(profileID: profileID)
            } else {
                ProgressView()
            }
        }
        .task {
            guard profileID == nil else { return }
            let page = try? await env.client.send(CatalogEndpoints.searchProfiles("a", page: 0))
            profileID = page?.content?.first?.id
        }
    }
}
