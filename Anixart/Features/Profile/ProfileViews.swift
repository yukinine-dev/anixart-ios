import SwiftUI
import UIKit
import AnixartKit

/// The Profile tab: the signed-in user's own profile, or a sign-in prompt.
@MainActor
struct ProfileTabView: View {
    @Environment(AppEnvironment.self) private var env

    var body: some View {
        NavigationStack { OwnProfileContent() }
            .id(env.session.currentProfileID)
    }
}

/// The same page without a stack of its own, for pushing from the top panel, so the
/// back button leads to where the viewer came from.
@MainActor
struct OwnProfileContent: View {
    @Environment(AppEnvironment.self) private var env

    var body: some View {
        Group {
            if let profileID = env.session.currentProfileID {
                ProfileView(profileID: profileID, isOwnProfile: true)
            } else if env.session.state == .loading {
                LoadingSpinner()
            } else {
                SignInPromptView()
                    .navigationTitle("Профиль")
            }
        }
    }
}

/// Six interchangeable sections, followed by the same watch activity on every tab.
@MainActor
struct ProfileView: View {
    @State private var writeRequest = 0
    /// True while the top of the page is on screen, before any scrolling.
    @State private var pageTopShown = true
    /// False once the banner has mostly scrolled away.
    @State private var bannerShown = true
    @Environment(AppEnvironment.self) private var env
    @Environment(\.appThemePalette) private var palette

    let profileID: Int
    var isOwnProfile = false
    let viewer: ProfileViewerKey?

    @State private var model = ProfileViewModel()
    @State private var installedBadge = ProfileInstalledBadgeModel()
    @State private var isShowingSearch = false
    @State private var searchViewer: ProfileViewerKey?
    @State private var isShowingLoginHistory = false
    @State private var loginHistoryViewer: ProfileViewerKey?
    @State private var notice: String?
    @State private var isChangingRelationship = false
    @State private var pendingBlock: Profile?
    @State private var blockAccount: ProfileAccountKey?
    @State private var report: ProfileReportPresentation?
    @State private var gallery: ProfileGalleryPresentation?
    @State private var showsAvatarEditor = false
    @State private var avatarEditorAction: ProfilePhotoEditorView.InitialAction?
    @State private var showsStatusEditor = false
    @State private var showsReputation = false
    @State private var identityInfo: ProfileInfoPresentation?
    @State private var showsRegistration = false
    @State private var isOrderingBadges = false
    @State private var refreshID = 0
    @State private var blogMutedOverride: Bool?
    @State private var isTogglingBlogMute = false
    @State private var showsShowcaseSettings = false
    @Environment(\.accessibilityReduceMotion) private var reduceMotion
    @AppStorage(DeviceAppearancePreferenceKey.resourceSaving) private var resourceSaving = false
    @Namespace private var sectionHighlight
    @State private var sectionMotion = SelectionMotionIntent<ProfileSection>()

    private var motion: AppMotionPolicy { AppMotionPolicy(reduceMotion: reduceMotion, resourceSaving: resourceSaving) }

    init(profileID: Int, isOwnProfile: Bool = false, viewer: ProfileViewerKey? = nil) {
        self.profileID = profileID
        self.isOwnProfile = isOwnProfile
        self.viewer = viewer
    }

    private var profile: Profile? { model.profile }
    private var isLoading: Bool { model.isLoading }
    private var errorMessage: String? { model.errorMessage }
    private var coverURL: URL? { model.coverURL }
    private var showcased: [Badge] { model.showcased }
    private var section: ProfileSection {
        get { model.section }
        nonmutating set { model.section = newValue }
    }

    private var ownsProfile: Bool {
        env.session.currentProfileID == profileID && (viewer == nil || viewer == env.session.viewerKey)
    }
    private var hasCurrentViewer: Bool { model.viewerKey == env.session.viewerKey }

    var body: some View {
        ScrollView {
            if let viewer, viewer != env.session.viewerKey {
                ProfileViewerNotice(viewer: viewer)
            } else if hasCurrentViewer, let profile {
                VStack(spacing: 0) {
                    identity(profile)
                    actions(profile)
                    if let errorMessage {
                        StatusMessageView(title: "Не удалось обновить профиль", message: errorMessage,
                                          retry: { await load(force: true) })
                    }
                    if !ownsProfile, profile.hasHiddenProfileSections || profile.isSocialHidden == true {
                        privacyNotice
                    }
                    ProfileThemedSection(profile: profile) {
                        VStack(spacing: 0) {
                            sectionChips
                            Group {
                                if isOrderingBadges, let account = model.viewerAccount {
                                    ProfileInlineBadgeOrderView(profileID: profileID, account: account) {
                                        isOrderingBadges = false
                                        Task { await load(force: true) }
                                    }
                                } else { sectionContent(profile) }
                            }
                            .transaction {
                                if sectionMotion.shouldAnimate(section) {
                                    $0.animation = nil; $0.disablesAnimations = true
                                }
                            }
                        }
                        .padding(.top, 12)
                        .padding(.bottom, 16)
                    }
                    // The tabs sit on their own rounded sheet, grey enough that the black
                    // pill of the open tab stands out.
                    .background(Color.primary.opacity(0.11))
                    .clipShape(RoundedRectangle(cornerRadius: 32, style: .continuous))
                    ProfileBlogSection(profile: profile, channel: model.blog, viewer: model.viewerKey,
                                       errorMessage: model.blogErrorMessage, retry: { await load(force: true) },
                                       refreshID: refreshID, writeRequest: writeRequest)
                }
                .padding(.bottom, Theme.Spacing.section)
            } else if isLoading || model.viewerKey != env.session.viewerKey && errorMessage == nil {
                LoadingSpinner().padding(.vertical, 80)
            } else if let errorMessage {
                StatusMessageView(
                    title: "Не удалось загрузить профиль",
                    message: errorMessage,
                    systemImage: "wifi.exclamationmark",
                    retry: { await load(force: true) }
                )
            }
        }
        // As on Android, every profile has only «назад» and a search button on top.
        .toolbar(.visible, for: .navigationBar)
        .toolbar {
            ToolbarItem(placement: .topBarTrailing) {
                Button {
                    searchViewer = model.viewerKey
                    isShowingSearch = true
                } label: { Image(systemName: "magnifyingglass") }
                .accessibilityLabel("Поиск пользователей")
                .disabled(!hasCurrentViewer)
            }
        }
        // «Написать» floats above the bottom bar once the page has been scrolled, as the
        // Android button does.
        .overlay(alignment: .bottomTrailing) {
            if ownsProfile, !pageTopShown, profile != nil {
                Button { writeRequest += 1 } label: { WriteButtonFace() }
                .buttonStyle(.plain)
                .padding(.trailing, 16)
                .padding(.bottom, 10)
                .transition(.scale.combined(with: .opacity))
                .accessibilityLabel("Написать запись")
            }
        }
        .animation(reduceMotion ? nil : .snappy(duration: 0.25), value: pageTopShown)
        // Past the banner the top turns solid, as on Android, down to the row of the back
        // and search buttons, so the page runs neither through the clock nor under the buttons.
        .overlay {
            VStack(spacing: 0) {
                palette.background.color.frame(height: Self.statusBarHeight + 56)
                Spacer(minLength: 0)
            }
            .ignoresSafeArea()
            .opacity(!bannerShown && profile != nil ? 1 : 0)
            .allowsHitTesting(false)
        }
        .animation(reduceMotion ? nil : .easeOut(duration: 0.15), value: bannerShown)
        // The header colours run under the bar, which stays clear and untitled as on Android.
        .toolbarBackground(.hidden, for: .navigationBar)
        .navigationTitle("")
        .navigationBarTitleDisplayMode(.inline)
        .pullToRefresh {
            await load(force: true)
            refreshID += 1
        }
        .task(id: ProfileReloadKey(profileID: profileID, profileRevision: env.session.profileRevision,
                                  sessionRevision: env.session.sessionRevision,
                                  viewerAccount: env.session.accountKey)) { await load(force: true) }
        .onChange(of: env.session.viewerKey) { _, current in
            model.invalidate(for: current)
            installedBadge.invalidate(for: current)
            notice = nil
            pendingBlock = nil
            blockAccount = nil
            report = nil
            gallery = nil
            showsAvatarEditor = false
            showsStatusEditor = false
            showsReputation = false
            identityInfo = nil
            isOrderingBadges = false
            sectionMotion.reset()
            blogMutedOverride = nil
        }
        .navigationDestination(isPresented: $isShowingSearch) { UserSearchView(viewer: searchViewer) }
        .navigationDestination(isPresented: $isShowingLoginHistory) {
            ProfileLoginHistoryView(profileID: profileID, viewer: loginHistoryViewer)
        }
        .popupSheet(item: $report) { ProfileReportView(target: $0) }
        .popupSheet(item: $installedBadge.detail) { presentation in
            installedBadge.sheet(for: presentation)
                .task {
                    await installedBadge.badges.load(profileID: presentation.profileID, session: env.session,
                                                      viewer: presentation.viewer)
                }
        }
        .fullScreenCover(item: $gallery) { ProfileImageGalleryView(urls: $0.urls, initialIndex: $0.initialIndex) }
        .popupSheet(isPresented: $showsReputation) { ProfileReputationHelpView(score: profile?.ratingScore ?? 0) }
        .popupSheet(isPresented: $showsStatusEditor) {
            NavigationStack {
                ProfileStatusEditorView(initialStatus: profile?.status ?? "", account: model.viewerAccount)
                    .toolbar { ToolbarItem(placement: .cancellationAction) { Button("Отмена") { showsStatusEditor = false } } }
            }
        }
        .popupSheet(isPresented: $showsAvatarEditor) {
            NavigationStack {
                ProfilePhotoEditorView(kind: .avatar, profileID: profileID, account: model.viewerAccount,
                                       initialAction: avatarEditorAction)
                    .toolbar { ToolbarItem(placement: .cancellationAction) { Button("Закрыть") { showsAvatarEditor = false } } }
            }
        }
        .confirmationDialog(pendingBlock?.isBlocked == true ? "Разблокировать пользователя?" : "Заблокировать пользователя?", isPresented: Binding(
            get: { pendingBlock != nil }, set: { if !$0 { pendingBlock = nil; blockAccount = nil } }
        ), titleVisibility: .visible) {
            if let target = pendingBlock, let account = blockAccount {
                Button(target.isBlocked == true ? "Разблокировать" : "Заблокировать", role: .destructive) {
                    Task { await toggleBlock(target, for: account) }
                }
            }
            Button("Отмена", role: .cancel) { pendingBlock = nil; blockAccount = nil }
        } message: {
            Text("Блокировка ограничит доступ к странице и ответам и разорвёт дружбу с пользователем.")
        }
        .onChange(of: section) { _, value in if value != .badges { isOrderingBadges = false } }
        .alert("Информация", isPresented: Binding(get: { notice != nil }, set: { if !$0 { notice = nil } })) {
            Button("Понятно", role: .cancel) { notice = nil }
        } message: {
            Text(notice ?? "")
        }
    }

    // MARK: - Header

    // MARK: - Identity

    private static var statusBarHeight: CGFloat {
        UIApplication.shared.connectedScenes.compactMap { $0 as? UIWindowScene }
            .flatMap(\.windows).first(where: \.isKeyWindow)?.safeAreaInsets.top ?? 0
    }

    /// Beta 3: a coloured header (the cover, or else the avatar's own colours) with a
    /// rounded page-coloured sheet over its lower edge and the avatar straddling it.
    private func identity(_ profile: Profile) -> some View {
        VStack(spacing: 0) {
            ProfileHeaderBackdrop(coverURL: coverURL, avatarURL: profile.avatarURL, extendsUnderBar: true)
                .background(alignment: .top) {
                    ScreenVisibilityProbe { pageTopShown = $0 }.frame(height: 1).offset(y: 130)
                }
                .background(alignment: .top) {
                    ScreenVisibilityProbe { bannerShown = $0 }.frame(height: 1).offset(y: 200)
                }
            VStack(spacing: 8) {
            ProfileAvatarControl(profile: profile, isOwnProfile: ownsProfile) { command in
                performAvatarCommand(command, profile: profile)
            }
                .disabled(!hasCurrentViewer)
                .padding(6)
                .background(palette.background.color, in: Circle())
                .padding(.top, -62)
                .padding(.bottom, 4)

            HStack(spacing: 8) {
                if ownsProfile {
                    NavigationLink { ProfileLoginEditorView(profileID: profileID, account: model.viewerAccount) } label: {
                        Text(profile.displayLogin).font(.ax(.title2, .bold)).foregroundStyle(.primary)
                    }
                    .buttonStyle(.plain)
                } else { Text(profile.displayLogin).font(.ax(.title2, .bold)) }
                if profile.isVerified ?? false {
                    VerifiedMark(size: 22, explains: true)
                }
                if let badge = profile.selectedBadge {
                    Button {
                        installedBadge.open(profile: profile, viewer: model.viewerKey, currentViewer: env.session.viewerKey)
                    } label: { ProfileBadgeImage(badge: badge, size: 22) }
                    .buttonStyle(.plain)
                    .accessibilityLabel("Открыть установленный значок")
                    .disabled(!hasCurrentViewer)
                }
                if profile.isSponsor ?? false {
                    Image(systemName: "crown.fill")
                        .font(.ax(.subheadline))
                        .foregroundStyle(Theme.sponsorGold)
                }
            }

            HStack(alignment: .firstTextBaseline, spacing: 8) {
                if let score = profile.ratingScore {
                    ProfileReputationBadge(login: profile.displayLogin, score: score, isOwn: ownsProfile,
                                           viewer: model.viewerKey, infoPresentation: $identityInfo,
                                           onOwnInfo: { identityInfo = nil; showsReputation = true })
                    Text("•").foregroundStyle(.secondary)
                }
                if ownsProfile || profile.isOnline == true {
                    // Online is said by the green dot on the avatar alone.
                    Text("на проекте \(onProject(profile))")
                        .font(.ax(.subheadline)).foregroundStyle(.secondary)
                } else {
                    Button { showsRegistration.toggle() } label: {
                        HStack(spacing: 4) {
                            Text(showsRegistration ? "на проекте с \(registered(profile) ?? "—")" : onlineText(profile))
                                .fixedSize(horizontal: false, vertical: true)
                            Image(systemName: "chevron.right").font(.ax(.caption2))
                        }.font(.ax(.subheadline)).foregroundStyle(.secondary)
                    }.buttonStyle(.plain)
                }
            }
            .padding(.top, 2)
            .padding(.horizontal, 20)

            // The status line, the roles and the friends, in the Android order.
            if let status = profile.status, !status.isEmpty {
                Button { if ownsProfile { showsStatusEditor = true } } label: { Text(status) }
                    .buttonStyle(.plain)
                    .disabled(!ownsProfile)
                    .lineLimit(3)
                    .font(.ax(.body))
                    .foregroundStyle(.primary)
                    .multilineTextAlignment(.center)
                    .padding(.horizontal, 32)
                    .padding(.top, 4)
            }

            // Roles the server gives some accounts (SMM, studios and the like).
            if let roles = profile.roles?.filter({ !($0.name ?? "").isEmpty }), !roles.isEmpty {
                let chips = HStack(spacing: 8) {
                    ForEach(roles) { role in
                        NavigationLink {
                            RoleUsersView(roleID: role.id, roleName: role.name ?? "", viewer: model.viewerKey)
                        } label: { ProfileRoleChip(name: role.name ?? "", hex: role.color) }
                        .buttonStyle(.plain)
                    }
                }
                .padding(.horizontal, 16)
                ViewThatFits(in: .horizontal) {
                    chips
                    ScrollView(.horizontal, showsIndicators: false) { chips }
                }
                .padding(.top, 4)
            }

            // Android shows no friends block for someone without friends.
            if profile.isCountsHidden != true, ownsProfile || (profile.friendCount ?? 0) > 0 {
                friendsRow(profile)
            }
            }
            .frame(maxWidth: .infinity)
            .background(alignment: .top) {
                UnevenRoundedRectangle(topLeadingRadius: 32, topTrailingRadius: 32, style: .continuous)
                    .fill(palette.background.color)
            }
            .padding(.top, -32)
        }
        .frame(maxWidth: .infinity)
    }

    private var privacyNotice: some View {
        Label("У пользователя установлены настройки приватности. Некоторая информация для вас может быть недоступна",
              systemImage: "lock")
            .font(.ax(.subheadline)).foregroundStyle(.secondary)
            .frame(maxWidth: .infinity, alignment: .leading)
            .padding(14)
            .background(Color.primary.opacity(0.08), in: RoundedRectangle(cornerRadius: 18, style: .continuous))
            .padding(.horizontal)
            .padding(.bottom, 14)
    }

    /// «в сети», or when the viewer was last there.
    private func onlineText(_ profile: Profile) -> String {
        guard let seen = Format.commentDate(profile.lastActivityDate) else { return "не в сети" }
        return "был(а) в сети \(seen)"
    }

    private func performAvatarCommand(_ command: ProfileAvatarCommand, profile: Profile) {
        guard hasCurrentViewer else { return }
        switch command {
        case .open:
            guard let url = profile.avatarURL else { return }
            identityInfo = nil
            gallery = ProfileGalleryPresentation(urls: [url], initialIndex: 0)
        case .edit, .delete:
            guard ownsProfile else { return }
            identityInfo = nil
            avatarEditorAction = command == .delete ? .delete : .choose
            showsAvatarEditor = true
        }
    }

    // MARK: - Actions

    @ViewBuilder
    private func actions(_ profile: Profile) -> some View {
        VStack(spacing: 10) {
            HStack(spacing: 12) {
                if ownsProfile {
                    NavigationLink {
                        ProfileEditorView(profileID: profileID, account: model.viewerAccount)
                    } label: {
                        Label("Редактировать профиль", systemImage: "pencil")
                            .font(.ax(.headline))
                            .foregroundStyle(.primary)
                            .lineLimit(1).minimumScaleFactor(0.8)
                            .frame(maxWidth: .infinity, minHeight: 52)
                            .background(Capsule().fill(Color.primary.opacity(0.1)))
                    }
                    .buttonStyle(.plain)
                    .disabled(isLoading || !hasCurrentViewer || model.viewerAccount == nil)
                } else {
                    Button {
                        let account = model.viewerAccount
                        Task { await toggleFriend(profile, for: account) }
                    } label: {
                        Text(friendButtonTitle(profile))
                            .font(.ax(.headline))
                            .foregroundStyle(palette.background.color)
                            .lineLimit(2)
                            .frame(maxWidth: .infinity, minHeight: 52)
                            .padding(.horizontal, 8)
                            .background(Capsule().fill(Color.primary.opacity(0.88)))
                    }
                    .buttonStyle(.plain)
                    .disabled(isChangingRelationship || isLoading || !hasCurrentViewer)
                }

                // On the viewer's own page the networks are edited in «Редактировать профиль».
                if !ownsProfile {
                    ProfileContactButton(profile: profile, viewer: model.viewerKey, infoPresentation: $identityInfo)
                }

                Menu {
                    Button {
                        loginHistoryViewer = model.viewerKey
                        isShowingLoginHistory = true
                    } label: {
                        Label("История никнейма", systemImage: "clock.arrow.circlepath")
                    }
                    .disabled(!hasCurrentViewer)
                    ShareLink(item: AnixartEnvironment.webBaseURL.appendingPathComponent("profile/\(profileID)")) {
                        Label("Поделиться", systemImage: "square.and.arrow.up")
                    }
                    Button {
                        UIPasteboard.general.url = AnixartEnvironment.webBaseURL.appendingPathComponent("profile/\(profileID)")
                        notice = "Ссылка на профиль скопирована"
                    } label: {
                        Label("Скопировать ссылку", systemImage: "doc.on.doc")
                    }
                    if !ownsProfile, env.session.isSignedIn, let blog = model.blog, blog.isDeleted != true {
                        let isMuted = blogMutedOverride ?? (blog.isMuted == true)
                        Button { Task { await setBlogMuted(!isMuted, channelID: blog.id) } } label: {
                            Label(isMuted ? "Показывать блог в ленте" : "Скрыть блог из ленты",
                                  systemImage: isMuted ? "eye" : "eye.slash")
                        }
                        .disabled(isTogglingBlogMute || !hasCurrentViewer || model.viewerAccount == nil)
                    }
                    if !ownsProfile, env.session.isSignedIn {
                        Button(role: .destructive) {
                            if let account = model.viewerAccount {
                                report = ProfileReportPresentation(kind: .profile, entityID: profileID,
                                                                   title: profile.displayLogin, account: account)
                            }
                        } label: { ReportMenuLabel() }
                        .disabled(!hasCurrentViewer || isLoading)
                        Button(role: .destructive) {
                            blockAccount = model.viewerAccount
                            pendingBlock = profile
                        } label: {
                            DestructiveMenuLabel(title: profile.isBlocked == true ? "Разблокировать" : "Заблокировать",
                                                 systemImage: "nosign")
                        }
                        .disabled(isChangingRelationship || isLoading || !hasCurrentViewer || model.viewerAccount == nil)
                    }
                } label: {
                    Image(systemName: "ellipsis")
                        .font(.ax(.headline))
                        .frame(width: 46, height: 46)
                        .background(Theme.raisedSurface, in: Circle())
                }
                .menuOrder(.fixed)
                .foregroundStyle(.primary)
                .accessibilityLabel("Меню профиля")
            }
        }
        .padding(.horizontal)
        .padding(.top, 14)
        .padding(.bottom, 14)
    }

    // MARK: - Friends

    /// Compact: three avatars and the count, centred under the rating.
    private func friendsRow(_ profile: Profile) -> some View {
        let friends = profile.friendsPreview ?? []
        return NavigationLink {
            FriendsView(profileID: profileID, viewer: model.viewerKey)
        } label: {
            HStack(spacing: 10) {
                if !friends.isEmpty {
                    HStack(spacing: -8) {
                        ForEach(friends.prefix(3)) { friend in
                            Avatar(url: friend.avatarURL, size: 28, isOnline: false)
                                .overlay(Circle().stroke(palette.background.color, lineWidth: 2))
                        }
                    }
                }
                Text((profile.friendCount ?? friends.count) == 0 ? "Друзей пока нет" : Plural.friends(profile.friendCount ?? friends.count))
                    .font(.ax(.subheadline, .medium))
                    .foregroundStyle(.primary)
                if ownsProfile, (profile.friendCount ?? friends.count) == 0 {
                    Text("· Наверное, ищут дорогу к тебе")
                        .font(.ax(.subheadline)).foregroundStyle(.secondary)
                        .lineLimit(1).minimumScaleFactor(0.7)
                }
            }
            .padding(.vertical, 4)
            .padding(.horizontal, 12)
            .contentShape(Rectangle())
        }
        .buttonStyle(.plain)
    }

    // MARK: - Sections

    private var sectionChips: some View {
        HStack(spacing: 0) {
            // Tabs that fit stay put; only a row that is too long scrolls.
            ViewThatFits(in: .horizontal) {
                chipRow
                    .frame(maxWidth: .infinity, alignment: .leading)
                    .onChange(of: section) { _, value in if value == section { sectionMotion.complete(value) } }
                ScrollViewReader { reader in
                    ScrollView(.horizontal, showsIndicators: false) { chipRow.padding(.trailing, 36) }
                        .onAppear { reader.scrollTo(section.id, anchor: .center) }
                        .onChange(of: section) { _, value in
                            guard value == section else { return }
                            motion.perform(animated: sectionMotion.shouldAnimate(value)) { reader.scrollTo(value.id, anchor: .center) }
                            sectionMotion.complete(value)
                        }
                        // The chips fade out at the edge instead of being cut off.
                        .mask {
                            HStack(spacing: 0) {
                                Rectangle()
                                LinearGradient(colors: [.black, .clear], startPoint: .leading, endPoint: .trailing)
                                    .frame(width: 36)
                            }
                        }
                }
            }
            if ownsProfile {
                Button { showsShowcaseSettings = true } label: {
                    Image(systemName: "pencil")
                        .font(.ax(.subheadline, .semibold))
                        .frame(width: 36, height: 36)
                        .background(Theme.cardOnTint, in: Circle())
                        .frame(width: 44, height: 44)
                        .contentShape(Rectangle())
                }
                .buttonStyle(.plain)
                .padding(.trailing, 12)
                .padding(.leading, 4)
                .accessibilityLabel("Настройки витрины")
                .disabled(isLoading || !hasCurrentViewer || model.viewerAccount == nil)
                .popupSheet(isPresented: $showsShowcaseSettings) {
                    ProfileShowcaseSettingsSheet(account: model.viewerAccount,
                                                 pinnedTitle: (ProfileSection(rawValue: profile?.pinnedSectionId ?? 0) ?? .statistics).title,
                                                 showcasedCount: showcased.count) {
                        showsShowcaseSettings = false
                        reorderShowcase()
                    }
                }
            }
        }
        .padding(.vertical, 12)
    }

    private var chipRow: some View {
        HStack(spacing: 8) {
            ForEach(profile?.visibleSections ?? []) { candidate in
                Button { selectSection(candidate) } label: {
                    HStack(spacing: 6) {
                        SelectionLabel(title: candidate.title, isSelected: section == candidate,
                                       style: .footnote, systemImage: candidate.systemImage)
                        if candidate.rawValue == (profile?.pinnedSectionId ?? 0) {
                            Image(systemName: "pin.fill").font(.system(size: 11))
                                .accessibilityLabel("Закреплена")
                        }
                    }
                    .padding(.horizontal, 12)
                    .padding(.vertical, 7)
                    .frame(minHeight: 36)
                    .background(Theme.cardOnTint, in: Capsule())
                    .background {
                        SelectionChipBackground(isSelected: section == candidate, shape: Capsule(),
                                                color: Theme.popupBackground, namespace: sectionHighlight)
                    }
                    .overlay {
                        if section == candidate { Capsule().fill(Color.primary.opacity(0.06)).allowsHitTesting(false) }
                    }
                    .foregroundStyle(section == candidate ? .primary : .secondary)
                    .contentShape(Capsule())
                }
                .buttonStyle(.plain)
                .onKeyPress(.return) { selectSection(candidate, fromKeyboard: true); return .handled }
                .onKeyPress(.space) { selectSection(candidate, fromKeyboard: true); return .handled }
                .accessibilityAddTraits(section == candidate ? .isSelected : [])
                .id(candidate.id)
            }
        }
        .padding(.leading)
        .padding(.trailing, 8)
    }

    private func reorderShowcase() {
        if (2...ProfileEditorRules.showcaseLimit).contains(showcased.count) {
            section = .badges
            isOrderingBadges = true
        } else if model.badgeErrorMessage != nil {
            notice = "Не удалось проверить закреплённые значки. Обновите профиль и попробуйте снова."
        } else { notice = "Закрепите хотя бы два значка, чтобы изменить порядок." }
    }

    private func selectSection(_ candidate: ProfileSection, fromKeyboard: Bool = false) {
        guard hasCurrentViewer, section != candidate, profile?.visibleSections.contains(candidate) == true else { return }
        sectionMotion.register(candidate, fromKeyboard: fromKeyboard)
        motion.perform(animated: !fromKeyboard) { section = candidate }
    }

    @ViewBuilder
    private func sectionContent(_ profile: Profile) -> some View {
        switch section {
        case .statistics:
            if profile.isStatsHidden ?? false {
                hiddenNotice
            } else {
                VStack(spacing: GroupedCard.spacing) {
                    ProfileStatisticsSection(profile: profile, profileID: profileID, viewer: model.viewerKey)
                    ProfileActivitySection(profile: profile, viewer: model.viewerKey)
                    ProfileAllListsButton(profile: profile, viewer: model.viewerKey)
                }
            }
        case .votes:
            if profile.isStatsHidden == true { hiddenNotice }
            else { ProfileVotesSection(profile: profile, viewer: model.viewerKey) }
        case .collections:
            if profile.isCountsHidden == true { hiddenCountsNotice }
            else { ProfileCollectionsSection(collections: profile.collectionsPreview ?? [], totalCount: profile.collectionCount,
                                           profileID: profileID, viewer: model.viewerKey) }
        case .comments:
            if profile.isCountsHidden == true { hiddenCountsNotice }
            else { ProfileCommentsSection(profile: profile, viewer: model.viewerKey) }
        case .videos:
            if profile.isCountsHidden == true { hiddenCountsNotice }
            else { ProfileVideosSection(profile: profile, viewer: model.viewerKey) }
        case .badges:
            ProfileBadgesSection(profile: profile, viewer: model.viewerKey,
                                 errorMessage: model.badgeErrorMessage, retry: { await load(force: true) })
        }
    }

    private var hiddenNotice: some View {
        Text("Пользователь предпочёл скрыть свои данные о статистике и истории просмотра.")
            .font(.ax(.subheadline))
            .foregroundStyle(.secondary)
            .multilineTextAlignment(.center)
            .padding(.horizontal, 32)
            .padding(.vertical, 40)
    }

    private var hiddenCountsNotice: some View {
        ProfileEmptySection(message: "Пользователь предпочёл скрыть свои коллекции, комментарии, видео и друзей.")
    }

    // MARK: - Data

    private func load(force: Bool = false, expectedViewer: ProfileViewerKey? = nil) async {
        guard force || profile == nil else { return }
        await model.load(profileID: profileID, session: env.session, viewer: expectedViewer ?? viewer)
    }

    private func toggleFriend(_ profile: Profile, for account: ProfileAccountKey?) async {
        guard env.session.accountKey != nil else {
            env.session.promptSignIn()
            return
        }
        guard let account, env.session.accountKey == account, !isChangingRelationship,
              !isLoading, hasCurrentViewer else { return }
        let relationship = profile.friendRelationship(viewerID: account.profileID)
        isChangingRelationship = true
        defer { isChangingRelationship = false }
        do {
            let response = try await env.session.sendConfirmedAccountRequest(
                relationship == .friend || relationship == .outgoing
                    ? ProfileEndpoints.removeFriend(profileID)
                    : ProfileEndpoints.sendFriendRequest(to: profileID), for: account
            )
            model.applyFriendStatus(response.friendStatus, profileID: profileID)
            await load(force: true, expectedViewer: account.viewerKey)
            await env.session.refreshProfile(for: account)
        } catch {
            if !ProfileRequestFailure.isCancellation(error) {
                if let apiError = error as? AnixartError, case .api(let code, _) = apiError, code == 3,
                   relationship != .friend && relationship != .outgoing {
                    await load(force: true, expectedViewer: account.viewerKey)
                }
                else { notice = ProfileFriendFailure.message(for: error) }
            }
        }
    }

    private func setBlogMuted(_ muted: Bool, channelID: Int) async {
        guard let account = model.viewerAccount, env.session.accountKey == account, !isTogglingBlogMute else { return }
        isTogglingBlogMute = true
        defer { isTogglingBlogMute = false }
        do {
            try await env.session.sendConfirmedAccountRequest(muted ? ChannelEndpoints.hide(channelID: channelID)
                                                             : ChannelEndpoints.unhide(channelID: channelID), for: account)
            blogMutedOverride = muted
            notice = muted ? "Записи блога скрыты из ленты" : "Записи блога снова показываются в ленте"
        } catch {
            if !ProfileRequestFailure.isCancellation(error) { notice = Paginator<Release>.message(for: error) }
        }
    }

    private func toggleBlock(_ profile: Profile, for account: ProfileAccountKey?) async {
        guard let account, env.session.accountKey == account, !isChangingRelationship,
              !isLoading, hasCurrentViewer else { return }
        isChangingRelationship = true
        defer { isChangingRelationship = false }
        do {
            try await env.session.sendConfirmedAccountRequest(profile.isBlocked == true
                ? ProfileEndpoints.unblock(profileID: profileID)
                : ProfileEndpoints.block(profileID: profileID), for: account)
            model.applyBlockState(profile.isBlocked != true, profileID: profileID)
            await load(force: true, expectedViewer: account.viewerKey)
            await env.session.refreshProfile(for: account)
        } catch {
            if !ProfileRequestFailure.isCancellation(error) { notice = Paginator<Release>.message(for: error) }
        }
    }

    private func friendButtonTitle(_ profile: Profile) -> String {
        switch profile.friendRelationship(viewerID: env.session.currentProfileID) {
        case .friend: return "Удалить из друзей"
        case .outgoing: return "Заявка отправлена"
        case .incoming: return "Принять заявку"
        default: return "Добавить в друзья"
        }
    }

    /// «уже 1 час» in an account's first day, «с <дата>» afterwards. Android has both
    /// wordings; where it switches between them is assumed to be a day.
    private func onProject(_ profile: Profile) -> String {
        if let registerDate = profile.registerDate, registerDate > 0,
           let recent = Self.firstDayAge(Date().timeIntervalSince1970 - TimeInterval(registerDate)) {
            return recent
        }
        return "с \(registered(profile) ?? "—")"
    }

    static func firstDayAge(_ seconds: TimeInterval) -> String? {
        guard seconds >= 0, seconds < 86_400 else { return nil }
        let value = Int(seconds)
        if value < 60 { return "уже несколько секунд" }
        let isHours = value >= 3_600
        let count = isHours ? value / 3_600 : value / 60
        let one = isHours ? "час" : "минуту", few = isHours ? "часа" : "минуты", many = isHours ? "часов" : "минут"
        let tail = count % 100, last = count % 10
        let word = (11...14).contains(tail) ? many : (last == 1 ? one : ((2...4).contains(last) ? few : many))
        return "уже \(count) \(word)"
    }

    private func registered(_ profile: Profile) -> String? {
        guard let registerDate = profile.registerDate, registerDate > 0 else { return nil }
        return Format.date(Date(timeIntervalSince1970: TimeInterval(registerDate)))
    }
}

/// A neutral pill with a dot in the role's colour.
struct ProfileRoleChip: View {
    let name: String
    let hex: String?

    var body: some View {
        HStack(spacing: 8) {
            Circle().fill(ProfileRoleColor.color(hex)).frame(width: 9, height: 9)
                .accessibilityHidden(true)
            Text(name).font(.ax(.footnote, .semibold)).lineLimit(1).fixedSize()
        }
        .padding(.horizontal, 12).padding(.vertical, 7)
        .background(Color.primary.opacity(0.11), in: Capsule())
    }
}

/// A role colour as the server writes it, «#RRGGBB» with or without the hash.
enum ProfileRoleColor {
    static func color(_ hex: String?) -> Color {
        var text = (hex ?? "").trimmingCharacters(in: .whitespaces)
        if text.hasPrefix("#") { text.removeFirst() }
        guard text.count == 6, let value = UInt32(text, radix: 16) else { return Theme.accent }
        return ThemeRGB(value).color
    }
}

// MARK: - Statistics

/// The legend, the donut and the watch totals, as the Android statistics tab shows them.
@MainActor
struct ProfileStatisticsSection: View {
    let profile: Profile
    let profileID: Int
    let viewer: ProfileViewerKey?
    @AppStorage(ProfileWatchTimeFormat.storageKey) private var watchTimeFormat = ProfileWatchTimeFormat.daysAndHours.rawValue
    @Environment(AppEnvironment.self) private var env
    @State private var showsHelp = false

    private var slices: [(status: ProfileListStatus, count: Int)] {
        ProfileListStatus.allCases.map { ($0, profile.listCount(for: $0)) }
    }

    /// Beta 3: «В списках» as a card with a bar and a two-column legend, then two number
    /// cards and a card with the genre / audience / theme lines. Lists under 1% are not
    /// drawn in the bar (they stay in the legend), as on Android.
    var body: some View {
        let total = max(1, slices.reduce(0) { $0 + $1.count })
        VStack(spacing: GroupedCard.spacing) {
            VStack(alignment: .leading, spacing: 14) {
                HStack {
                    Text("В списках").font(.ax(.title3, .semibold))
                    Spacer()
                    Text(Format.count(slices.reduce(0) { $0 + $1.count })).font(.ax(.title3)).foregroundStyle(.secondary)
                    // The ⓘ is on the viewer's own page only.
                    if env.session.currentProfileID == profileID {
                        Button { showsHelp = true } label: {
                            Image(systemName: "info.circle").font(.ax(.title3)).foregroundStyle(.secondary)
                                .frame(width: 32, height: 28).contentShape(Rectangle())
                        }
                        .buttonStyle(.plain).accessibilityLabel("Как работает статистика")
                    }
                }
                GeometryReader { geometry in
                    let visible = slices.filter { $0.count * 100 >= total }
                    let widths = ReleaseDetailView.segmentWidths(counts: visible.map(\.count), available: geometry.size.width, gap: 3, minWidth: 0)
                    HStack(spacing: 3) {
                        ForEach(Array(visible.enumerated()), id: \.offset) { index, slice in
                            Rectangle().fill(Theme.listColor(slice.status)).frame(width: widths[index])
                        }
                    }
                    .clipShape(Capsule())
                }
                .frame(height: 14)
                Grid(alignment: .leading, horizontalSpacing: 24, verticalSpacing: 12) {
                    GridRow { legend(.watching); legend(.plan) }
                    GridRow { legend(.completed); legend(.holdOn) }
                    GridRow { legend(.dropped); Color.clear.frame(width: 1, height: 1) }
                }
            }
            .padding(20)
            .frame(maxWidth: .infinity, alignment: .leading)
            .groupedCard(.first)

            HStack(spacing: GroupedCard.spacing) {
                numberCard(Format.exact(profile.watchedEpisodeCount), "серий просмотрено")
                // Under an hour there is no time worth a card.
                if (profile.watchedTime ?? 0) >= 60 {
                    numberCard(watchedTimeText, "время просмотра")
                }
            }
            .fixedSize(horizontal: false, vertical: true)

            let rows = ProfileStatisticsPreferences(profile: profile).rows
            if !rows.isEmpty {
                VStack(alignment: .leading, spacing: 10) {
                    ForEach(rows) { row in statLine(row.title, row.value) }
                }
                .padding(20)
                .frame(maxWidth: .infinity, alignment: .leading)
                .groupedCard(.middle)
            }
        }
        .padding(.horizontal)
        .popupSheet(isPresented: $showsHelp) { ProfileStatisticsHelpView() }
    }

    @ViewBuilder
    private func legend(_ status: ProfileListStatus) -> some View {
        // Android lists every status here, the empty ones too.
        if let slice = slices.first(where: { $0.status == status }) {
            NavigationLink {
                ProfileListView(profileID: profileID, status: status, viewer: viewer)
            } label: {
                HStack(spacing: 8) {
                    Circle().fill(Theme.listColor(status)).frame(width: 13, height: 13)
                    Text(status.title).font(.ax(.body)).foregroundStyle(.secondary).lineLimit(1)
                    Text(Format.count(slice.count)).font(.ax(.body, .semibold)).monospacedDigit().foregroundStyle(.primary).lineLimit(1)
                }
            }
            .buttonStyle(.plain)
        } else {
            Color.clear.frame(width: 1, height: 1)
        }
    }

    private func numberCard(_ value: String, _ caption: String) -> some View {
        VStack(alignment: .leading, spacing: 6) {
            Text(value).font(.ax(.title2, .semibold)).monospacedDigit()
                .fixedSize(horizontal: false, vertical: true)
            Text(caption).font(.ax(.subheadline)).foregroundStyle(.secondary)
        }
        .padding(.horizontal, 20)
        .padding(.vertical, 14)
        .frame(maxWidth: .infinity, maxHeight: .infinity, alignment: .topLeading)
        .groupedCard(.middle)
    }

    private func statLine(_ label: String, _ value: String) -> some View {
        VStack(alignment: .leading, spacing: 3) {
            Text(label.trimmingCharacters(in: CharacterSet(charactersIn: ": ")))
                .font(.ax(.subheadline)).foregroundStyle(.secondary)
            Text(value).font(.ax(.body)).foregroundStyle(.primary)
                .fixedSize(horizontal: false, vertical: true)
        }
        .frame(maxWidth: .infinity, alignment: .leading)
    }

    /// `watchedTime` is reported in minutes.
    private var watchedTimeText: String {
        (ProfileWatchTimeFormat(rawValue: watchTimeFormat) ?? .daysAndHours).text(minutes: profile.watchedTime ?? 0)
    }
}

/// Donut of the five list counts, drawn in the Android chart's colours.
struct DonutChart: View {
    let slices: [(color: Color, value: Int)]

    var body: some View {
        GeometryReader { geometry in
            let side = min(geometry.size.width, geometry.size.height)
            // Android's ring is noticeably thicker than a thin accent stroke.
            let thickness = side * 0.34
            // A fixed floor keeps a thin slice (e.g. 4 of 820) visible as a sliver,
            // which pixel-thin circumference-derived minimums were rounding away.
            let spans = ProfileDonutLayout.spans(values: slices.map(\.value), minimumFraction: 0.014)
            ZStack {
                if spans.isEmpty {
                    Circle()
                        .strokeBorder(.quaternary, lineWidth: thickness)
                } else {
                    ForEach(Array(spans.enumerated()), id: \.offset) { index, span in
                        if span.length > 0 {
                            Circle()
                                .trim(from: span.start, to: span.end)
                                .stroke(slices[index].color, style: StrokeStyle(lineWidth: thickness, lineCap: .butt))
                                .rotationEffect(.degrees(-90))
                                .padding(thickness / 2)
                        }
                    }
                }
            }
            .frame(width: side, height: side)
        }
    }

}

// MARK: - Shared pieces

/// Circular avatar with the Android online dot.
@MainActor
struct Avatar: View {
    let url: URL?
    var size: CGFloat = 44
    var isOnline: Bool = false
    @Environment(\.displayScale) private var displayScale
    @Environment(\.scenePhase) private var scenePhase
    @Environment(\.accessibilityReduceMotion) private var reduceMotion
    @AppStorage(DeviceAppearancePreferenceKey.resourceSaving) private var resourceSaving = false
    @State private var isVisible = false

    var body: some View {
        Group {
            if let url, size >= 88 {
                ProfileThemeTexture(url: url, pixelSize: size * displayScale,
                                    isAnimating: isVisible && scenePhase == .active && !reduceMotion && !resourceSaving) { image, _ in
                    Image(uiImage: image).renderingMode(.original).resizable().scaledToFill()
                } placeholder: { Circle().fill(.quaternary) }
            } else {
                CachedAsyncImage(url: url, maxPixelSize: size, upscalesSmall: true) { $0.resizable().interpolation(.high).scaledToFill() } placeholder: { Circle().fill(.quaternary) }
            }
        }
        .frame(width: size, height: size)
        .clipShape(Circle())
        .onAppear { isVisible = true }
        .onDisappear { isVisible = false }
        .overlay(alignment: .bottomTrailing) {
            if isOnline {
                Circle()
                    .fill(Theme.listColor(.watching))
                    .frame(width: size * 0.22, height: size * 0.22)
                    .overlay(Circle().stroke(Color(.systemBackground), lineWidth: size * 0.035))
            }
        }
    }
}

/// A horizontal strip of releases under a heading, used by several profile sections.
@MainActor
struct ProfilePreviewList: View {
    let title: String
    let releases: [Release]
    let destination: (() -> AnyView)?
    let emptyMessage: String
    var viewer: ProfileViewerKey?

    var body: some View {
        VStack(alignment: .leading, spacing: Theme.Spacing.row) {
            SectionHeader(title: title) {
                if let destination {
                    NavigationLink("Показать все") { destination() }
                        .font(.ax(.subheadline))
                }
            }
            if releases.isEmpty {
                Text(emptyMessage)
                    .font(.ax(.subheadline))
                    .foregroundStyle(.secondary)
                    .padding(.horizontal)
            } else {
                ScrollView(.horizontal, showsIndicators: false) {
                    HStack(alignment: .top, spacing: Theme.Spacing.row) {
                        ForEach(releases) { release in
                            NavigationLink {
                                ReleaseDetailView(releaseID: release.id, preloaded: release, viewer: viewer)
                            } label: {
                                ReleaseCard(release: release)
                            }
                            .buttonStyle(.plain)
                        }
                    }
                    .padding(.horizontal)
                }
            }
        }
    }
}

/// The collections of a profile, as on Android: a row of covers with a second sheet
/// peeking out behind each, and «Все коллекции» underneath.
@MainActor
struct ProfileCollectionsSection: View {
    let collections: [ReleaseCollection]
    var totalCount: Int?
    let profileID: Int
    let viewer: ProfileViewerKey?
    @State private var opened: ReleaseCollection?

    var body: some View {
        VStack(spacing: 18) {
            if collections.isEmpty {
                ProfileEmptySection()
            } else {
                ScrollView(.horizontal, showsIndicators: false) {
                    HStack(alignment: .top, spacing: 14) {
                        ForEach(collections) { collection in
                            // A button, not a link: several links in one scrolling row
                            // would all answer the same tap.
                            Button { opened = collection } label: { ProfileCollectionCard(collection: collection) }
                                .buttonStyle(.plain)
                                .containerRelativeFrame(.horizontal) { width, _ in
                                    collections.count > 1 ? width * 0.84 : width
                                }
                        }
                    }
                    .scrollTargetLayout()
                    .limitedRowOverscroll()
                }
                .scrollTargetBehavior(.viewAligned)
                .contentMargins(.horizontal, 16, for: .scrollContent)
                NavigationLink { ProfileCollectionsView(profileID: profileID, viewer: viewer) } label: {
                    WideCardLabel(title: totalCount.map { "Все коллекции · \(Format.count($0))" } ?? "Все коллекции")
                }
                .buttonStyle(.plain)
                .padding(.horizontal)
            }
        }
        .padding(.top, 4)
        .navigationDestination(item: $opened) { CollectionDetailView(collection: $0, viewer: viewer) }
    }
}

private struct ProfileCollectionCard: View {
    let collection: ReleaseCollection

    var body: some View {
        VStack(alignment: .leading, spacing: 0) {
            // The edge of the sheet behind the cover.
            UnevenRoundedRectangle(topLeadingRadius: 14, topTrailingRadius: 14, style: .continuous)
                .fill(Color.primary.opacity(0.16))
                .frame(height: 8)
                .padding(.horizontal, 14)
            Color.clear
                .aspectRatio(16.0 / 9.0, contentMode: .fit)
                .overlay {
                    CachedAsyncImage(url: collection.coverURL, maxPixelSize: 700) { image in
                        image.resizable().scaledToFill()
                    } placeholder: { Rectangle().fill(.quaternary) }
                }
                .clipShape(RoundedRectangle(cornerRadius: 18, style: .continuous))
                .overlay(alignment: .bottomLeading) {
                    HStack(spacing: 14) {
                        counter(collection.favoriteCount, systemImage: "bookmark")
                        counter(collection.commentCount, systemImage: "bubble.left")
                    }
                    .padding(.horizontal, 12).padding(.vertical, 7)
                    .background(.black.opacity(0.6), in: Capsule())
                    .padding(10)
                }
                .contentShape(RoundedRectangle(cornerRadius: 18, style: .continuous))
            Text(collection.displayTitle)
                .font(.ax(.body, .semibold))
                .foregroundStyle(.primary)
                .lineLimit(2)
                .multilineTextAlignment(.leading)
                .padding(.top, 12)
                .padding(.horizontal, 4)
        }
        .accessibilityElement(children: .combine)
    }

    private func counter(_ value: Int?, systemImage: String) -> some View {
        HStack(spacing: 5) {
            Image(systemName: systemImage)
            Text(Format.count(value)).monospacedDigit()
        }
        .font(.ax(.subheadline, .medium))
        .foregroundStyle(.white)
    }
}

/// All five watch lists of a profile, one link each.
@MainActor
struct ProfileListsView: View {
    let profile: Profile
    var viewer: ProfileViewerKey?

    var body: some View {
        List {
            ForEach(ProfileListStatus.allCases) { status in
                NavigationLink {
                    ProfileListView(profileID: profile.id, status: status, viewer: viewer)
                } label: {
                    HStack {
                        Circle()
                            .fill(Theme.listColor(status))
                            .frame(width: 10, height: 10)
                        Text(status.title)
                        Spacer()
                        Text(Format.count(profile.listCount(for: status)))
                            .foregroundStyle(.secondary)
                            .monospacedDigit()
                    }
                }
            }
        }
        .navigationTitle("Списки")
        .navigationBarTitleDisplayMode(.inline)
    }
}

/// All five watch lists share one owner-specific screen.
@MainActor
struct ProfileListView: View {
    @Environment(AppEnvironment.self) private var env
    @Environment(\.appThemePalette) private var palette

    let profileID: Int
    @State private var status: ProfileListStatus

    @State private var viewer: ProfileViewerKey?
    @State private var paginator: Paginator<Release>?
    @State private var sort: BookmarkSort = .addedDescending
    @State private var actions: ProfileReleaseActionPresentation?
    @State private var randomRelease: Release?
    @State private var isLoadingRandom = false
    @State private var randomError: String?

    init(profileID: Int, status: ProfileListStatus, viewer: ProfileViewerKey? = nil) {
        self.profileID = profileID
        _status = State(initialValue: status)
        _viewer = State(initialValue: viewer)
    }

    var body: some View {
        List {
            ProfileViewerNotice(viewer: viewer)
            if viewer == env.session.viewerKey, let paginator {
                ReleaseListHeader(totalCount: paginator.totalCount, sort: $sort,
                                  canShuffle: !isLoadingRandom && !paginator.items.isEmpty) {
                    Task { await openRandom() }
                }
                .listRowSeparator(.hidden)
                .listRowBackground(Color.clear)
                .listRowInsets(EdgeInsets(top: 4, leading: 16, bottom: 4, trailing: 16))
                PaginatedContent(paginator: paginator, emptyTitle: "Список пуст") { release in
                    ReleaseListRow(release: release, style: .plain) {
                        if let viewer { actions = ProfileReleaseActionPresentation(release: release, viewer: viewer) }
                    }
                    .onTapGesture { randomRelease = release }
                    .listRowSeparator(.hidden)
                    .listRowBackground(Color.clear)
                    .listRowInsets(EdgeInsets(top: 16, leading: 16, bottom: 16, trailing: 12))
                    .accessibilityAddTraits(.isButton)
                }
                ProfileSaveError(message: randomError)
            }
        }
        .listStyle(.plain)
        .navigationTitle("Списки просмотра")
        .navigationBarTitleDisplayMode(.inline)
        .toolbar(.visible, for: .navigationBar)
        .safeAreaInset(edge: .top, spacing: 0) { statusStrip }
        .pullToRefresh { await paginator?.reload() }
        .task(id: "\(status.rawValue)-\(sort.rawValue)") {
            if viewer == nil { viewer = env.session.viewerKey }
            guard let viewer, viewer == env.session.viewerKey else { return }
            let session = env.session
            let id = profileID
            let status = self.status
            let sort = self.sort
            let list = Paginator<Release> { page in
                try await session.sendViewerRequest(BookmarkEndpoints.list(of: id, status: status, page: page, sort: sort), for: viewer)
            }
            paginator = list
            await list.loadFirstPageIfNeeded()
        }
        .onChange(of: env.session.viewerKey) { _, current in
            if viewer != current { paginator = nil; actions = nil; randomRelease = nil; randomError = nil }
        }
        .popupSheet(item: $actions) { ProfileReleaseActionsSheet(target: $0) }
        .navigationDestination(item: $randomRelease) { ReleaseDetailView(releaseID: $0.id, preloaded: $0, viewer: viewer) }
    }

    /// The five lists in one rounded strip, the open one filled.
    private var statusStrip: some View {
        ScrollViewReader { proxy in
            ScrollView(.horizontal, showsIndicators: false) {
                HStack(spacing: 4) {
                    ForEach(ProfileListStatus.allCases) { candidate in
                        Button { status = candidate } label: {
                            Text(candidate.title)
                                .font(.ax(.subheadline, .medium))
                                .foregroundStyle(status == candidate ? Color.primary : Color.secondary)
                                .padding(.horizontal, 18).padding(.vertical, 10)
                                .background(status == candidate ? Theme.accent.opacity(0.3) : Color.clear, in: Capsule())
                                .contentShape(Capsule())
                        }
                        .buttonStyle(.plain)
                        .id(candidate)
                        .accessibilityAddTraits(status == candidate ? .isSelected : [])
                    }
                }
                .padding(4)
                .limitedRowOverscroll()
            }
            .clipShape(Capsule())
            .onAppear { proxy.scrollTo(status, anchor: .center) }
            .onChange(of: status) { _, selected in withAnimation { proxy.scrollTo(selected, anchor: .center) } }
        }
        .floatingStrip()
        .padding(.vertical, 6)
        .background(palette.background.color)
    }

    private func openRandom() async {
        guard !isLoadingRandom, let viewer, viewer == env.session.viewerKey else { return }
        isLoadingRandom = true
        randomError = nil
        defer { isLoadingRandom = false }
        do {
            let response = try await env.session.sendViewerRequest(
                ReleaseEndpoints.randomFromList(profileID: profileID, status: status, extended: true), for: viewer)
            guard let release = response.release else {
                throw AnixartError.decoding(message: "Сервер не вернул случайный релиз", path: "release/random/profile/list")
            }
            randomRelease = release
        } catch {
            if !ProfileRequestFailure.isCancellation(error) { randomError = Paginator<Release>.message(for: error) }
        }
    }
}

/// Everything the profile has voted on.
@MainActor
struct ProfileVotesView: View {
    @Environment(AppEnvironment.self) private var env

    let profileID: Int
    @State private var viewer: ProfileViewerKey?
    @State private var paginator: Paginator<Release>?
    @State private var sort: ProfileVoteSort = .newest
    private let unrated: Bool
    @State private var unratedPreview = ProfileResource<PageableResponse<Release>>()
    @State private var releaseActions: ProfileReleaseActionPresentation?
    @State private var rating: RatingRequest?
    @State private var isVoting = false
    @State private var voteError: String?

    init(profileID: Int, viewer: ProfileViewerKey? = nil, unrated: Bool = false) {
        self.profileID = profileID
        self.unrated = unrated
        _viewer = State(initialValue: viewer)
    }

    private struct RatingRequest: Identifiable {
        let release: Release
        let account: ProfileAccountKey
        var id: Int { release.id }
    }

    private var account: ProfileAccountKey? { viewer?.account }
    private var ownsProfile: Bool { viewer == env.session.viewerKey && account?.profileID == profileID }

    var body: some View {
        List {
            ProfileViewerNotice(viewer: viewer)
            if viewer == env.session.viewerKey, let paginator {
                if ownsProfile, !unrated, let preview = unratedPreview.value, !preview.items.isEmpty {
                    Section {
                        Text("Просмотренные релизы без оценки").font(.ax(.subheadline))
                        NavigationLink("Оценить") { ProfileVotesView(profileID: profileID, viewer: viewer, unrated: true) }
                    }
                }
                Text(paginator.totalCount.map { "\(Format.count($0)) всего" } ?? "—")
                    .font(.ax(.subheadline)).foregroundStyle(.secondary)
                PaginatedContent(paginator: paginator, emptyTitle: unrated ? "Все релизы оценены" : "Оценок пока нет") { release in
                    HStack {
                        NavigationLink {
                            ReleaseDetailView(releaseID: release.id, preloaded: release, viewer: viewer)
                        } label: { ProfileRatedReleaseRow(release: release, unrated: unrated) }
                        if ownsProfile {
                            Button {
                                if let account { rating = RatingRequest(release: release, account: account) }
                            } label: {
                                Image(systemName: "star").font(.ax(.title3)).padding(10)
                            }
                            .buttonStyle(.borderless)
                            .accessibilityLabel("Оценить \(release.displayTitle)")
                            .disabled(isVoting)
                        }
                    }
                    .contextMenu {
                        if let viewer {
                            Button("Действия с релизом") {
                                releaseActions = ProfileReleaseActionPresentation(release: release, viewer: viewer,
                                                                                  includesHistoryRemoval: unrated && ownsProfile)
                            }
                        }
                    }
                }
            }
        }
        .listStyle(.plain)
        .navigationTitle(unrated ? "Оцените релизы" : "Оценки релизов")
        .navigationBarTitleDisplayMode(.inline)
        .toolbar(.visible, for: .navigationBar)
        .toolbar { ToolbarItem(placement: .topBarTrailing) {
            if !unrated {
                Menu {
                    Picker("Сортировка", selection: $sort) {
                        ForEach(ProfileVoteSort.allCases) { Text($0.title).tag($0) }
                    }
                } label: { Image(systemName: "arrow.up.arrow.down") }
            }
        } }
        .pullToRefresh { await paginator?.reload() }
        .task(id: "\(unrated)-\(sort.rawValue)") {
            if viewer == nil { viewer = env.session.viewerKey }
            guard let viewer, viewer == env.session.viewerKey else { return }
            let session = env.session
            let account = viewer.account
            let id = profileID
            let sort = self.sort.rawValue
            let isUnrated = unrated && ownsProfile
            let list = Paginator<Release> { page in
                if isUnrated {
                    guard let account else { throw CancellationError() }
                    return try await session.sendAccountRequest(ProfileEndpoints.unratedReleases(page: page), for: account)
                }
                return try await session.sendViewerRequest(ProfileEndpoints.ratedReleases(profileID: id, page: page, sort: sort), for: viewer)
            }
            paginator = list
            await list.loadFirstPageIfNeeded()
            if ownsProfile, !unrated, let account {
                await unratedPreview.load { try await session.sendAccountRequest(ProfileEndpoints.lastUnratedReleases(), for: account) }
            }
        }
        .onChange(of: env.session.viewerKey) { _, current in
            guard viewer != current else { return }
            paginator = nil
            rating = nil
            voteError = nil
            releaseActions = nil
            unratedPreview.reset()
        }
        .popupSheet(item: $releaseActions) { ProfileReleaseActionsSheet(target: $0) }
        .popupSheet(item: $rating) { request in
            RatingSheet(current: request.release.profileRating, distribution: request.release,
                         onVote: { score in Task { await vote(request, score: score) } },
                         onRemove: { Task { await vote(request, score: nil) } })
                .disabled(env.session.accountKey != request.account)
        }
        .alert("Не удалось сохранить оценку", isPresented: Binding(get: { voteError != nil }, set: { if !$0 { voteError = nil } })) {
            Button("Понятно", role: .cancel) { }
        } message: { Text(voteError ?? "") }
    }

    private func vote(_ request: RatingRequest, score: ReleaseVote?) async {
        guard ownsProfile, request.account == account, !isVoting else { return }
        let list = paginator
        isVoting = true
        voteError = nil
        defer { isVoting = false }
        do {
            if let score { try await env.session.sendConfirmedAccountRequest(ReleaseEndpoints.vote(releaseID: request.release.id, score: score), for: request.account) }
            else { try await env.session.sendConfirmedAccountRequest(ReleaseEndpoints.deleteVote(releaseID: request.release.id), for: request.account) }
            await list?.reload()
            await env.session.refreshProfile(for: request.account)
        } catch {
            if !ProfileRequestFailure.isCancellation(error) { voteError = Paginator<Release>.message(for: error) }
        }
    }
}

/// Russian plural forms, which Android gets from `plurals.xml`.
enum Plural {
    static func friends(_ count: Int) -> String {
        forms(count, one: "друг", few: "друга", many: "друзей")
    }

    static func votes(_ count: Int) -> String {
        forms(count, one: "голос", few: "голоса", many: "голосов", exact: true)
    }

    static func replies(_ count: Int) -> String {
        forms(count, one: "ответ", few: "ответа", many: "ответов")
    }

    static func subscribers(_ count: Int) -> String {
        forms(count, one: "подписчик", few: "подписчика", many: "подписчиков")
    }

    static func comments(_ count: Int) -> String {
        forms(count, one: "комментарий", few: "комментария", many: "комментариев")
    }

    static func episodes(_ count: Int) -> String {
        forms(count, one: "эпизод", few: "эпизода", many: "эпизодов")
    }

    static func collections(_ count: Int) -> String {
        forms(count, one: "коллекция", few: "коллекции", many: "коллекций")
    }

    static func days(_ count: Int) -> String { forms(count, one: "день", few: "дня", many: "дней") }
    static func hours(_ count: Int) -> String { forms(count, one: "час", few: "часа", many: "часов") }

    private static func forms(_ count: Int, one: String, few: String, many: String, exact: Bool = false) -> String {
        let value = "\(exact ? Format.exact(count) : Format.count(count)) "
        let mod100 = count % 100
        if (11...14).contains(mod100) { return value + many }
        switch count % 10 {
        case 1: return value + one
        case 2...4: return value + few
        default: return value + many
        }
    }
}
