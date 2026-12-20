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
    @State private var openedRelease: Int?
    @State private var openedCollection: Int?
    @State private var loadedViewer: ProfileViewerKey?

    var body: some View {
        VStack(alignment: .leading, spacing: 12) {
            if loadedViewer == env.session.viewerKey {
                ForEach(bulletins.filter { !dismissed.contains($0.id) }) { bulletin in
                    HStack(alignment: .top, spacing: 12) {
                        if let url = AnixartURL.image(bulletin.icon?.url) {
                            CachedAsyncImage(url: url, maxPixelSize: 80) { $0.resizable().scaledToFit() } placeholder: {
                                Image(systemName: "sparkles").foregroundStyle(Theme.accent)
                            }
                            .frame(width: 40, height: 40)
                        }
                        VStack(alignment: .leading, spacing: 6) {
                            VStack(alignment: .leading, spacing: 6) {
                                if let title = bulletin.title {
                                    Text(title).font(.ax(.subheadline, .medium)).lineLimit(2)
                                }
                                if let text = bulletin.text {
                                    Text(text).font(.ax(.caption)).foregroundStyle(.secondary).lineLimit(6)
                                }
                            }
                            .frame(maxWidth: .infinity, alignment: .leading)
                            .contentShape(Rectangle())
                            .onTapGesture { if let action = bulletin.action { perform(action) } }
                            if let buttons = bulletin.buttons, !buttons.isEmpty {
                                HStack(spacing: 8) {
                                    ForEach(Array(buttons.prefix(2).enumerated()), id: \.offset) { _, button in
                                        actionLink(button.action, title: button.text)
                                            .font(.ax(.subheadline, .medium))
                                            .buttonStyle(.bordered)
                                            .tint(Theme.accent)
                                    }
                                }
                                .padding(.top, 4)
                            }
                        }
                        .frame(maxWidth: .infinity, alignment: .leading)
                        if bulletin.dismissible != false {
                            Button { dismissed.insert(bulletin.id) } label: {
                                Image(systemName: "xmark").font(.ax(.caption)).frame(width: 32, height: 32)
                            }
                            .buttonStyle(.plain)
                            .accessibilityLabel("Скрыть объявление")
                        } else if bulletin.action != nil {
                            Image(systemName: "chevron.right").font(.ax(.caption)).foregroundStyle(.secondary)
                        }
                    }
                    .padding(16)
                    .background(Color.primary.opacity(0.06), in: RoundedRectangle(cornerRadius: 20))
                    .listRowSeparator(.hidden)
                    .listRowBackground(Color.clear)
                }
            }
        }
        .listRowSeparator(.hidden)
        .listRowBackground(Color.clear)
        .navigationDestination(item: $openedRelease) { id in
            ReleaseDetailView(releaseID: id, viewer: env.session.viewerKey)
        }
        .navigationDestination(item: $openedCollection) { id in
            CollectionByIDView(collectionID: id, viewer: env.session.viewerKey)
        }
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

    private func actionLink(_ action: HomeBulletin.Action, title: String) -> some View {
        Button(title) { perform(action) }
    }

    private func perform(_ action: HomeBulletin.Action) {
        let value = action.value ?? ""
        switch action.type {
        case 1, 2:
            information = value
        case 3:
            if let id = Int(value), id > 0 { openedRelease = id }
        case 4:
            if let id = Int(value), id > 0 { openedCollection = id }
        case 5:
            if let url = URL(string: value), ["http", "https"].contains(url.scheme?.lowercased() ?? "") {
                openURL(url)
            }
        default:
            break
        }
    }

    private struct LoadKey: Equatable {
        let viewer: ProfileViewerKey
        let active: Bool
    }
}
