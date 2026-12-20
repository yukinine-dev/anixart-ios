import SwiftUI

private struct PullRefreshingKey: EnvironmentKey {
    static let defaultValue = false
}

extension EnvironmentValues {
    /// True while the system's pull-to-refresh spinner is on screen.
    var isPullRefreshing: Bool {
        get { self[PullRefreshingKey.self] }
        set { self[PullRefreshingKey.self] = newValue }
    }
}

@MainActor
private struct PullToRefresh: ViewModifier {
    let action: @MainActor () async -> Void
    @State private var isRefreshing = false

    func body(content: Content) -> some View {
        content
            .environment(\.isPullRefreshing, isRefreshing)
            .refreshable { await refresh() }
    }

    private func refresh() async {
        isRefreshing = true
        defer { isRefreshing = false }
        // A task of its own: SwiftUI cancels the pull task when the page re-renders,
        // which the line above does at once.
        await Task { await action() }.value
    }
}

extension View {
    /// `refreshable`, and the page's own loading spinner steps aside meanwhile.
    @MainActor
    func pullToRefresh(_ action: @escaping @MainActor () async -> Void) -> some View {
        modifier(PullToRefresh(action: action))
    }
}

/// The spinner a page draws while it loads. Hidden, but keeping its place, during a pull.
struct LoadingSpinner: View {
    @Environment(\.isPullRefreshing) private var isPullRefreshing

    var body: some View {
        ProgressView().opacity(isPullRefreshing ? 0 : 1)
    }
}
