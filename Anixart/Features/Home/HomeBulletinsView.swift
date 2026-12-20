import SwiftUI
import AnixartKit

/// Server announcements can link to seasonal pages without shipping another app.
@MainActor
struct HomeBulletinsView: View {
    @Environment(AppEnvironment.self) private var env
    @Environment(\.scenePhase) private var scenePhase
    @Environment(\.openURL) private var openURL
    @State private var bulletins: [HomeBulletin] = []
    @State private var dismissed: Set<Int> = []
    @State private var information: String?
    @State private var loadedViewer: ProfileViewerKey?

    var body: some View {
        VStack(alignment: .leading, spacing: 12) {
            if loadedViewer == env.session.viewerKey {
                ForEach(bulletins.filter { !dismissed.contains($0.id) }) { bulletin in
                    VStack(alignment: .leading, spacing: 10) {
                        HStack(alignment: .top) {
                            if let title = bulletin.title { Text(title).font(.ax(.headline)) }
                            Spacer(minLength: 0)
                            if bulletin.dismissible != false {
                                Button { dismissed.insert(bulletin.id) } label: { Image(systemName: "xmark") }
                                    .accessibilityLabel("Скрыть объявление")
                            }
                        }
                        if let text = bulletin.text { Text(text).font(.ax(.subheadline)) }
                        if let action = bulletin.action { actionLink(action, title: "Открыть") }
                        ForEach(Array((bulletin.buttons ?? []).enumerated()), id: \.offset) { _, button in
                            actionLink(button.action, title: button.text)
                        }
                    }
                    .padding(16)
                    .background(Color.primary.opacity(0.06), in: RoundedRectangle(cornerRadius: 20))
                    .buttonStyle(.borderless)
                    .listRowSeparator(.hidden)
                    .listRowBackground(Color.clear)
                }
            }
        }
        .listRowSeparator(.hidden)
        .listRowBackground(Color.clear)
        .alert("Информация", isPresented: Binding(get: { information != nil }, set: { if !$0 { information = nil } })) {
            Button("Закрыть", role: .cancel) { information = nil }
        } message: { Text(information ?? "") }
        .task(id: LoadKey(viewer: env.session.viewerKey, active: scenePhase == .active)) {
            guard scenePhase == .active else { return }
            let viewer = env.session.viewerKey
            if loadedViewer != viewer { bulletins = []; dismissed = []; loadedViewer = viewer }
            while !Task.isCancelled, env.session.viewerKey == viewer {
                var delay = 60
                do {
                    let response = try await env.session.sendViewerRequest(ConfigEndpoints.bulletins(), for: viewer)
                    guard !Task.isCancelled, env.session.viewerKey == viewer else { return }
                    if response.code == nil || response.code == 0 {
                        bulletins = (response.bulletins ?? []).filter {
                            $0.id > 0 && (($0.endsAt ?? 0) <= 0 || ($0.endsAt ?? 0) > Int(Date.now.timeIntervalSince1970))
                        }
                        delay = min(3600, max(60, response.refreshSeconds ?? 60))
                    }
                } catch {
                    if Task.isCancelled { return }
                    // Optional announcements must not replace the release list with an error.
                }
                do { try await Task.sleep(for: .seconds(delay)) } catch { return }
            }
        }
    }

    @ViewBuilder private func actionLink(_ action: HomeBulletin.Action, title: String) -> some View {
        let value = action.value ?? ""
        switch action.type {
        case 1:
            Button(title) { information = value }
        case 3:
            if let id = Int(value), id > 0 {
                NavigationLink(title) { ReleaseDetailView(releaseID: id, viewer: env.session.viewerKey) }
            }
        case 4:
            if let id = Int(value), id > 0 {
                NavigationLink(title) { CollectionByIDView(collectionID: id, viewer: env.session.viewerKey) }
            }
        case 5:
            if let url = URL(string: value), ["http", "https"].contains(url.scheme?.lowercased() ?? "") {
                Button(title) { openURL(url) }
            }
        default:
            EmptyView()
        }
    }

    private struct LoadKey: Equatable {
        let viewer: ProfileViewerKey
        let active: Bool
    }
}
