import SwiftUI
import PhotosUI
import UIKit
import ImageIO
import AnixartKit

/// Account editing is a separate route. The gear still opens app-wide settings.
@MainActor
struct ProfileEditorView: View {
    @Environment(AppEnvironment.self) private var env
    @Environment(\.dismiss) private var dismiss
    let profileID: Int
    @State private var resource = ProfileResource<ProfilePreferenceResponse>()
    @State private var info = ProfileResource<ProfileInfoResponse>()
    @State private var account: ProfileAccountKey?
    @State private var isSaving = false
    @State private var errorMessage: String?
    @State private var confirmsSignOut = false
    @State private var pendingUnbind: ProfilePreferenceEndpoints.Service?

    init(profileID: Int, account: ProfileAccountKey?) {
        self.profileID = profileID
        _account = State(initialValue: account)
    }

    /// The two account forms Android shows as dialogs.
    private enum AccountDialog: Identifiable {
        case email(String?), password
        var id: Int {
            if case .email = self { return 0 }
            return 1
        }
    }

    @State private var accountDialog: AccountDialog?

    private var preferences: ProfilePreferenceResponse? { resource.value }
    private var canEdit: Bool { account?.profileID == profileID && env.session.accountKey == account }

    var body: some View {
        ScrollView {
            ProfileAccountNotice(account: account)
            if canEdit, let preferences {
                VStack(alignment: .leading, spacing: 22) {
                    avatarHeader(preferences)
                        .frame(maxWidth: .infinity)
                        .background(alignment: .top) {
                            // The same banner as on the profile: the avatar's colours.
                            ProfileHeaderBackdrop(coverURL: nil, avatarURL: AnixartURL.image(preferences.avatar),
                                                  extendsUnderBar: false)
                                .padding(.horizontal, -16)
                                .offset(y: -96)
                                .accessibilityHidden(true)
                        }
                        .padding(.top, 56)

                    group(nil) {
                        ProfileInlineStatusField(initial: preferences.status ?? "", account: account) { await load() }
                            .id(preferences.status ?? "")
                            .editorCard(.first)
                        NavigationLink { ProfileBadgesView(profileID: profileID, selecting: true, viewer: account?.viewerKey) } label: {
                            HStack(spacing: 0) {
                                if let badge = preferences.badge {
                                    ProfileBadgeImage(badge: badge, size: 40).padding(.leading, 18)
                                }
                                row("Значок", preferences.badge?.name ?? "Значок не установлен")
                            }
                            .contentShape(Rectangle())
                        }
                        .editorCard(.middle)
                        NavigationLink { ProfileLoginEditorView(profileID: profileID, account: account) } label: {
                            row("Никнейм", env.session.profile?.displayLogin)
                        }
                        .editorCard(.middle)
                        NavigationLink { ProfileSocialEditorView(profileID: profileID, account: account) } label: {
                            row("Социальные сети", "Укажите ссылки на свои страницы в соц. сетях")
                        }
                        .editorCard(preferences.channelId == nil ? .last : .middle)
                        // Android shows no cover row until the account has a blog.
                        if preferences.channelId != nil {
                            NavigationLink {
                                ProfilePhotoEditorView(kind: .cover, profileID: profileID, account: account)
                            } label: {
                                row("Обложка", "Изображение в шапке профиля")
                            }
                            .editorCard(.last)
                        }
                    }
                    .disabled(!canEdit)

                    group("Приватность") {
                        privacyRow("Статистика, оценки и история просмотра", field: .statistics, value: preferences.privacyStats)
                            .editorCard(.first)
                        privacyRow("Комментарии, коллекции, видео и друзья", field: .counts, value: preferences.privacyCounts)
                            .editorCard(.middle)
                        privacyRow("Социальные сети", field: .social, value: preferences.privacySocial)
                            .editorCard(.middle)
                        Menu {
                            ForEach(FriendRequestPrivacy.allCases) { permission in
                                Button { Task { await setPrivacy(.friendRequests, value: permission.rawValue) } } label: {
                                    if preferences.privacyFriendRequests == permission.rawValue {
                                        Label(permission.title, systemImage: "checkmark")
                                    } else { Text(permission.title) }
                                }
                            }
                        } label: {
                            row("Заявки в друзья",
                                FriendRequestPrivacy(rawValue: preferences.privacyFriendRequests ?? 0)?.title, chevron: false)
                        }
                        .editorCard(showsIncognito(preferences) ? .middle : .last)
                        if showsIncognito(preferences), let value = preferences.isIncognito {
                            Toggle("Инкогнито", isOn: Binding(get: { resource.value?.isIncognito ?? value }, set: { desired in
                                Task { await setIncognito(desired) }
                            }))
                            .disabled(!ProfileCapabilities.mayUseIncognito(privilegeLevel: info.value?.privilegeLevel) || info.isLoading)
                            .padding(.horizontal, 18).padding(.vertical, 16)
                            .editorCard(.last)
                        }
                    }
                    .disabled(isSaving || !canEdit)

                    group(nil) {
                        NavigationLink { ProfileBlockListView(account: account) } label: {
                            row("Блоклист", "Список пользователей, которым запрещен доступ к Вашей странице")
                        }
                        .editorCard(.first)
                        NavigationLink { ProfileHiddenChannelsView(account: account) } label: { row("Скрытые каналы", nil) }
                            .editorCard(.last)
                    }
                    .disabled(!canEdit)

                    group("Аккаунт") {
                        Button { accountDialog = .email(preferences.emailHint) } label: {
                            row("Email", preferences.emailHint ?? "Email учётной записи")
                        }
                        .editorCard(.first)
                        Button { accountDialog = .password } label: {
                            row("Пароль", "Пароль учётной записи")
                        }
                        .editorCard(.middle)
                        NavigationLink { ProfileHealthView(account: account, channelID: preferences.channelId) } label: {
                            row("Здоровье аккаунта", "История нарушений и ограничений")
                        }
                        .editorCard(.last)
                    }
                    .disabled(!canEdit)

                    group("Привязка к сервисам") {
                        let services = Array(ProfilePreferenceEndpoints.Service.allCases)
                        ForEach(Array(services.enumerated()), id: \.element) { index, service in
                            HStack {
                                NavigationLink(service.title) { ProfileServiceView(service: service, account: account) }
                                    .foregroundStyle(.primary)
                                Spacer()
                                if let bound = preferences.isBound(to: service) {
                                    Toggle(service.title, isOn: Binding(get: { resource.value?.isBound(to: service) ?? bound }, set: { desired in
                                        if !desired, bound { pendingUnbind = service }
                                    }))
                                    .labelsHidden().disabled(!bound || isSaving)
                                } else {
                                    Text("Неизвестно").foregroundStyle(.secondary)
                                }
                            }
                            .padding(.horizontal, 18).padding(.vertical, 16)
                            .editorCard(services.count == 1 ? .single : (index == 0 ? .first : (index == services.count - 1 ? .last : .middle)))
                        }
                    }
                    .disabled(!canEdit)

                    group(nil) {
                        Button { confirmsSignOut = true } label: {
                            Text("Выйти из аккаунта").font(.ax(.body)).foregroundStyle(.primary)
                                .frame(maxWidth: .infinity, alignment: .leading)
                                .padding(.horizontal, 18).padding(.vertical, 18)
                                .contentShape(Rectangle())
                        }
                        .editorCard(.first)
                        .disabled(isSaving)
                        // On the button itself: iOS 26 draws the question beside whatever
                        // carries it, and on the page it landed on «Удаление аккаунта».
                        .confirmationDialog("Выход", isPresented: $confirmsSignOut, titleVisibility: .visible) {
                            Button("Выйти", role: .destructive) { Task {
                                guard let account, env.session.accountKey == account else { return }
                                await env.session.signOut()
                                dismiss()
                            } }
                            Button("Отмена", role: .cancel) { }
                        } message: { Text("Вы уверены, что хотите выйти из своей учётной записи?") }
                        NavigationLink { ProfileDeletionView(account: account) } label: {
                            row("Удаление аккаунта", "Запросить удаление или отменить ранее созданный запрос")
                                .foregroundStyle(.red)
                        }
                        .editorCard(.last)
                    }
                    .disabled(!canEdit)
                    ProfileSaveError(message: resource.errorMessage)
                }
                .buttonStyle(.plain)
                .padding()
            } else if canEdit {
                ProfileResourceState(resource: resource, title: "Не удалось загрузить настройки", retry: load)
            }
        }
        .font(.ax(.body))
        // On the page, not inside its content: a new password replaces the session and
        // the content under the dialog goes away while the dialog still has to answer.
        .fullScreenCover(item: $accountDialog) { dialog in
            switch dialog {
            case .email(let hint): ProfileEmailEditorView(emailHint: hint, account: account)
            case .password: ProfilePasswordEditorView(account: account)
            }
        }
        .navigationTitle("Редактирование")
        .navigationBarTitleDisplayMode(.inline)
        .toolbar(.visible, for: .navigationBar)
        .pullToRefresh { if !isSaving { await load() } }
        .task(id: env.session.profileRevision) { if !isSaving { await load() } }
        .onChange(of: env.session.accountKey) { _, current in
            if account != current { resource.reset(); info.reset(); errorMessage = nil; confirmsSignOut = false; pendingUnbind = nil }
        }
        .confirmationDialog("Отвязать сервис?", isPresented: Binding(get: { pendingUnbind != nil }, set: { if !$0 { pendingUnbind = nil } }), titleVisibility: .visible) {
            if let service = pendingUnbind { Button("Отвязать \(service.title)", role: .destructive) { Task { await unbind(service) } } }
            Button("Отмена", role: .cancel) { pendingUnbind = nil }
        } message: { Text("Вход через сервис станет недоступен. Убедитесь, что можете войти с Email и паролем.") }
        .alert("Не удалось сохранить", isPresented: Binding(get: { preferences != nil && errorMessage != nil }, set: { if !$0 { errorMessage = nil } })) {
            Button("Понятно", role: .cancel) { errorMessage = nil }
        } message: { Text(errorMessage ?? "") }
    }

    /// The switch is of use to privileged accounts only; Android shows it to no one else.
    private func showsIncognito(_ preferences: ProfilePreferenceResponse) -> Bool {
        preferences.isIncognito != nil && ProfileCapabilities.mayUseIncognito(privilegeLevel: info.value?.privilegeLevel)
    }

    /// The avatar with its camera button, as at the top of the Android screen.
    private func avatarHeader(_ preferences: ProfilePreferenceResponse) -> some View {
        NavigationLink { ProfilePhotoEditorView(kind: .avatar, profileID: profileID, account: account) } label: {
            Avatar(url: AnixartURL.image(preferences.avatar), size: 108)
                .overlay(alignment: .bottomTrailing) {
                    Image(systemName: "camera.fill").font(.system(size: 15, weight: .semibold)).foregroundStyle(.white)
                        .frame(width: 36, height: 36).background(Theme.newBadge, in: Circle())
                }
                .frame(maxWidth: .infinity)
        }
        .accessibilityLabel("Изменить фото профиля")
        .disabled(!canEdit)
    }

    private func group<Content: View>(_ title: String?, @ViewBuilder content: () -> Content) -> some View {
        VStack(alignment: .leading, spacing: GroupedCard.spacing) {
            if let title {
                Text(title).font(.ax(.subheadline, .medium)).foregroundStyle(Theme.accent)
                    .padding(.horizontal, 12).padding(.bottom, 8)
            }
            content()
        }
    }

    private func row(_ title: String, _ subtitle: String?, chevron: Bool = true) -> some View {
        HStack(spacing: 12) {
            ProfileEditorRow(title: title, subtitle: subtitle)
            if chevron {
                Image(systemName: "chevron.right").font(.ax(.footnote, .semibold)).foregroundStyle(.tertiary)
            }
        }
        .padding(.horizontal, 18).padding(.vertical, 6)
        .contentShape(Rectangle())
    }

    private func privacyRow(_ title: String, field: ProfilePreferenceEndpoints.PrivacyField, value: Int?) -> some View {
        Menu {
            ForEach(ProfilePrivacy.allCases) { permission in
                Button { Task { await setPrivacy(field, value: permission.rawValue) } } label: {
                    if value == permission.rawValue { Label(permission.title, systemImage: "checkmark") }
                    else { Text(permission.title) }
                }
            }
        } label: {
            row(title, ProfilePrivacy(rawValue: value ?? 0)?.title, chevron: false)
        }
        .foregroundStyle(.primary)
    }

    private func isBound(_ service: ProfilePreferenceEndpoints.Service, _ preferences: ProfilePreferenceResponse) -> Bool {
        preferences.isBound(to: service) == true
    }

    private func load() async {
        guard canEdit, let account else { return }
        await resource.load { try await env.session.sendAccountRequest(ProfilePreferenceEndpoints.my(), for: account) }
        await info.load { try await env.session.sendAccountRequest(ProfileEndpoints.myInfo(), for: account) }
    }

    private func setIncognito(_ desired: Bool) async {
        guard canEdit, !isSaving, !resource.isLoading, resource.errorMessage == nil,
              info.errorMessage == nil, let account,
              ProfileCapabilities.mayUseIncognito(privilegeLevel: info.value?.privilegeLevel),
              let current = preferences?.isIncognito, current != desired else { return }
        isSaving = true
        defer { isSaving = false }
        do {
            try await env.session.sendConfirmedAccountRequest(ProfilePreferenceEndpoints.toggleIncognito(), for: account)
            await load()
            await env.session.refreshProfile(for: account)
        } catch { if !ProfileRequestFailure.isCancellation(error) { errorMessage = Paginator<Release>.message(for: error) } }
    }

    private func unbind(_ service: ProfilePreferenceEndpoints.Service) async {
        guard canEdit, !isSaving, let account, preferences?.isBound(to: service) == true else { return }
        isSaving = true
        defer { isSaving = false }
        do {
            try await env.session.sendConfirmedAccountRequest(ProfilePreferenceEndpoints.unbind(service), for: account)
            await load()
            await env.session.refreshProfile(for: account)
        } catch { if !ProfileRequestFailure.isCancellation(error) { errorMessage = Paginator<Release>.message(for: error) } }
    }

    private func setPrivacy(_ field: ProfilePreferenceEndpoints.PrivacyField, value: Int) async {
        guard canEdit, !isSaving, let account else { return }
        isSaving = true
        errorMessage = nil
        defer { isSaving = false }
        do {
            try await env.session.sendConfirmedAccountRequest(ProfilePreferenceEndpoints.editPrivacy(field, permission: value), for: account)
            await load()
            await env.session.refreshProfile(for: account)
        } catch {
            if !ProfileRequestFailure.isCancellation(error) { errorMessage = Paginator<Release>.message(for: error) }
        }
    }
}

/// The status edited in its own card: a check mark appears once the text differs.
@MainActor
private struct ProfileInlineStatusField: View {
    @Environment(AppEnvironment.self) private var env
    let initial: String
    let account: ProfileAccountKey?
    let onSaved: () async -> Void
    @State private var draft: String
    @State private var isSaving = false
    @State private var errorMessage: String?
    @FocusState private var isFocused: Bool

    init(initial: String, account: ProfileAccountKey?, onSaved: @escaping () async -> Void) {
        self.initial = initial
        self.account = account
        self.onSaved = onSaved
        _draft = State(initialValue: initial)
    }

    var body: some View {
        VStack(alignment: .leading, spacing: 5) {
            Text("Статус").font(.ax(.subheadline)).foregroundStyle(.secondary)
            HStack(alignment: .firstTextBaseline, spacing: 10) {
                TextField("Расскажите немного о себе", text: $draft, axis: .vertical)
                    .font(.ax(.body))
                    .lineLimit(1...4)
                    .focused($isFocused)
                    .onChange(of: draft) { _, value in
                        if !ProfileEditorRules.isValidStatus(value) { draft = ProfileEditorRules.limitedStatus(value) }
                    }
                if !draft.isEmpty, !isSaving {
                    Button { draft = ""; isFocused = true } label: {
                        Image(systemName: "xmark").frame(width: 36, height: 32).contentShape(Rectangle())
                    }
                    .buttonStyle(.plain).foregroundStyle(.secondary)
                    .accessibilityLabel("Очистить статус")
                }
                if isSaving {
                    ProgressView()
                } else if draft != initial {
                    Button { Task { await save() } } label: {
                        Image(systemName: "checkmark.circle.fill").font(.system(size: 24))
                            .frame(width: 44, height: 32).contentShape(Rectangle())
                    }
                    .buttonStyle(.plain)
                    .accessibilityLabel("Сохранить статус")
                }
            }
            Text("\(draft.utf16.count)/\(ProfileEditorRules.statusLimit)").font(.ax(.caption)).foregroundStyle(.tertiary)
                .frame(maxWidth: .infinity, alignment: .trailing)
            if let errorMessage { Text(errorMessage).font(.ax(.caption)).foregroundStyle(.red) }
        }
        .padding(.horizontal, 18).padding(.vertical, 14)
        .frame(maxWidth: .infinity, alignment: .leading)
    }

    private func save() async {
        guard !isSaving, ProfileEditorRules.isValidStatus(draft), let account else { return }
        let status = draft
        isSaving = true
        errorMessage = nil
        defer { isSaving = false }
        do {
            try await env.session.sendConfirmedAccountRequest(ProfilePreferenceEndpoints.editStatus(status), for: account)
            isFocused = false
            await env.session.refreshProfile(for: account)
            await onSaved()
        } catch {
            if !ProfileRequestFailure.isCancellation(error) { errorMessage = Paginator<Release>.message(for: error) }
        }
    }
}

private extension View {
    func editorCard(_ position: GroupedCard.Position) -> some View {
        groupedCard(position, fill: Color.primary.opacity(0.08))
    }
}

struct ProfileEditorRow: View {
    let title: String
    var subtitle: String?
    var body: some View {
        VStack(alignment: .leading, spacing: 5) {
            Text(title).font(.ax(.body)).foregroundStyle(Color.primary)
            if let subtitle, !subtitle.isEmpty {
                Text(subtitle).font(.ax(.subheadline)).foregroundStyle(Color.secondary)
            }
        }
        .padding(.vertical, 12)
        .frame(maxWidth: .infinity, alignment: .leading)
        .fixedSize(horizontal: false, vertical: true)
    }
}

@MainActor
struct ProfileStatusEditorView: View {
    @Environment(AppEnvironment.self) private var env
    @Environment(\.dismiss) private var dismiss
    let account: ProfileAccountKey?
    @State private var draft: String
    private let original: String
    @State private var isSaving = false
    @State private var errorMessage: String?

    init(initialStatus: String, account: ProfileAccountKey?) {
        self.account = account
        original = initialStatus
        _draft = State(initialValue: initialStatus)
    }

    var body: some View {
        Form {
            ProfileAccountNotice(account: account)
            if account != nil, env.session.accountKey == account {
                Section {
                    TextField("Расскажите немного о себе", text: $draft, axis: .vertical)
                        .lineLimit(3...6)
                        .onChange(of: draft) { _, value in
                            if !ProfileEditorRules.isValidStatus(value) { draft = ProfileEditorRules.limitedStatus(value) }
                        }
                } footer: { Text("\(draft.utf16.count) / \(ProfileEditorRules.statusLimit)") }
                ProfileSaveError(message: errorMessage)
            }
        }
        .navigationTitle("Статус")
        .navigationBarTitleDisplayMode(.inline)
        .toolbar(.visible, for: .navigationBar)
        .toolbar { ToolbarItem(placement: .confirmationAction) {
            Button("Сохранить") { Task { await save() } }
                .disabled(isSaving || draft == original || !ProfileEditorRules.isValidStatus(draft) || account == nil || env.session.accountKey != account)
        } }
        .disabled(isSaving || account == nil || env.session.accountKey != account)
        .onChange(of: env.session.accountKey) { _, current in
            if account != current { draft = ""; errorMessage = nil }
        }
    }

    private func save() async {
        guard !isSaving, ProfileEditorRules.isValidStatus(draft), let account else { return }
        let status = draft
        isSaving = true
        errorMessage = nil
        defer { isSaving = false }
        do {
            try await env.session.sendConfirmedAccountRequest(ProfilePreferenceEndpoints.editStatus(status), for: account)
            await env.session.refreshProfile(for: account)
            if env.session.accountKey == account, !Task.isCancelled { dismiss() }
        } catch {
            if !ProfileRequestFailure.isCancellation(error) { errorMessage = Paginator<Release>.message(for: error) }
        }
    }
}

@MainActor
struct ProfileSocialEditorView: View {
    @Environment(AppEnvironment.self) private var env
    @Environment(\.dismiss) private var dismiss
    let profileID: Int
    @State private var account: ProfileAccountKey?
    @State private var resource = ProfileResource<ProfileSocialResponse>()
    @State private var draft = SocialPagesEditRequest()
    @State private var original: SocialPagesEditRequest?
    @State private var isSaving = false
    @State private var errorMessage: String?

    init(profileID: Int, account: ProfileAccountKey?) {
        self.profileID = profileID
        _account = State(initialValue: account)
    }

    var body: some View {
        ScrollView {
            VStack(alignment: .leading, spacing: 16) {
                ProfileAccountNotice(account: account)
                if account != nil, env.session.accountKey == account {
                    if original != nil {
                        VStack(spacing: GroupedCard.spacing) {
                            ProfileSocialField(name: "ВКонтакте", icon: "SocialVK", site: "vk.com/", text: $draft.vkPage)
                                .groupedCard(.first, fill: Color.primary.opacity(0.08))
                            ProfileSocialField(name: "Telegram", icon: "SocialTelegram", site: "t.me/", text: $draft.tgPage)
                                .groupedCard(.middle, fill: Color.primary.opacity(0.08))
                            ProfileSocialField(name: "Discord", icon: "SocialDiscord", text: $draft.discordPage)
                                .groupedCard(.middle, fill: Color.primary.opacity(0.08))
                            ProfileSocialField(name: "TikTok", icon: "SocialTikTok", text: $draft.ttPage)
                                .groupedCard(.last, fill: Color.primary.opacity(0.08))
                        }
                        // Instagram is hidden by Android, but its stored value must survive saving.
                        Text("Ссылки появятся в вашем профиле, чтобы с вами могли связаться. Вставьте ссылку на страницу или введите никнейм. Кто их видит, можно выбрать в настройках профиля, в разделе «Приватность».")
                            .font(.ax(.subheadline)).foregroundStyle(.secondary)
                            .padding(.horizontal, 18)
                        AndroidWideButton(title: "Сохранить", isBusy: isSaving, isEnabled: draft != original) {
                            Task { await save() }
                        }
                        .padding(.top, 12)
                    } else {
                        ProfileResourceState(resource: resource, title: "Не удалось загрузить социальные сети", retry: load)
                    }
                    ProfileSaveError(message: errorMessage)
                }
            }
            .padding(16)
        }
        .background(Theme.popupBackground.ignoresSafeArea())
        .navigationTitle("Социальные сети")
        .navigationBarTitleDisplayMode(.inline)
        .toolbar(.visible, for: .navigationBar)
        .disabled(isSaving || account == nil || env.session.accountKey != account)
        .task { if original == nil { await load() } }
        .onChange(of: env.session.accountKey) { _, current in
            guard account != current else { return }
            resource.reset()
            draft = SocialPagesEditRequest()
            original = nil
            errorMessage = nil
        }
    }

    private func load() async {
        guard let account, account.profileID == profileID else { return }
        if let response = await resource.load({ try await env.session.sendAccountRequest(ProfilePreferenceEndpoints.social(), for: account) }) {
            draft = SocialPagesEditRequest(response)
            original = draft
        }
    }

    private func save() async {
        guard original != nil, !isSaving, let account, account.profileID == profileID else { return }
        let pages = draft
        isSaving = true
        errorMessage = nil
        defer { isSaving = false }
        do {
            try await env.session.sendConfirmedAccountRequest(ProfilePreferenceEndpoints.editSocial(pages), for: account)
            await env.session.refreshProfile(for: account)
            if env.session.accountKey == account, !Task.isCancelled { dismiss() }
        } catch {
            if !ProfileRequestFailure.isCancellation(error) { errorMessage = Paginator<Release>.message(for: error) }
        }
    }
}

/// One network of the Android page: its name alone while there is nothing in it, then the
/// name small above the site and what is typed after it.
private struct ProfileSocialField: View {
    let name: String
    let icon: String
    /// Shown before a bare name; a pasted link already carries it.
    var site: String?
    @Binding var text: String
    @FocusState private var isFocused: Bool

    private var isOpen: Bool { isFocused || !text.isEmpty }

    var body: some View {
        HStack(spacing: 18) {
            Image(icon).resizable().scaledToFit().frame(width: 26, height: 26).accessibilityHidden(true)
            VStack(alignment: .leading, spacing: 2) {
                if isOpen { Text(name).font(.ax(.caption)).foregroundStyle(.secondary) }
                HStack(spacing: 4) {
                    if isOpen, let site, !text.contains("/") {
                        Text(site).font(.ax(.body)).foregroundStyle(.secondary)
                    }
                    TextField(isOpen ? "никнейм" : name, text: $text)
                        .font(.ax(.body))
                        .textInputAutocapitalization(.never)
                        .autocorrectionDisabled()
                        .keyboardType(.URL)
                        .focused($isFocused)
                        .accessibilityLabel(name)
                }
            }
        }
        .padding(.horizontal, 20)
        .frame(minHeight: 68)
        .contentShape(Rectangle())
        .onTapGesture { isFocused = true }
    }
}

@MainActor
struct ProfilePhotoEditorView: View {
    enum Kind: Equatable { case avatar, cover }
    enum InitialAction: Equatable { case choose, delete }
    private enum Variant: Equatable { case picture, animation }
    @Environment(AppEnvironment.self) private var env
    let kind: Kind
    let profileID: Int
    let account: ProfileAccountKey?
    var initialAction: InitialAction? = nil
    @State private var resource = ProfileResource<ProfilePreferenceResponse>()
    @State private var blog = ProfileResource<ChannelResponse>()
    @State private var currentURL: URL?
    @State private var selected: PhotosPickerItem?
    @State private var image: UIImage?
    @State private var gif: Data?
    @State private var variant: Variant = .picture
    @State private var showsVariantPicker = false
    @State private var showsPhotosPicker = false
    @State private var hasHandledInitialAction = false
    @State private var isBusy = false
    @State private var isConfirmingDelete = false
    @State private var errorMessage: String?

    private var preferences: ProfilePreferenceResponse? { resource.value }

    private var mayEdit: Bool {
        guard let preferences, account?.profileID == profileID, env.session.accountKey == account else { return false }
        if kind == .avatar { return preferences.isChangeAvatarBanned != true }
        return (preferences.channelId ?? 0) > 0 && blog.value?.channel?.id == preferences.channelId
            && blog.value?.channel?.isBlocked != true && blog.errorMessage == nil
    }

    var body: some View {
        Form {
            ProfileAccountNotice(account: account)
            if account != nil, env.session.accountKey == account {
            Section {
                if let image {
                    Image(uiImage: image).resizable().scaledToFit().frame(maxHeight: 260)
                        .frame(maxWidth: .infinity)
                } else {
                    CachedAsyncImage(url: currentURL, maxPixelSize: 1000) { $0.resizable().scaledToFit() } placeholder: {
                        Image(systemName: kind == .avatar ? "person.crop.circle" : "photo")
                            .font(.system(size: 64)).foregroundStyle(.secondary)
                    }
                    .frame(maxWidth: .infinity).frame(height: 220)
                }
                if mayEdit {
                    Button { choosePhoto() } label: { Label(kind == .avatar ? "Изменить фото" : "Выбрать фото", systemImage: "photo.on.rectangle") }
                    if variant == .animation { Text("GIF, максимальный размер 4 МБ").font(.ax(.caption)).foregroundStyle(.secondary) }
                    Button("Сохранить") { Task { await upload() } }.disabled(image == nil)
                    if currentURL != nil {
                        Button("Удалить", role: .destructive) { isConfirmingDelete = true }
                    }
                } else if let preferences {
                    if kind == .avatar, preferences.isChangeAvatarBanned == true {
                        Text("Возможность смены фото временно ограничена.\n\(ProfileDate.text(preferences.banChangeAvatarExpires))")
                    } else {
                        Text(preferences.channelId == nil
                            ? "Для создания обложки нужен блог. Текущий минимальный уровень репутации: \(ProfileCapabilities.minimumBlogReputation(toggles: env.session.toggles))."
                            : "Обложка недоступна. Проверьте загрузку и ограничения канала.")
                    }
                } else { ProfileResourceState(resource: resource, title: "Не удалось загрузить фото", retry: load) }
            }
            ProfileSaveError(message: errorMessage ?? resource.errorMessage ?? blog.errorMessage)
            }
        }
        .navigationTitle(kind == .avatar ? "Фото профиля" : "Обложка")
        .navigationBarTitleDisplayMode(.inline)
        .toolbar(.visible, for: .navigationBar)
        .disabled(isBusy || account == nil || env.session.accountKey != account)
        .task {
            await load()
            guard !hasHandledInitialAction, mayEdit else { return }
            hasHandledInitialAction = true
            if initialAction == .choose { choosePhoto() }
            if initialAction == .delete, currentURL != nil { isConfirmingDelete = true }
        }
        .photosPicker(isPresented: $showsPhotosPicker, selection: $selected, matching: .images)
        .confirmationDialog("Изменить фото", isPresented: $showsVariantPicker, titleVisibility: .visible) {
            Button("Картинка") { setVariant(.picture) }
            Button("Анимация") { setVariant(.animation) }
            Button("Отмена", role: .cancel) { }
        } message: { Text("Для анимации выберите GIF размером не более 4 МБ.") }
        .task(id: selected) {
            guard let selected, let account, env.session.accountKey == account else { return }
            let variant = self.variant
            do {
                guard let data = try await selected.loadTransferable(type: Data.self) else {
                    throw AnixartError.decoding(message: "Не удалось прочитать изображение", path: "photos")
                }
                guard !Task.isCancelled, env.session.accountKey == account, selected == self.selected else { return }
                if variant == .animation {
                    guard ProfileImagePreparation.isValidAvatarGIF(data) else {
                        throw AnixartError.decoding(message: "Выберите GIF размером не более 4 МБ", path: "photos")
                    }
                    gif = data
                } else { gif = nil }
                guard let decoded = ProfileImagePreparation.preview(data) else {
                    throw AnixartError.decoding(message: "Не удалось прочитать изображение", path: "photos")
                }
                image = decoded
            } catch {
                if env.session.accountKey == account, selected == self.selected, !ProfileRequestFailure.isCancellation(error) {
                    errorMessage = Paginator<Release>.message(for: error)
                }
            }
        }
        .onChange(of: env.session.accountKey) { _, current in
            guard account != current else { return }
            resource.reset()
            blog.reset()
            currentURL = nil
            image = nil
            gif = nil
            selected = nil
            showsPhotosPicker = false
            showsVariantPicker = false
            isConfirmingDelete = false
            errorMessage = nil
        }
        .confirmationDialog("Удалить \(kind == .avatar ? "фото профиля" : "обложку")?", isPresented: $isConfirmingDelete, titleVisibility: .visible) {
            Button("Удалить", role: .destructive) { Task { await delete() } }
        }
    }

    private func choosePhoto() {
        if kind == .avatar { showsVariantPicker = true }
        else { setVariant(.picture) }
    }

    private func setVariant(_ variant: Variant) {
        self.variant = variant
        selected = nil
        image = nil
        gif = nil
        errorMessage = nil
        showsPhotosPicker = true
    }

    private func load() async {
        guard let account, account.profileID == profileID else { return }
        if let preferences = await resource.load({ try await env.session.sendAccountRequest(ProfilePreferenceEndpoints.my(), for: account) }) {
            if kind == .avatar { currentURL = AnixartURL.image(preferences.avatar) }
            else if let expectedID = preferences.channelId, expectedID > 0 {
                if let response = await blog.load({
                    let response = try await env.session.sendAccountRequest(ChannelEndpoints.blog(profileID: profileID), for: account)
                    guard response.channel?.id == expectedID else {
                        throw AnixartError.decoding(message: "Ответ не содержит канал профиля", path: "channel/blog/\(profileID)")
                    }
                    return response
                }) { currentURL = AnixartURL.image(response.channel?.cover) }
            }
        }
    }

    private func upload() async {
        guard mayEdit, !isBusy, let image, let account else { return }
        guard let data = gif ?? ProfileImagePreparation.jpeg(image, avatar: kind == .avatar) else {
            errorMessage = "Не удалось подготовить изображение"; return
        }
        isBusy = true
        errorMessage = nil
        defer { isBusy = false }
        do {
            if kind == .avatar {
                let endpoint = gif != nil ? ProfilePreferenceEndpoints.editAvatar(gif: data) : ProfilePreferenceEndpoints.editAvatar(jpeg: data)
                let response = try await env.session.sendConfirmedAccountRequest(endpoint, for: account)
                currentURL = AnixartURL.image(response.avatar)
            } else if let channelID = preferences?.channelId {
                let response = try await env.session.sendConfirmedAccountRequest(ChannelEndpoints.uploadCover(channelID: channelID, jpeg: data), for: account)
                currentURL = AnixartURL.image(response.url)
            }
            self.image = nil
            self.gif = nil
            selected = nil
            errorMessage = nil
            await load()
            await env.session.refreshProfile(for: account)
        } catch {
            if !ProfileRequestFailure.isCancellation(error) { errorMessage = Paginator<Release>.message(for: error) }
        }
    }

    private func delete() async {
        guard mayEdit, !isBusy, let account else { return }
        isBusy = true
        errorMessage = nil
        defer { isBusy = false }
        do {
            if kind == .avatar { try await env.session.sendConfirmedAccountRequest(ProfilePreferenceEndpoints.deleteAvatar(), for: account) }
            else if let id = preferences?.channelId { try await env.session.sendConfirmedAccountRequest(ChannelEndpoints.deleteCover(channelID: id), for: account) }
            image = nil; selected = nil; gif = nil
            currentURL = nil
            await load()
            await env.session.refreshProfile(for: account)
        } catch {
            if !ProfileRequestFailure.isCancellation(error) { errorMessage = Paginator<Release>.message(for: error) }
        }
    }
}

enum ProfileImagePreparation {
    static func preview(_ data: Data) -> UIImage? {
        let options: [CFString: Any] = [
            kCGImageSourceCreateThumbnailFromImageAlways: true,
            kCGImageSourceCreateThumbnailWithTransform: true,
            kCGImageSourceThumbnailMaxPixelSize: 1600
        ]
        guard let source = CGImageSourceCreateWithData(data as CFData, [kCGImageSourceShouldCache: false] as CFDictionary),
              let thumbnail = CGImageSourceCreateThumbnailAtIndex(source, 0, options as CFDictionary) else { return nil }
        return UIImage(cgImage: thumbnail)
    }
    static func isValidAvatarGIF(_ data: Data) -> Bool {
        guard !data.isEmpty, data.count <= ProfileEditorRules.avatarAnimationByteLimit,
              let source = CGImageSourceCreateWithData(data as CFData, nil),
              CGImageSourceGetType(source) as String? == "com.compuserve.gif" else { return false }
        return CGImageSourceGetCount(source) > 0
    }
    static func jpeg(_ image: UIImage, avatar: Bool) -> Data? {
        let size = image.size
        guard size.width > 0, size.height > 0, size.width.isFinite, size.height.isFinite else { return nil }
        let side = min(size.width, size.height)
        let source = avatar ? CGSize(width: side, height: side) : size
        let scale = min(1, (avatar ? 800.0 : 1600.0) / max(source.width, source.height))
        let target = CGSize(width: source.width * scale, height: source.height * scale)
        let format = UIGraphicsImageRendererFormat()
        format.scale = 1
        format.opaque = true
        return UIGraphicsImageRenderer(size: target, format: format).image { context in
            UIColor.white.setFill()
            context.fill(CGRect(origin: .zero, size: target))
            let offset = avatar ? CGPoint(x: -(size.width - side) * scale / 2, y: -(size.height - side) * scale / 2) : .zero
            image.draw(in: CGRect(origin: offset, size: CGSize(width: size.width * scale, height: size.height * scale)))
        }.jpegData(compressionQuality: 0.9)
    }
}

struct ProfileSaveError: View {
    var message: String?
    var body: some View {
        if let message { Section { Text(message).font(.ax(.subheadline)).foregroundStyle(.red) } }
    }
}

enum ProfileDate {
    static func text(_ timestamp: Int?) -> String {
        guard let timestamp, timestamp > 0 else { return "—" }
        return Format.date(Date(timeIntervalSince1970: TimeInterval(timestamp))) ?? "—"
    }

    /// How long ago, which is how Android dates a record.
    static func ago(_ timestamp: Int?) -> String {
        guard let timestamp, timestamp > 0 else { return "—" }
        return Format.relativeDate(Date(timeIntervalSince1970: TimeInterval(timestamp))) ?? "—"
    }

    static func dateTime(_ timestamp: Int?) -> String {
        guard let timestamp, timestamp > 0 else { return "—" }
        return Date(timeIntervalSince1970: TimeInterval(timestamp))
            .formatted(.dateTime.day().month(.wide).year().hour().minute().locale(Locale(identifier: "ru_RU")))
    }
}
