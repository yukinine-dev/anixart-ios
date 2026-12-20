import SwiftUI
import AnixartKit

@MainActor
struct FriendsView: View {
    @Environment(AppEnvironment.self) private var env
    let profileID: Int
    @State private var viewer: ProfileViewerKey?
    @State private var model: ProfileFriendsModel?
    @State private var pendingRemoval: Profile?
    @State private var query = ""
    @State private var openedFriend: Profile?

    init(profileID: Int, viewer: ProfileViewerKey? = nil) {
        self.profileID = profileID
        _viewer = State(initialValue: viewer)
    }

    private var ownsProfile: Bool { model?.ownsList == true }
    private var normalizedQuery: String { query.trimmingCharacters(in: .whitespacesAndNewlines) }

    var body: some View {
        List {
            ProfileViewerNotice(viewer: viewer)
            if let model, model.hasCurrentViewer {
                if ownsProfile {
                    group(.incoming, title: "Входящие заявки")
                    group(.outgoing, title: "Исходящие заявки")
                }
                group(.friends, title: ownsProfile ? "Мои друзья" : "Список друзей")
                if ownsProfile {
                    if let response = model.recommendations.value, !response.items.isEmpty {
                        Section("Возможные друзья") {
                            ForEach(response.items) { profile in
                                HStack {
                                    NavigationLink { ProfileView(profileID: profile.id, viewer: viewer) } label: { ProfileFriendRow(profile: profile) }
                                    Button {
                                        Task { await model.change(profile, action: .send) }
                                    } label: { Image(systemName: "person.badge.plus").padding(10) }
                                    .buttonStyle(.borderless)
                                    .accessibilityLabel("Добавить в друзья \(profile.displayLogin)")
                                    .disabled(model.savingIDs.contains(profile.id) || profile.friendRelationship(viewerID: profileID) != .none)
                                }
                            }
                        }
                    } else if model.recommendations.errorMessage != nil {
                        ProfileResourceState(resource: model.recommendations, title: "Не удалось загрузить возможных друзей",
                                             retry: { await model.load(refresh: true) })
                    }
                }
                ProfileSaveError(message: model.errorMessage)
            }
        }
        .listStyle(.plain)
        .searchable(text: $query, placement: .navigationBarDrawer(displayMode: .automatic), prompt: "Поиск по никнейму")
        .navigationTitle("Друзья")
        .navigationDestination(item: $openedFriend) { ProfileView(profileID: $0.id, viewer: viewer) }
        .navigationBarTitleDisplayMode(.inline)
        .toolbar(.visible, for: .navigationBar)
        .pullToRefresh { await model?.load(refresh: true) }
        .task {
            if viewer == nil { viewer = env.session.viewerKey }
            guard let viewer, viewer == env.session.viewerKey else { return }
            if model == nil { model = ProfileFriendsModel(ownerID: profileID, viewer: viewer, session: env.session) }
            await model?.load()
        }
        .onChange(of: env.session.viewerKey) { _, current in
            guard viewer != current else { return }
            model?.invalidate(for: current)
            pendingRemoval = nil
        }
        .confirmationDialog("Удалить из друзей?", isPresented: Binding(
            get: { pendingRemoval != nil }, set: { if !$0 { pendingRemoval = nil } }
        ), titleVisibility: .visible) {
            if let profile = pendingRemoval {
                Button("Удалить из друзей", role: .destructive) { Task { await model?.change(profile, action: .remove) } }
            }
        } message: { Text(pendingRemoval?.displayLogin ?? "") }
    }

    @ViewBuilder
    private func actions(_ profile: Profile, group: ProfileFriendsModel.Group) -> some View {
        switch group {
        case .friends:
            if let viewer { FriendContactButton(profile: profile, viewer: viewer) }
        case .incoming:
            Button { Task { await model?.change(profile, action: .accept) } } label: { Image(systemName: "checkmark").padding(10) }
                .buttonStyle(.borderless).accessibilityLabel("Принять заявку \(profile.displayLogin)")
            Button { Task { await model?.change(profile, action: .hide) } } label: { Image(systemName: "xmark").padding(10) }
                .buttonStyle(.borderless).accessibilityLabel("Отклонить заявку \(profile.displayLogin)")
        case .outgoing:
            Button { Task { await model?.change(profile, action: .cancel) } } label: { Image(systemName: "xmark").padding(10) }
                .buttonStyle(.borderless).accessibilityLabel("Отменить заявку \(profile.displayLogin)")
        }
    }

    /// A button, not a link: a link would add a chevron to the row.
    private func friendRow(_ profile: Profile, group: ProfileFriendsModel.Group, model: ProfileFriendsModel) -> some View {
        HStack(spacing: 8) {
            Button { openedFriend = profile } label: {
                ProfileFriendRow(profile: profile).frame(maxWidth: .infinity, alignment: .leading).contentShape(Rectangle())
            }
            .buttonStyle(.plain)
            // Contacting works on any friends list; answering requests only on the own one.
            if ownsProfile || group == .friends {
                actions(profile, group: group).disabled(model.savingIDs.contains(profile.id))
            }
        }
        .listRowSeparator(.hidden)
    }

    @ViewBuilder
    private func group(_ group: ProfileFriendsModel.Group, title: String) -> some View {
        if let model, let list = model.lists[group], group == .friends || !list.isEmpty {
            Section {
                if group == .friends, !normalizedQuery.isEmpty {
                    // The server has no friend search; filter what is loaded.
                    let matches = list.items.filter { $0.displayLogin.localizedCaseInsensitiveContains(normalizedQuery) }
                    if matches.isEmpty {
                        Text("Ничего не найдено").foregroundStyle(.secondary)
                    }
                    ForEach(matches) { profile in friendRow(profile, group: group, model: model) }
                } else {
                    PaginatedContent(paginator: list, emptyTitle: "Друзей пока нет") { profile in
                        friendRow(profile, group: group, model: model)
                    }
                }
            } header: {
                HStack(spacing: 8) {
                    Text(title).font(.ax(.headline)).foregroundStyle(.primary)
                    if let total = list.totalCount {
                        Text(Format.count(total)).font(.ax(.caption)).foregroundStyle(.secondary)
                            .padding(.horizontal, 8).padding(.vertical, 3)
                            .background(Color.primary.opacity(0.1), in: RoundedRectangle(cornerRadius: 7, style: .continuous))
                    }
                }
                .textCase(nil)
            }
            .listSectionSeparator(.hidden)
        }
    }
}
