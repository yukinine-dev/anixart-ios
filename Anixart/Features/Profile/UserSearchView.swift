import SwiftUI
import AnixartKit

/// Recent nickname searches, kept on this device only.
enum UserSearchHistory {
    static let key = "userSearch.history"
    static let limit = 10

    static func items(_ raw: String) -> [String] { raw.split(separator: "\n").map(String.init) }

    static func adding(_ query: String, to raw: String) -> String {
        let value = query.trimmingCharacters(in: .whitespacesAndNewlines)
        guard value.count >= 2, !value.contains("\n") else { return raw }
        let others = items(raw).filter { $0.localizedCaseInsensitiveCompare(value) != .orderedSame }
        return ([value] + others).prefix(limit).joined(separator: "\n")
    }
}

/// «Поиск пользователей», laid out as on Android: the field in the top line and the
/// recent searches under it.
@MainActor
struct UserSearchView: View {
    @Environment(AppEnvironment.self) private var env
    @Environment(\.dismiss) private var dismiss

    @State private var viewer: ProfileViewerKey?
    @State private var query = ""
    @State private var paginator: Paginator<Profile>?
    @State private var searchTask: Task<Void, Never>?
    @State private var opened: Profile?
    @AppStorage(UserSearchHistory.key) private var history = ""
    @FocusState private var isFocused: Bool
    @State private var voice: VoiceSearchModel?

    init(viewer: ProfileViewerKey? = nil) { _viewer = State(initialValue: viewer) }

    var body: some View {
        VStack(spacing: 0) {
            HStack(spacing: 8) {
                Button { dismiss() } label: {
                    Image(systemName: "chevron.left").font(.ax(.title3)).frame(width: 40, height: 44)
                }
                .buttonStyle(.plain).accessibilityLabel("Назад")
                TextField("Поиск пользователей", text: $query)
                    .font(.ax(.title3))
                    .textInputAutocapitalization(.never)
                    .autocorrectionDisabled()
                    .submitLabel(.search)
                    .focused($isFocused)
                    .onSubmit { history = UserSearchHistory.adding(query, to: history) }
                if query.isEmpty {
                    Button { startVoice() } label: {
                        Image(systemName: "mic").font(.ax(.title3)).frame(width: 40, height: 44)
                    }
                    .buttonStyle(.plain).foregroundStyle(.secondary).accessibilityLabel("Голосовой поиск")
                } else {
                    Button { query = "" } label: {
                        Image(systemName: "xmark").frame(width: 40, height: 44)
                    }
                    .buttonStyle(.plain).foregroundStyle(.secondary).accessibilityLabel("Очистить")
                }
            }
            .padding(.horizontal, 8).padding(.vertical, 6)

            List {
                ProfileViewerNotice(viewer: viewer)
                if viewer == env.session.viewerKey {
                    if let paginator {
                        PaginatedContent(paginator: paginator, emptyTitle: "Никого не нашлось") { profile in
                            Button {
                                history = UserSearchHistory.adding(profile.displayLogin, to: history)
                                opened = profile
                            } label: { ProfileFriendRow(profile: profile).contentShape(Rectangle()) }
                            .buttonStyle(.plain)
                            .listRowSeparator(.hidden)
                        }
                    } else {
                        historyRows
                    }
                }
            }
            .listStyle(.plain)
        }
        .toolbar(.hidden, for: .navigationBar)
        .popupSheet(isPresented: Binding(get: { voice != nil }, set: { if !$0 { stopVoice() } })) {
            if let voice {
                VoiceSearchSheet(model: voice, onCancel: { stopVoice() }, onRetry: { Task { await voice.start() } })
            }
        }
        .navigationDestination(item: $opened) { ProfileView(profileID: $0.id, viewer: viewer) }
        .task {
            if viewer == nil { viewer = env.session.viewerKey }
            isFocused = true
        }
        .onChange(of: env.session.viewerKey) { _, current in
            guard viewer != current else { return }
            searchTask?.cancel()
            paginator = nil
            query = ""
        }
        .onDisappear { searchTask?.cancel(); stopVoice() }
        // Debounced so typing does not fire a request per keystroke.
        .onChange(of: query) { _, new in
            searchTask?.cancel()
            guard let viewer, viewer == env.session.viewerKey else { return }
            let trimmed = new.trimmingCharacters(in: .whitespaces)
            guard trimmed.count >= 2 else {
                paginator = nil
                return
            }
            let session = env.session
            searchTask = Task {
                try? await Task.sleep(for: .milliseconds(350))
                guard !Task.isCancelled, session.viewerKey == viewer else { return }
                let fresh = Paginator<Profile> { page in
                    try await session.sendViewerRequest(CatalogEndpoints.searchProfiles(trimmed, page: page), for: viewer)
                }
                paginator = fresh
                await fresh.loadFirstPageIfNeeded()
            }
        }
    }

    private func startVoice() {
        guard voice == nil, let viewer, viewer == env.session.viewerKey else { return }
        isFocused = false
        let session = env.session
        let model = VoiceSearchModel(service: SystemVoiceInputService(),
                                     isContextCurrent: { session.viewerKey == viewer },
                                     onText: { text in
            query = text
            history = UserSearchHistory.adding(text, to: history)
            stopVoice()
        })
        voice = model
        Task { await model.start() }
    }

    private func stopVoice() {
        voice?.cancel()
        voice = nil
    }

    @ViewBuilder
    private var historyRows: some View {
        let items = UserSearchHistory.items(history)
        if !items.isEmpty {
            HStack {
                Text("История поиска").font(.ax(.subheadline)).foregroundStyle(.secondary)
                Spacer()
                Button("Очистить все") { history = "" }
                    .buttonStyle(.borderless).font(.ax(.subheadline, .semibold)).foregroundStyle(.secondary)
            }
            .listRowSeparator(.hidden)
            ForEach(items, id: \.self) { item in
                Button { query = item } label: {
                    Label(item, systemImage: "clock").font(.ax(.body)).foregroundStyle(.primary)
                        .frame(maxWidth: .infinity, alignment: .leading).contentShape(Rectangle())
                }
                .buttonStyle(.plain)
                .listRowSeparator(.hidden)
            }
        }
    }
}
