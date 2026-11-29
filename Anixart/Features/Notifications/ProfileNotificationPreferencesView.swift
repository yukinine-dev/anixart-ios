import SwiftUI
import AnixartKit

@MainActor
struct ProfileNotificationPreferencesView: View {
    @Environment(AppEnvironment.self) private var env
    let account: ProfileAccountKey?
    @State private var resource = ProfileResource<NotificationPreferencesResponse>()
    @State private var isSaving = false
    @State private var errorMessage: String?
    @State private var showsLists = false

    var body: some View {
        ScrollView {
            ProfileAccountNotice(account: account)
            if let account, env.session.accountKey == account {
                if let preferences = resource.value {
                    VStack(alignment: .leading, spacing: 24) {
                        episodes(preferences, account: account)
                        section("Уведомления о новых релизах") {
                            toggle(.relatedRelease, "Получать уведомления",
                                   "Если в приложении был добавлен связанный релиз, который находится у вас в закладках",
                                   preferences, .single)
                        }
                        section("Уведомления о новых записях") {
                            toggle(.article, "Получать уведомления",
                                   "Если в блоге или канале, на который Вы подписаны, опубликовали новую запись",
                                   preferences, .single)
                        }
                        section("Уведомления о комментариях") {
                            toggle(.comment, "Уведомления об ответах", "Если кто-то отвечает на Ваши комментарии",
                                   preferences, .first)
                            toggle(.myCollectionComment, "Уведомления о комментариях своих коллекций",
                                   "Если кто-то комментирует Ваши коллекции", preferences, .middle)
                            toggle(.myArticleComment, "Уведомления о комментариях своих записей в блоге",
                                   "Если кто-то комментирует записи в Вашем блоге", preferences, .last)
                        }
                        section("Уведомления о жалобах") {
                            toggle(.reportProcess, "Получать Push-уведомления",
                                   "Если отправленная вами жалоба была обработана модератором", preferences, .single)
                        }
                        Text("Настройки сохраняются в Anixart. Доставка push-уведомлений на iOS пока не реализована.")
                            .font(.ax(.caption)).foregroundStyle(.secondary)
                        ProfileSaveError(message: errorMessage ?? resource.errorMessage)
                    }
                    .padding()
                } else { ProfileResourceState(resource: resource, title: "Не удалось загрузить настройки уведомлений", retry: load) }
            }
        }
        .navigationTitle("Настройки уведомлений").navigationBarTitleDisplayMode(.inline)
        .toolbar(.visible, for: .navigationBar)
        .task { await load() }
        .refreshable { if !isSaving { await load() } }
        .navigationDestination(isPresented: $showsLists) {
            if let account { ProfileNotificationListsSelector(account: account) }
        }
        .onChange(of: env.session.accountKey) { _, current in
            if account != current { resource.reset(); errorMessage = nil }
        }
    }

    private func section<Content: View>(_ title: String, @ViewBuilder content: () -> Content) -> some View {
        VStack(alignment: .leading, spacing: GroupedCard.spacing) {
            Text(title).font(.ax(.subheadline, .medium)).foregroundStyle(Theme.accent)
                .padding(.horizontal, 12).padding(.bottom, 8)
            content()
        }
    }

    private func episodes(_ preferences: NotificationPreferencesResponse, account: ProfileAccountKey) -> some View {
        let mode = NotificationEpisodeMode.of(
            selectedReleases: preferences.value(for: .selectedReleases) == true,
            statusIDs: Set((preferences.statusPreferences ?? []).compactMap(\.statusID)))
        return section("Уведомления о сериях") {
            toggle(.episode, "Получать уведомления", "О выходе новых серий", preferences, .first)
            HStack(alignment: .top, spacing: 12) {
                ForEach(NotificationEpisodeMode.allCases) { candidate in
                    NotificationModeCard(mode: candidate, isSelected: candidate == mode) {
                        Task { await choose(candidate) }
                    }
                }
            }
            .padding(16)
            .groupedCard(.middle, fill: Color.primary.opacity(0.08))
            .disabled(isSaving || resource.isLoading)
            if mode == .releases {
                NavigationLink { ProfileNotificationReleasesView(account: account) } label: {
                    linkLabel("Выбранные релизы", "Озвучки настраиваются на странице релиза")
                }
                .buttonStyle(.plain).groupedCard(.middle, fill: Color.primary.opacity(0.08))
            } else {
                NavigationLink { ProfileNotificationListsSelector(account: account) } label: {
                    linkLabel("Уведомления из списков", nil)
                }
                .buttonStyle(.plain).groupedCard(.middle, fill: Color.primary.opacity(0.08))
            }
            NavigationLink { ProfileNotificationVoicesSelector(account: account) } label: {
                linkLabel("Уведомления от озвучек", voiceSummary(preferences))
            }
            .buttonStyle(.plain).groupedCard(.middle, fill: Color.primary.opacity(0.08))
            toggle(.firstEpisode, "Получать только одно уведомление",
                   "Только от одной из выбранных озвучек, новая серия от которой выйдет первее", preferences, .last)
        }
    }

    private func voiceSummary(_ preferences: NotificationPreferencesResponse) -> String {
        let names = (preferences.typePreferences ?? []).compactMap { $0.type?.name }
        guard !names.isEmpty else { return "От всех озвучек" }
        let shown = names.prefix(3).joined(separator: ", ")
        return names.count > 3 ? "От выбранных: \(shown) и ещё \(names.count - 3)" : "От выбранных: \(shown)"
    }

    private func linkLabel(_ title: String, _ subtitle: String?) -> some View {
        HStack {
            VStack(alignment: .leading, spacing: 4) {
                Text(title).font(.ax(.body)).foregroundStyle(.primary)
                if let subtitle {
                    Text(subtitle).font(.ax(.subheadline)).foregroundStyle(.secondary).multilineTextAlignment(.leading)
                }
            }
            Spacer(minLength: 0)
        }
        .padding(.horizontal, 18).padding(.vertical, 18)
        .contentShape(Rectangle())
    }

    @ViewBuilder
    private func toggle(_ flag: NotificationPreferenceFlag, _ title: String, _ subtitle: String,
                        _ preferences: NotificationPreferencesResponse, _ position: GroupedCard.Position) -> some View {
        Group {
            if let value = preferences.value(for: flag) {
                Toggle(isOn: Binding(get: { resource.value?.value(for: flag) ?? value }, set: { desired in
                    Task { await set(flag, desired: desired) }
                })) { titleStack(title, subtitle) }
                .disabled(isSaving || resource.isLoading || resource.errorMessage != nil)
            } else {
                HStack {
                    titleStack(title, subtitle)
                    Spacer()
                    Text("Неизвестно").font(.ax(.caption)).foregroundStyle(.secondary)
                }
            }
        }
        .padding(.horizontal, 18).padding(.vertical, 16)
        .groupedCard(position, fill: Color.primary.opacity(0.08))
    }

    private func titleStack(_ title: String, _ subtitle: String) -> some View {
        VStack(alignment: .leading, spacing: 4) {
            Text(title).font(.ax(.body))
            Text(subtitle).font(.ax(.subheadline)).foregroundStyle(.secondary)
        }
    }

    private func choose(_ mode: NotificationEpisodeMode) async {
        guard !isSaving, let account, env.session.accountKey == account, let preferences = resource.value else { return }
        let usesReleases = preferences.value(for: .selectedReleases) == true
        switch mode {
        case .releases:
            if !usesReleases { await set(.selectedReleases, desired: true) }
        case .allLists:
            if usesReleases { await set(.selectedReleases, desired: false) }
            isSaving = true
            defer { isSaving = false }
            do {
                try await env.session.sendConfirmedAccountRequest(
                    NotificationPreferenceEndpoints.editStatuses(Set(0...5)), for: account)
                await load()
            } catch {
                if !ProfileRequestFailure.isCancellation(error) { errorMessage = Paginator<Release>.message(for: error) }
            }
        case .chosenLists:
            if usesReleases { await set(.selectedReleases, desired: false) }
            showsLists = true
        }
    }

    private func load() async {
        guard let account else { return }
        await resource.load { try await env.session.sendAccountRequest(NotificationPreferenceEndpoints.my(), for: account) }
    }

    private func set(_ flag: NotificationPreferenceFlag, desired: Bool) async {
        guard !isSaving, let account, env.session.accountKey == account,
              let current = resource.value?.value(for: flag), current != desired else { return }
        isSaving = true
        errorMessage = nil
        defer { isSaving = false }
        do {
            try await env.session.sendConfirmedAccountRequest(NotificationPreferenceEndpoints.toggle(flag), for: account)
            await load()
            await env.session.refreshProfile(for: account)
        } catch {
            if !ProfileRequestFailure.isCancellation(error) { errorMessage = Paginator<Release>.message(for: error) }
        }
    }
}

/// Which releases new-episode notifications come from.
enum NotificationEpisodeMode: String, CaseIterable, Identifiable {
    case allLists, chosenLists, releases
    var id: String { rawValue }
    var title: String {
        switch self {
        case .allLists: return "Из всех моих списков"
        case .chosenLists: return "Из выбранных списков"
        case .releases: return "По выбранным релизам"
        }
    }

    /// «Всех списков» is favourites and the five lists, ids 0 to 5.
    static func of(selectedReleases: Bool, statusIDs: Set<Int>) -> NotificationEpisodeMode {
        if selectedReleases { return .releases }
        return statusIDs.isSuperset(of: Set(0...5)) ? .allLists : .chosenLists
    }
}

/// One of the three pictured choices.
private struct NotificationModeCard: View {
    let mode: NotificationEpisodeMode
    let isSelected: Bool
    let action: () -> Void

    var body: some View {
        Button(action: action) {
            VStack(spacing: 8) {
                picture
                    .frame(maxWidth: .infinity)
                    .aspectRatio(0.75, contentMode: .fit)
                    .background(Color.primary.opacity(isSelected ? 0.12 : 0.03),
                                in: RoundedRectangle(cornerRadius: 18, style: .continuous))
                    .overlay(RoundedRectangle(cornerRadius: 18, style: .continuous)
                        .strokeBorder(isSelected ? Theme.accent : Color.primary.opacity(0.25), lineWidth: 2))
                    .overlay(alignment: .bottomTrailing) {
                        if isSelected {
                            Image(systemName: "checkmark.circle.fill").foregroundStyle(Theme.accent).padding(8)
                        }
                    }
                Text(mode.title).font(.ax(.caption)).foregroundStyle(.secondary)
                    .multilineTextAlignment(.center).lineLimit(2, reservesSpace: true)
            }
        }
        .buttonStyle(.plain)
        .accessibilityLabel(mode.title)
        .accessibilityAddTraits(isSelected ? [.isSelected] : [])
    }

    @ViewBuilder
    private var picture: some View {
        VStack(spacing: 9) {
            if mode == .releases {
                ForEach(0..<2, id: \.self) { row in
                    HStack(spacing: 9) {
                        ForEach(0..<2, id: \.self) { column in
                            RoundedRectangle(cornerRadius: 4)
                                .fill(Color.primary.opacity(row == column ? 0.45 : 0.2))
                        }
                    }
                }
            } else {
                ForEach(0..<4, id: \.self) { row in
                    Capsule().fill(Color.primary.opacity(mode == .allLists || row < 2 ? 0.45 : 0.2)).frame(height: 7)
                }
            }
        }
        .padding(16)
    }
}

@MainActor
struct ProfileNotificationListsSelector: View {
    @Environment(AppEnvironment.self) private var env
    @Environment(\.dismiss) private var dismiss
    let account: ProfileAccountKey
    @State private var resource = ProfileResource<NotificationPreferencesResponse>()
    @State private var selected = Set<Int>()
    @State private var isSaving = false
    @State private var isPrepared = false
    @State private var errorMessage: String?

    var body: some View {
        List {
            ProfileAccountNotice(account: account)
            if env.session.accountKey == account {
                if isPrepared {
                    Section {
                        ForEach(0...5, id: \.self) { id in
                            Button { if !selected.insert(id).inserted { selected.remove(id) } } label: {
                                HStack {
                                    Text(id == 0 ? "Избранное" : ProfileListStatus(rawValue: id)?.title ?? "Список")
                                    Spacer()
                                    Image(systemName: selected.contains(id) ? "checkmark.square.fill" : "square")
                                }
                            }
                            .foregroundStyle(.primary)
                        }
                    }
                    Section {
                        Button("Из всех моих списков") { selected.formUnion(0...5) }
                    } footer: {
                        Text("Используются для уведомлений из списков. Режим «По выбранным релизам» настраивается отдельно.")
                    }
                } else { ProfileResourceState(resource: resource, title: "Не удалось загрузить списки", retry: load) }
                ProfileSaveError(message: errorMessage ?? resource.errorMessage)
            }
        }
        .navigationTitle("Списки уведомлений").navigationBarTitleDisplayMode(.inline)
        .disabled(isSaving || env.session.accountKey != account)
        .toolbar { ToolbarItem(placement: .confirmationAction) {
            Button("Выбрать") { Task { await save() } }.disabled(!isPrepared || isSaving)
        } }
        .task { await load() }
        .onChange(of: env.session.accountKey) { _, current in
            if account != current { resource.reset(); selected = []; isPrepared = false; errorMessage = nil }
        }
    }

    private func load() async {
        if let response = await resource.load({
            let response = try await env.session.sendAccountRequest(NotificationPreferenceEndpoints.my(), for: account)
            guard let values = response.statusPreferences, values.allSatisfy({ $0.statusID != nil }) else {
                throw AnixartError.decoding(message: "Сервер не вернул настройки списков", path: "profile/preference/notification/my")
            }
            return response
        }) {
            // Future IDs that have no checkbox must survive an ordinary edit.
            selected = Set((response.statusPreferences ?? []).compactMap(\.statusID))
            isPrepared = true
        }
    }

    private func save() async {
        guard isPrepared, !isSaving, env.session.accountKey == account else { return }
        isSaving = true
        errorMessage = nil
        defer { isSaving = false }
        do {
            try await env.session.sendConfirmedAccountRequest(NotificationPreferenceEndpoints.editStatuses(selected), for: account)
            await env.session.refreshProfile(for: account)
            if env.session.accountKey == account { dismiss() }
        } catch { if !ProfileRequestFailure.isCancellation(error) { errorMessage = Paginator<Release>.message(for: error) } }
    }
}

private struct ProfileNotificationVoiceOptions: Decodable, Sendable {
    let types: [EpisodeType]
    let popularIDs: [Int]
    let selectedIDs: [Int]
}

@MainActor
struct ProfileNotificationVoicesSelector: View {
    @Environment(AppEnvironment.self) private var env
    @Environment(\.dismiss) private var dismiss
    let account: ProfileAccountKey
    var releaseID: Int? = nil
    @State private var resource = ProfileResource<ProfileNotificationVoiceOptions>()
    @State private var selected = Set<Int>()
    @State private var query = ""
    @State private var isSaving = false
    @State private var errorMessage: String?

    private var filtered: [EpisodeType] {
        let query = query.trimmingCharacters(in: .whitespacesAndNewlines)
        return (resource.value?.types ?? []).filter { query.isEmpty || ($0.name ?? "").localizedCaseInsensitiveContains(query) }
    }

    var body: some View {
        List {
            ProfileAccountNotice(account: account)
            if env.session.accountKey == account {
                if let options = resource.value {
                    Section {
                        Text(selected.isEmpty ? "От всех озвучек" : "От выбранных озвучек").foregroundStyle(.secondary)
                        Button("От всех озвучек") { selected.removeAll() }
                    }
                    if filtered.isEmpty { ProfileEmptySection(message: "Ой, ничего не нашлось!") }
                    else {
                        let popular = Set(options.popularIDs)
                        voiceGroup("Популярные", values: filtered.filter { popular.contains($0.id) })
                        voiceGroup("Остальные", values: filtered.filter { !popular.contains($0.id) })
                    }
                } else { ProfileResourceState(resource: resource, title: "Не удалось загрузить озвучки", retry: load) }
                ProfileSaveError(message: errorMessage ?? resource.errorMessage)
            }
        }
        .navigationTitle("Озвучки").navigationBarTitleDisplayMode(.inline)
        .searchable(text: $query, prompt: "Поиск озвучек")
        .disabled(isSaving || env.session.accountKey != account)
        .toolbar {
            ToolbarItem(placement: .topBarLeading) { Button("Сбросить") { selected.removeAll() }.disabled(resource.value == nil) }
            ToolbarItem(placement: .confirmationAction) { Button("Выбрать") { Task { await save() } }.disabled(resource.value == nil || isSaving) }
        }
        .task { await load() }
        .onChange(of: env.session.accountKey) { _, current in
            if account != current { resource.reset(); selected = []; query = ""; errorMessage = nil }
        }
    }

    @ViewBuilder
    private func voiceGroup(_ title: String, values: [EpisodeType]) -> some View {
        if !values.isEmpty {
            Section(title) {
                ForEach(values) { type in
                    Button { if !selected.insert(type.id).inserted { selected.remove(type.id) } } label: {
                        HStack {
                            Text(type.name ?? "Озвучка").foregroundStyle(.primary)
                            Spacer()
                            Image(systemName: selected.contains(type.id) ? "checkmark.square.fill" : "square")
                        }
                    }
                }
            }
        }
    }

    private func load() async {
        if let options = await resource.load({
            if let releaseID {
                async let voices = env.session.sendAccountRequest(EpisodeEndpoints.types(releaseID: releaseID), for: account)
                async let preferences = env.session.sendAccountRequest(NotificationPreferenceEndpoints.releaseTypes(releaseID: releaseID), for: account)
                let (types, response) = try await (voices, preferences)
                guard let available = types.types, let selected = response.preferences,
                      selected.allSatisfy({ $0.type != nil }) else {
                    throw AnixartError.decoding(message: "Сервер не вернул настройки озвучек", path: "profile/preference/notification/release/type")
                }
                return ProfileNotificationVoiceOptions(types: available, popularIDs: [], selectedIDs: selected.compactMap { $0.type?.id })
            }
            async let voices = env.session.sendAccountRequest(ReleaseEndpoints.allTypes(), for: account)
            async let preferences = env.session.sendAccountRequest(NotificationPreferenceEndpoints.my(), for: account)
            let (types, response) = try await (voices, preferences)
            guard let available = types.types, let selected = response.typePreferences,
                  selected.allSatisfy({ $0.type != nil }) else {
                throw AnixartError.decoding(message: "Сервер не вернул настройки озвучек", path: "profile/preference/notification/my")
            }
            return ProfileNotificationVoiceOptions(types: available, popularIDs: types.popularTypeIds ?? [], selectedIDs: selected.compactMap { $0.type?.id })
        }) { selected = Set(options.selectedIDs) }
    }

    private func save() async {
        guard !isSaving, resource.value != nil, resource.errorMessage == nil, env.session.accountKey == account else { return }
        isSaving = true
        errorMessage = nil
        defer { isSaving = false }
        do {
            let endpoint = releaseID.map { NotificationPreferenceEndpoints.editReleaseTypes(releaseID: $0, ids: selected) }
                ?? NotificationPreferenceEndpoints.editTypes(selected)
            try await env.session.sendConfirmedAccountRequest(endpoint, for: account)
            await env.session.refreshProfile(for: account)
            if env.session.accountKey == account { dismiss() }
        } catch { if !ProfileRequestFailure.isCancellation(error) { errorMessage = Paginator<Release>.message(for: error) } }
    }
}

@MainActor
struct ProfileNotificationReleasesView: View {
    @Environment(AppEnvironment.self) private var env
    let account: ProfileAccountKey
    @State private var paginator: Paginator<Release>?
    var body: some View {
        List {
            ProfileAccountNotice(account: account)
            if env.session.accountKey == account, let paginator {
                PaginatedContent(paginator: paginator, emptyTitle: "Выбранных релизов пока нет", emptyMessage: "Настройте озвучки для уведомлений на странице нужного релиза.") { release in
                    NavigationLink { ProfileNotificationVoicesSelector(account: account, releaseID: release.id) } label: { ReleaseRow(release: release) }
                }
            }
        }
        .navigationTitle("Выбранные релизы").navigationBarTitleDisplayMode(.inline)
        .task {
            guard env.session.accountKey == account else { return }
            let session = env.session
            if paginator == nil { paginator = Paginator { page in try await session.sendAccountRequest(NotificationPreferenceEndpoints.selectedReleases(page: page), for: account) } }
            await paginator?.loadFirstPageIfNeeded()
        }
        .refreshable { await paginator?.reload() }
        .onChange(of: env.session.accountKey) { _, current in if account != current { paginator = nil } }
    }
}
