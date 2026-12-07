import SwiftUI
import AnixartKit

@MainActor
struct ProfileLoginEditorView: View {
    @Environment(AppEnvironment.self) private var env
    let profileID: Int
    @State private var info = ProfileResource<ChangeLoginInfoResponse>()
    @State private var preferences = ProfileResource<ProfilePreferenceResponse>()
    @State private var history: Paginator<ChangeLogin>?
    @State private var account: ProfileAccountKey?
    @State private var draft = ""
    @State private var suggestions: [String] = []
    @State private var isSaving = false
    @State private var errorMessage: String?
    @State private var confirmsClear = false

    init(profileID: Int, account: ProfileAccountKey?) {
        self.profileID = profileID
        _account = State(initialValue: account)
    }

    private var mayChange: Bool {
        account?.profileID == profileID && env.session.accountKey == account
            && ProfileLoginAvailability.mayChange(info: info, preferences: preferences)
    }

    private var canSave: Bool {
        mayChange && !isSaving && env.session.accountKey == account
            && ProfileEditorRules.isValidLoginLength(draft) && draft != info.value?.login
    }

    var body: some View {
        ScrollView {
            LazyVStack(alignment: .leading, spacing: 0) {
                ProfileAccountNotice(account: account)
                if env.session.accountKey == account, account != nil, let info = info.value {
                    form(info)
                } else if env.session.accountKey == account, account != nil {
                    ProfileResourceState(resource: info, title: "Не удалось загрузить никнейм", retry: load)
                }
                ProfileSaveError(message: errorMessage ?? info.errorMessage ?? preferences.errorMessage)
                    .padding(.top, 12)
                if info.value != nil, preferences.errorMessage != nil {
                    Button("Повторить загрузку настроек") { Task { await load() } }
                        .disabled(isSaving || info.isLoading || preferences.isLoading)
                }
            }
            .padding(16)
        }
        .background(Theme.popupBackground.ignoresSafeArea())
        .navigationTitle("Никнейм")
        .navigationBarTitleDisplayMode(.inline)
        .toolbar(.visible, for: .navigationBar)
        .toolbar {
            ToolbarItem(placement: .topBarTrailing) {
                if history?.items.isEmpty == false {
                    Button { confirmsClear = true } label: { Image(systemName: "trash") }
                        .disabled(isSaving || env.session.accountKey != account)
                        .accessibilityLabel("Очистить историю никнейма")
                }
            }
        }
        .pullToRefresh { if !isSaving { await load(); await history?.reload() } }
        .task {
            guard let account, account.profileID == profileID, env.session.accountKey == account else { return }
            await load()
            guard env.session.accountKey == account, !Task.isCancelled else { return }
            if history == nil {
                let session = env.session
                let id = profileID
                history = Paginator { page in try await session.sendAccountRequest(ProfileEndpoints.loginHistory(profileID: id, page: page), for: account) }
            }
            await history?.loadFirstPageIfNeeded()
        }
        .onChange(of: env.session.accountKey) { _, current in
            guard account != current else { return }
            info.reset()
            preferences.reset()
            history = nil
            draft = ""
            suggestions = []
            confirmsClear = false
            errorMessage = nil
        }
        .confirmationDialog("Очистить историю никнейма?", isPresented: $confirmsClear, titleVisibility: .visible) {
            Button("Очистить историю", role: .destructive) { Task { await clearHistory() } }
        } message: { Text("Эта история больше не будет видна в профиле. Действие нельзя отменить.") }
    }

    /// The Android page: who you are now, the new name with its counter, the rules, the
    /// button and the history.
    @ViewBuilder
    private func form(_ info: ChangeLoginInfoResponse) -> some View {
        VStack(spacing: GroupedCard.spacing) {
            HStack(spacing: 14) {
                Avatar(url: info.avatar.flatMap(URL.init(string:)), size: 48)
                VStack(alignment: .leading, spacing: 3) {
                    Text("Текущий никнейм").font(.ax(.body))
                    Text(info.login ?? "—").font(.ax(.subheadline)).foregroundStyle(.secondary)
                }
                Spacer(minLength: 0)
            }
            .padding(18)
            .groupedCard(.first, fill: Color.primary.opacity(0.08))

            VStack(spacing: 8) {
                TextField("Новый никнейм", text: $draft)
                    .textInputAutocapitalization(.never)
                    .autocorrectionDisabled()
                    .disabled(!mayChange || isSaving)
                    .onChange(of: draft) { _, value in
                        let limited = ProfileEditorRules.limitedText(value, utf16Limit: 20)
                        if limited != value { draft = limited }
                    }
                    .modifier(AndroidOutlined())
                AndroidCounter(count: draft.utf16.count, limit: 20)
            }
            .padding(18)
            .groupedCard(.last, fill: Color.primary.opacity(0.08))
        }

        Group {
            if preferences.value?.isChangeLoginBanned == true {
                Text("Смена никнейма ограничена до \(ProfileDate.text(preferences.value?.banChangeLoginExpires)).")
            } else if info.isChangeAvailable == false {
                Text("Следующая смена будет доступна \(ProfileDate.text(info.nextChangeAvailableAt)).")
            } else {
                Text("От 3 до 20 символов. Менять никнейм можно раз в месяц, спонсорам — раз в 2 недели.")
            }
        }
        .font(.ax(.subheadline)).foregroundStyle(.secondary)
        .padding(.horizontal, 18).padding(.vertical, 16)

        AndroidWideButton(title: "Изменить никнейм", isBusy: isSaving, isEnabled: canSave) { Task { await save() } }

        if !suggestions.isEmpty {
            Text("Доступные варианты").font(.ax(.subheadline, .semibold)).foregroundStyle(Theme.accent)
                .padding(.horizontal, 18).padding(.top, 20)
            ForEach(suggestions, id: \.self) { login in
                Button(login) { draft = login; suggestions = []; errorMessage = nil }
                    .buttonStyle(.plain)
                    .frame(maxWidth: .infinity, minHeight: 44, alignment: .leading)
                    .padding(.horizontal, 18)
            }
        }

        if let history {
            Text("История изменений").font(.ax(.body, .semibold)).foregroundStyle(Theme.accent)
                .padding(.horizontal, 18).padding(.top, 32).padding(.bottom, 8)
            if history.hasLoaded, history.items.isEmpty, history.errorMessage == nil {
                Text("Изменений нет").font(.ax(.body)).foregroundStyle(.secondary)
                    .padding(.horizontal, 18).padding(.vertical, 8)
            } else {
                PaginatedContent(paginator: history, showsEmptyState: false) { change in
                    ProfileLoginHistoryRow(change: change)
                        .frame(maxWidth: .infinity, alignment: .leading)
                        .padding(.horizontal, 18)
                }
            }
        }
    }

    private func load() async {
        guard let account, account.profileID == profileID else { return }
        let session = env.session
        _ = await info.load({ try await session.sendAccountRequest(ProfilePreferenceEndpoints.loginInfo(), for: account) })
        await preferences.load { try await session.sendAccountRequest(ProfilePreferenceEndpoints.my(), for: account) }
    }

    private func save() async {
        guard canSave, let account else { return }
        let login = draft
        isSaving = true
        errorMessage = nil
        suggestions = []
        defer { isSaving = false }
        do {
            let check = try await env.session.sendViewerRequest(AuthEndpoints.checkLogin(login), for: account.viewerKey)
            try Task.checkCancellation()
            guard env.session.accountKey == account else { return }
            guard check.available == true else {
                suggestions = check.suggestedLogins ?? []
                errorMessage = "Этот никнейм недоступен. Выберите другой."
                return
            }
            try await env.session.sendConfirmedAccountRequest(ProfilePreferenceEndpoints.changeLogin(login), for: account)
            draft = ""
            await load()
            await history?.reload()
            await env.session.refreshProfile(for: account)
        } catch {
            if !ProfileRequestFailure.isCancellation(error) { errorMessage = Paginator<Release>.message(for: error) }
        }
    }

    private func clearHistory() async {
        guard !isSaving, let account, account.profileID == profileID else { return }
        isSaving = true
        errorMessage = nil
        defer { isSaving = false }
        do {
            try await env.session.sendConfirmedAccountRequest(ProfilePreferenceEndpoints.clearLoginHistory(), for: account)
            await history?.reload()
        } catch {
            if !ProfileRequestFailure.isCancellation(error) { errorMessage = Paginator<Release>.message(for: error) }
        }
    }
}

@MainActor
enum ProfileLoginAvailability {
    static func mayChange(info: ProfileResource<ChangeLoginInfoResponse>, preferences: ProfileResource<ProfilePreferenceResponse>) -> Bool {
        !info.isLoading && !preferences.isLoading && info.errorMessage == nil && preferences.errorMessage == nil
            && info.value?.code == AnixartStatus.successful && preferences.value?.code == AnixartStatus.successful
            && info.value?.isChangeAvailable == true && preferences.value?.isChangeLoginBanned == false
    }
}

@MainActor
struct ProfileLoginHistoryView: View {
    @Environment(AppEnvironment.self) private var env
    let profileID: Int
    @State private var viewer: ProfileViewerKey?
    @State private var paginator: Paginator<ChangeLogin>?

    init(profileID: Int, viewer: ProfileViewerKey? = nil) {
        self.profileID = profileID
        _viewer = State(initialValue: viewer)
    }

    var body: some View {
        List {
            ProfileViewerNotice(viewer: viewer)
            if viewer == env.session.viewerKey, let paginator {
                PaginatedContent(paginator: paginator, emptyTitle: "Изменений нет") { ProfileLoginHistoryRow(change: $0) }
            }
        }
        .listStyle(.plain)
        .navigationTitle("История никнейма")
        .navigationBarTitleDisplayMode(.inline)
        .toolbar(.visible, for: .navigationBar)
        .pullToRefresh { await paginator?.reload() }
        .task {
            if viewer == nil { viewer = env.session.viewerKey }
            guard let viewer, viewer == env.session.viewerKey else { return }
            if paginator == nil {
                let session = env.session
                let id = profileID
                paginator = Paginator { page in try await session.sendViewerRequest(ProfileEndpoints.loginHistory(profileID: id, page: page), for: viewer) }
            }
            await paginator?.loadFirstPageIfNeeded()
        }
        .onChange(of: env.session.viewerKey) { _, current in
            if viewer != current { paginator = nil }
        }
    }
}

struct ProfileLoginHistoryRow: View {
    let change: ChangeLogin
    var body: some View {
        VStack(alignment: .leading, spacing: 6) {
            Text(change.newLogin ?? "Никнейм").font(.ax(.body))
            Text(ProfileDate.text(change.timestamp)).font(.ax(.subheadline)).foregroundStyle(.secondary)
        }
        .padding(.vertical, 8)
    }
}
