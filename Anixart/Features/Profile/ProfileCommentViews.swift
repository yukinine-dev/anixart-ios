import SwiftUI
import AnixartKit

@MainActor
struct ProfileCommentsView: View {
    @Environment(AppEnvironment.self) private var env
    let profileID: Int
    @State private var viewer: ProfileViewerKey?
    @State private var category: ProfileCommentCategory = .releases
    @State private var lists: [ProfileCommentCategory: Paginator<ProfileComment>] = [:]
    @State private var sorts: [ProfileCommentCategory: ProfileCommentSort] = [:]
    @State private var loadedSorts: [ProfileCommentCategory: ProfileCommentSort] = [:]

    private var paginator: Paginator<ProfileComment>? { lists[category] }
    private var sort: ProfileCommentSort {
        get { sorts[category] ?? .newest }
        nonmutating set { sorts[category] = newValue }
    }

    init(profileID: Int, viewer: ProfileViewerKey? = nil) {
        self.profileID = profileID
        _viewer = State(initialValue: viewer)
    }

    var body: some View {
        List {
            ProfileViewerNotice(viewer: viewer)
            if viewer == env.session.viewerKey, let paginator {
                ProfileCommentSortHeader(totalCount: paginator.totalCount,
                                         sort: Binding(get: { sort }, set: { sort = $0 }))
                PaginatedContent(paginator: paginator, emptyTitle: "Комментариев пока нет") { comment in
                    ProfileCommentLink(comment: comment, fallbackCategory: category, viewer: viewer)
                }
            }
        }
        .listStyle(.plain)
        .navigationTitle("Комментарии")
        .navigationBarTitleDisplayMode(.inline)
        .toolbar(.visible, for: .navigationBar)
        .safeAreaInset(edge: .top) {
            ScrollView(.horizontal, showsIndicators: false) {
                HStack(spacing: 12) {
                    ForEach(ProfileCommentCategory.allCases) { candidate in
                        Button { category = candidate } label: {
                            Text(candidate.title + (lists[candidate]?.totalCount.flatMap { $0 > 0 ? " · \(Format.count($0))" : nil } ?? ""))
                                .font(.ax(.subheadline))
                                .padding(10)
                                .background(category == candidate ? Theme.accent.opacity(0.15) : Color.clear, in: Capsule())
                        }
                        .buttonStyle(.plain)
                        .accessibilityAddTraits(category == candidate ? .isSelected : [])
                    }
                }
                .padding(.horizontal)
            }
            .padding(.vertical, 8).background(.bar)
        }
        .pullToRefresh { await paginator?.reload() }
        .task(id: "\(category.rawValue)-\(sort.rawValue)") {
            if viewer == nil { viewer = env.session.viewerKey }
            guard let viewer, viewer == env.session.viewerKey else { return }
            let session = env.session
            let id = profileID
            let category = self.category
            let sort = self.sort
            if loadedSorts[category] != sort || lists[category] == nil {
                lists[category] = Paginator<ProfileComment> { page in
                    try await session.sendViewerRequest(ProfileEndpoints.comments(profileID: id, category: category, page: page, sort: sort.rawValue), for: viewer)
                }
                loadedSorts[category] = sort
            }
            await lists[category]?.loadFirstPageIfNeeded()
        }
        .onChange(of: env.session.viewerKey) { _, current in
            if viewer != current { lists = [:]; sorts = [:]; loadedSorts = [:] }
        }
    }
}

@MainActor
struct ProfileCommentLink: View {
    let comment: ProfileComment
    var fallbackCategory: ProfileCommentCategory?
    var fallbackLocation: ProfileCommentLocation?
    var viewer: ProfileViewerKey?

    var body: some View {
        if let category = comment.category ?? fallbackLocation?.category ?? fallbackCategory {
            VStack(alignment: .leading, spacing: 0) {
                NavigationLink {
                    ProfileCommentDetailView(commentID: comment.id, category: category, preloaded: comment,
                                             fallbackLocation: fallbackLocation, viewer: viewer)
                } label: {
                    ProfileCommentPreviewCard(comment: comment)
                }
                .buttonStyle(.plain)
                if let count = comment.replyCount, count > 0 {
                    NavigationLink("Показать \(Plural.replies(count))") {
                        ProfileCommentDetailView(commentID: comment.threadRootID, category: category,
                                                 preloaded: comment.threadRootID == comment.id ? comment : nil,
                                                 fallbackLocation: fallbackLocation ?? comment.location, viewer: viewer)
                    }
                    .font(.ax(.subheadline)).padding(.leading, 52).padding(.bottom, 10)
                }
            }
            .profileCommentContext(comment, category: category, viewer: viewer)
        } else {
            ProfileCommentPreviewCard(comment: comment)
        }
    }
}

/// The Android card: where the comment was left, the text, then the date with the score
/// on a tinted chip. Many likes give the card an accent frame.
struct ProfileCommentPreviewCard: View {
    let comment: ProfileComment
    /// How many points make a comment stand out. The Android threshold is unknown.
    static let highlightScore = 10

    var body: some View {
        let score = comment.voteCount ?? 0
        VStack(alignment: .leading, spacing: 12) {
            HStack(spacing: 4) {
                Text(ProfileCommentPresentation.parentPrefix(comment)).foregroundStyle(.secondary)
                Text(ProfileCommentPresentation.parentTitle(comment)).fontWeight(.semibold).lineLimit(1)
                Image(systemName: "chevron.right").font(.ax(.caption2)).foregroundStyle(.secondary)
            }
            .font(.ax(.subheadline))
            if comment.isDeleted == true {
                Text("Комментарий удалён").font(.ax(.body)).foregroundStyle(.secondary)
            } else if comment.isSpoiler == true {
                Label("Содержит спойлер", systemImage: "eye.slash").font(.ax(.body)).foregroundStyle(.secondary)
            } else {
                Text(comment.message ?? "").font(.ax(.body)).foregroundStyle(.primary).lineLimit(5)
                    .multilineTextAlignment(.leading)
            }
            HStack(spacing: 14) {
                Text(Format.commentDate(comment.date) ?? "").font(.ax(.subheadline)).foregroundStyle(.secondary)
                Spacer(minLength: 0)
                if let replies = comment.replyCount, replies > 0 {
                    Label(Format.count(replies), systemImage: "bubble.left")
                        .font(.ax(.caption)).foregroundStyle(.secondary)
                }
                Text(Format.count(score)).font(.ax(.subheadline, .semibold)).monospacedDigit()
                    .foregroundStyle(Theme.scoreColor(score))
                    .padding(.horizontal, 12).padding(.vertical, 6)
                    .background(Theme.scoreColor(score).opacity(0.15),
                                in: RoundedRectangle(cornerRadius: 10, style: .continuous))
            }
        }
        .padding(18)
        .frame(maxWidth: .infinity, alignment: .leading)
        .background(Color.primary.opacity(0.08), in: RoundedRectangle(cornerRadius: 18, style: .continuous))
        .overlay {
            RoundedRectangle(cornerRadius: 18, style: .continuous)
                .strokeBorder(score >= Self.highlightScore ? Theme.listColor(.watching).opacity(0.8)
                              : Color.primary.opacity(0.1), lineWidth: 1)
        }
        .contentShape(Rectangle())
    }
}

enum ProfileCommentPresentation {
    static func parentPrefix(_ comment: ProfileComment) -> String {
        if comment.release != nil { return "к релизу" }
        if comment.collection != nil { return "к коллекции" }
        if let article = comment.article {
            return article.value?.channel?.isBlog == true ? "к записи в блоге" : "к записи в канале"
        }
        return "к"
    }

    static func parentTitle(_ comment: ProfileComment) -> String {
        if let release = comment.release { return release.value?.displayTitle ?? "Комментарий к релизу" }
        if let collection = comment.collection { return collection.value?.displayTitle ?? "Комментарий к коллекции" }
        if let article = comment.article { return article.value?.channel?.title ?? "Комментарий к записи" }
        return "Комментарий"
    }
}

@MainActor
struct ProfileCommentDetailView: View {
    @Environment(AppEnvironment.self) private var env
    let commentID: Int
    let category: ProfileCommentCategory
    var preloaded: ProfileComment?
    var fallbackLocation: ProfileCommentLocation?
    /// Author of the record under discussion, when the caller knows it.
    var authorProfileID: Int?
    @State private var resource = ProfileResource<ProfileComment>()
    @State private var parent = ProfileResource<ProfileComment>()
    @State private var replies: Paginator<ProfileComment>?
    @State private var repliesRootID: Int?
    @State private var sort: ProfileCommentSort = .oldest
    @State private var loadedRepliesSort: ProfileCommentSort?
    @State private var loadGeneration = 0
    @State private var composer: ProfileCommentDraft
    @State private var votingIDs = Set<Int>()
    @State private var actionError: String?

    init(commentID: Int, category: ProfileCommentCategory, preloaded: ProfileComment? = nil,
         fallbackLocation: ProfileCommentLocation? = nil, viewer: ProfileViewerKey? = nil, authorProfileID: Int? = nil) {
        self.authorProfileID = authorProfileID
        self.commentID = commentID
        self.category = category
        self.preloaded = preloaded?.id == commentID && (preloaded?.category == nil || preloaded?.category == category) ? preloaded : nil
        self.fallbackLocation = fallbackLocation?.category == category && (fallbackLocation?.parentID ?? 0) > 0 ? fallbackLocation : nil
        _composer = State(initialValue: ProfileCommentDraft(viewer: viewer))
    }

    private var comment: ProfileComment? { resource.value ?? preloaded }
    private var location: ProfileCommentLocation? { comment?.location ?? parent.value?.location ?? fallbackLocation }
    private var rootID: Int { comment?.threadRootID ?? commentID }
    private var hasCurrentViewer: Bool { composer.viewer == env.session.viewerKey }
    private var actionsEnabled: Bool { hasCurrentViewer && comment != nil && !resource.isLoading }
    private var contextComment: ProfileComment? { comment?.location == nil ? parent.value ?? comment : comment }
    private var threadRoot: ProfileComment? { rootID == commentID ? comment : parent.value }
    private var errorMessage: String? { actionError ?? composer.errorMessage }

    var body: some View {
        VStack(spacing: 0) {
            List {
                ProfileViewerNotice(viewer: composer.viewer)
                if hasCurrentViewer, let comment {
                    if let location {
                        Section {
                            NavigationLink {
                                ProfileCommentParentDestination(location: location, comment: contextComment, viewer: composer.viewer)
                            } label: { Text(ProfileCommentPresentation.parentTitle(contextComment ?? comment)).font(.ax(.subheadline)) }
                        }
                    }
                    ProfileCommentSortHeader(totalCount: replies?.totalCount, sort: $sort)
                    if let root = threadRoot {
                        Section {
                            ProfileCommentRow(comment: root, viewer: composer.viewer, onReply: { chooseReply(root) },
                                               onVote: { value in Task { await vote(root, value) } },
                                               isVoting: votingIDs.contains(root.id), actionsEnabled: actionsEnabled,
                                               contextCategory: category, authorProfileID: authorProfileID)
                        }
                    }
                    if let replies {
                        Section {
                            PaginatedContent(paginator: replies, emptyTitle: "Ответов пока нет") { reply in
                                if reply.id != rootID {
                                    ProfileCommentRow(comment: reply, viewer: composer.viewer, onReply: { chooseReply(reply) },
                                                       onVote: { value in Task { await vote(reply, value) } },
                                                       isVoting: votingIDs.contains(reply.id), actionsEnabled: actionsEnabled,
                                                       contextCategory: category, isReply: true,
                                                       authorProfileID: authorProfileID)
                                        .padding(.leading, 32)
                                }
                            }
                        }
                    }
                    ProfileSaveError(message: resource.errorMessage ?? parent.errorMessage)
                } else if composer.viewer == nil || hasCurrentViewer {
                    ProfileResourceState(resource: resource, title: "Не удалось загрузить комментарий", retry: load)
                }
            }
            .listStyle(.plain)
            .pullToRefresh { await refresh() }
            if hasCurrentViewer, location != nil, comment?.isDeleted != true {
                ProfileCommentComposer(draft: $composer.message, isSpoiler: $composer.isSpoiler, viewer: composer.viewer,
                                       replyingTo: composer.replyingTo?.profile?.login,
                                       isSending: composer.isSending || !actionsEnabled,
                                       onCancelReply: { composer.replyingTo = nil }, onSend: { Task { await send() } })
            }
        }
        .navigationTitle("Ответы")
        .navigationBarTitleDisplayMode(.inline)
        .toolbar(.visible, for: .navigationBar)
        .task(id: sort) { await load() }
        .onChange(of: env.session.viewerKey) { _, current in
            guard let viewer = composer.viewer, viewer != current else { return }
            composer.invalidate(for: current)
            loadGeneration += 1
            resource.reset()
            parent.reset()
            replies = nil
            repliesRootID = nil
            loadedRepliesSort = nil
            actionError = nil
        }
        .alert("Комментарии", isPresented: Binding(get: { errorMessage != nil }, set: { if !$0 { clearError() } })) {
            Button("Понятно", role: .cancel) { clearError() }
        } message: { Text(errorMessage ?? "") }
    }

    private func clearError() { actionError = nil; composer.errorMessage = nil }
    private func load() async { await loadThread(refreshReplies: false) }
    private func refresh() async { await loadThread(refreshReplies: true) }

    private func loadThread(refreshReplies: Bool) async {
        let viewer = composer.captureViewer(env.session.viewerKey)
        guard viewer == env.session.viewerKey else { return }
        loadGeneration += 1
        let generation = loadGeneration
        let loaded = await resource.load {
            let response = try await env.session.sendViewerRequest(ProfileCommentEndpoints.comment(id: commentID, category: category), for: viewer)
            guard response.id == commentID, response.id > 0, response.category == nil || response.category == category else {
                throw AnixartError.decoding(message: "Ответ не содержит комментарий", path: "comment/\(commentID)")
            }
            return response
        }
        guard generation == loadGeneration, viewer == env.session.viewerKey, !Task.isCancelled,
              let comment = loaded ?? resource.value else { return }
        let root = comment.threadRootID
        if root != commentID {
            if parent.value?.id != root { parent.reset() }
            await parent.load {
                let response = try await env.session.sendViewerRequest(ProfileCommentEndpoints.comment(id: root, category: category), for: viewer)
                guard response.id == root, response.category == nil || response.category == category else {
                    throw AnixartError.decoding(message: "Ответ не содержит исходный комментарий", path: "comment/\(root)")
                }
                return response
            }
        } else { parent.reset() }
        guard generation == loadGeneration, viewer == env.session.viewerKey, !Task.isCancelled else { return }
        if repliesRootID != root || loadedRepliesSort != sort {
            let session = env.session
            let category = self.category
            let sort = self.sort
            replies = Paginator { page in
                try await session.sendViewerRequest(ProfileCommentEndpoints.replies(commentID: root, category: category, page: page, sort: sort.rawValue), for: viewer)
            }
            repliesRootID = root
            loadedRepliesSort = sort
        }
        if refreshReplies { await replies?.reload() }
        else { await replies?.loadFirstPageIfNeeded() }
    }

    private func chooseReply(_ comment: ProfileComment) {
        guard actionsEnabled, !composer.isSending, comment.isDeleted != true else { return }
        composer.replyingTo = comment
    }

    private func vote(_ comment: ProfileComment, _ value: CommentVote) async {
        guard actionsEnabled, let viewer = composer.viewer, viewer == env.session.viewerKey,
              !votingIDs.contains(comment.id), comment.isDeleted != true, comment.canLike != false else { return }
        guard let account = viewer.account else { env.session.promptSignIn(); return }
        votingIDs.insert(comment.id)
        actionError = nil
        let list = replies
        defer { votingIDs.remove(comment.id) }
        do {
            try await env.session.sendConfirmedAccountRequest(ProfileCommentEndpoints.vote(commentID: comment.id, category: category, vote: value), for: account)
            if comment.id == commentID || comment.id == rootID { await refresh() }
            else { await list?.reload() }
        } catch {
            if !ProfileRequestFailure.isCancellation(error) { actionError = Paginator<Release>.message(for: error) }
        }
    }

    private func send() async {
        guard actionsEnabled, let location, let account = composer.viewer?.account else { return }
        if await composer.send(at: location, parentCommentID: rootID,
                               defaultReplyToProfileID: comment?.profile?.id, session: env.session) {
            await refresh()
            await env.session.refreshProfile(for: account)
        }
    }
}

@MainActor
struct ProfileCommentsAtLocationView: View {
    @Environment(AppEnvironment.self) private var env
    let location: ProfileCommentLocation
    @State private var paginator: Paginator<ProfileComment>?
    @State private var composer: ProfileCommentDraft
    @State private var sort: ProfileCommentSort = .newest
    @State private var votingIDs = Set<Int>()
    @State private var actionError: String?
    @State private var openedThread: ProfileComment?

    var authorProfileID: Int?

    init(location: ProfileCommentLocation, viewer: ProfileViewerKey? = nil, authorProfileID: Int? = nil) {
        self.authorProfileID = authorProfileID
        self.location = location
        _composer = State(initialValue: ProfileCommentDraft(viewer: viewer))
    }

    var body: some View {
        VStack(spacing: 0) {
            List {
                ProfileViewerNotice(viewer: composer.viewer)
                if composer.viewer == env.session.viewerKey, let paginator {
                    ProfileCommentSortHeader(totalCount: paginator.totalCount, sort: $sort)
                    PaginatedContent(paginator: paginator, emptyTitle: "Комментариев пока нет") { comment in
                        CommentThreadBlock(replyCount: comment.replyCount ?? 0, onOpenReplies: { openedThread = comment }) {
                            ProfileCommentRow(comment: comment, viewer: composer.viewer,
                                              onReply: { if !composer.isSending { composer.replyingTo = comment } },
                                              onVote: { value in Task { await vote(comment, value: value) } },
                                              isVoting: votingIDs.contains(comment.id), actionsEnabled: !composer.isSending,
                                              contextCategory: location.category, authorProfileID: authorProfileID)
                        }
                        .listRowSeparator(.hidden)
                        .listRowBackground(Color.clear)
                    }
                    ProfileSaveError(message: actionError)
                }
            }
            .listStyle(.plain)
            .pullToRefresh { await paginator?.reload() }
            .navigationDestination(item: $openedThread) { comment in
                ProfileCommentDetailView(commentID: comment.threadRootID, category: location.category,
                                         preloaded: comment.threadRootID == comment.id ? comment : nil,
                                         fallbackLocation: location, viewer: composer.viewer,
                                         authorProfileID: authorProfileID)
            }
            ProfileCommentComposer(draft: $composer.message, isSpoiler: $composer.isSpoiler, viewer: composer.viewer,
                                   replyingTo: composer.replyingTo?.profile?.login,
                                   isSending: composer.isSending,
                                   onCancelReply: { composer.replyingTo = nil },
                                   onSend: { Task { await send() } })
        }
        .navigationTitle("Комментарии")
        .navigationBarTitleDisplayMode(.inline)
        .toolbar(.visible, for: .navigationBar)
        .task(id: sort) {
            let viewer = composer.captureViewer(env.session.viewerKey)
            guard viewer == env.session.viewerKey else { return }
            let session = env.session
            let location = self.location
            let sort = self.sort
            paginator = Paginator { page in try await session.sendViewerRequest(ProfileCommentEndpoints.all(at: location, page: page, sort: sort.rawValue), for: viewer) }
            await paginator?.loadFirstPageIfNeeded()
        }
        .onChange(of: env.session.viewerKey) { _, current in
            composer.invalidate(for: current)
            if composer.viewer != current { paginator = nil; actionError = nil }
        }
        .alert("Не удалось отправить", isPresented: Binding(get: { composer.errorMessage != nil }, set: { if !$0 { composer.errorMessage = nil } })) {
            Button("Понятно", role: .cancel) { composer.errorMessage = nil }
        } message: { Text(composer.errorMessage ?? "") }
    }

    private func send() async {
        guard let account = composer.viewer?.account else { env.session.promptSignIn(); return }
        let list = paginator
        if await composer.send(at: location, parentCommentID: composer.replyingTo?.threadRootID, session: env.session) {
            await list?.reload()
            await env.session.refreshProfile(for: account)
        }
    }

    private func vote(_ comment: ProfileComment, value: CommentVote) async {
        guard composer.viewer == env.session.viewerKey, !composer.isSending,
              !votingIDs.contains(comment.id), comment.isDeleted != true, comment.canLike != false else { return }
        guard let account = composer.viewer?.account else { env.session.promptSignIn(); return }
        votingIDs.insert(comment.id)
        actionError = nil
        defer { votingIDs.remove(comment.id) }
        do {
            try await env.session.sendConfirmedAccountRequest(ProfileCommentEndpoints.vote(commentID: comment.id,
                                                                                         category: location.category,
                                                                                          vote: value), for: account)
            await paginator?.reload()
        } catch { if !ProfileRequestFailure.isCancellation(error) { actionError = Paginator<Release>.message(for: error) } }
    }
}

@MainActor
struct ProfileCommentRow: View {
    let comment: ProfileComment
    var viewer: ProfileViewerKey?
    var onReply: (() -> Void)?
    var onVote: ((CommentVote) -> Void)?
    var isVoting = false
    var actionsEnabled = true
    var contextCategory: ProfileCommentCategory?
    /// Replies on the «Ответы» screen are indented and carry a smaller avatar.
    var isReply = false
    /// The record's author; their comments carry an «Автор» tag.
    var authorProfileID: Int? = nil
    private var isByAuthor: Bool { authorProfileID != nil && comment.profile?.id == authorProfileID }
    /// Many likes frame the comment, on records only.
    private var isPopular: Bool {
        (contextCategory ?? comment.category) == .articles
            && (comment.voteCount ?? 0) >= ProfileCommentPreviewCard.highlightScore
    }
    @State private var revealsSpoiler = false
    /// A NavigationLink inside a List row draws a disclosure chevron and splits the
    /// row into columns, so the profile is opened from buttons instead.
    @State private var openedProfileID: Int?

    var body: some View {
        HStack(alignment: .top, spacing: 18) {
            if let profile = comment.profile {
                Button { openedProfileID = profile.id } label: { Avatar(url: AnixartURL.image(profile.avatar), size: isReply ? 36 : 44) }
                    .buttonStyle(.plain)
            }
            VStack(alignment: .leading, spacing: 8) {
                // Name and date share a line, as in the Android thread.
                HStack(spacing: 8) {
                    if let profile = comment.profile {
                        Button(profile.login ?? "Пользователь") { openedProfileID = profile.id }
                            .buttonStyle(.plain).font(.ax(.body, .medium)).lineLimit(1)
                        if profile.isVerified == true { VerifiedMark(size: 18) }
                        CommentAuthorBadge(url: profile.badgeUrl, type: profile.badgeType, name: profile.badgeName)
                        if profile.isSponsor == true { Image(systemName: "crown.fill").foregroundStyle(Theme.sponsorGold) }
                    } else { Text("Пользователь").font(.ax(.body, .medium)) }
                    if isByAuthor { CommentAuthorTag() }
                    Text((Format.commentDate(comment.date) ?? ProfileDate.text(comment.timestamp)) + (comment.isEdited == true ? " • изменён" : ""))
                        .font(.ax(.subheadline)).foregroundStyle(.secondary).lineLimit(1).fixedSize()
                    Spacer(minLength: 0)
                }
                if comment.isDeleted == true {
                    Text("Комментарий удалён").font(.ax(.subheadline)).foregroundStyle(.secondary)
                } else if comment.isSpoiler == true, !revealsSpoiler {
                    Button { revealsSpoiler = true } label: {
                        VStack(spacing: 4) {
                            Text("Комментарий может содержать спойлер.").font(.ax(.subheadline)).foregroundStyle(.secondary)
                            Text("Нажмите, чтобы прочитать").font(.ax(.subheadline, .medium)).foregroundStyle(.primary.opacity(0.85))
                        }
                        .multilineTextAlignment(.center)
                        .frame(maxWidth: .infinity)
                        .padding(.horizontal, 12).padding(.vertical, 14)
                        .background(Color.primary.opacity(0.1), in: RoundedRectangle(cornerRadius: 20, style: .continuous))
                    }
                    .buttonStyle(.plain)
                } else {
                    Text(comment.message ?? "").font(.ax(.body)).textSelection(.enabled)
                        .fixedSize(horizontal: false, vertical: true)
                }
                if let episode = comment.postedAtEpisode, episode >= 0, (contextCategory ?? comment.category) == .releases {
                    Text(episode == 0 ? "На момент анонса" : "На момент выхода \(episode) серии")
                        .font(.ax(.caption)).foregroundStyle(.secondary)
                }
                if comment.isDeleted != true {
                    HStack(spacing: 14) {
                        if let onReply {
                            Button("Ответить", action: onReply).buttonStyle(.plain).foregroundStyle(.secondary)
                                .disabled(!actionsEnabled)
                        }
                        Spacer(minLength: 0)
                        voteButton(.negative, icon: "chevron.down")
                        Text(Format.count(comment.voteCount)).monospacedDigit()
                            .foregroundStyle(Theme.scoreColor(comment.voteCount ?? 0))
                        voteButton(.positive, icon: "chevron.up")
                    }
                    .font(.ax(.subheadline))
                }
            }
        }
        .padding(.vertical, 8)
        .padding(.horizontal, isPopular ? 10 : 0)
        .background {
            if isPopular {
                RoundedRectangle(cornerRadius: 18, style: .continuous).fill(Theme.listColor(.watching).opacity(0.08))
                    .overlay(RoundedRectangle(cornerRadius: 18, style: .continuous)
                        .strokeBorder(Theme.listColor(.watching).opacity(0.6), lineWidth: 1))
            }
        }
        .profileCommentContext(comment, category: contextCategory ?? comment.category, viewer: viewer)
        .navigationDestination(item: $openedProfileID) { id in
            ProfileView(profileID: id, viewer: viewer)
        }
    }

    private func voteButton(_ value: CommentVote, icon: String) -> some View {
        Button { onVote?(value) } label: {
            Image(systemName: icon).foregroundStyle(value.isSelected(currentVote: comment.vote) ? Theme.accent : Color.secondary)
                .padding(.vertical, 6)
        }
        .buttonStyle(.plain)
        .disabled(!actionsEnabled || onVote == nil || isVoting || comment.canLike == false)
        .accessibilityLabel(value == .positive ? "Нравится" : "Не нравится")
    }
}

/// «Автор» beside the name of the person who wrote the record.
struct CommentAuthorTag: View {
    var body: some View {
        Text("Автор").font(.ax(.caption2, .semibold)).foregroundStyle(Theme.accent).lineLimit(1).fixedSize()
            .padding(.horizontal, 6).padding(.vertical, 2)
            .background(Theme.accent.opacity(0.15), in: Capsule())
    }
}

@MainActor
struct ProfileCommentComposer: View {
    @Environment(AppEnvironment.self) private var env
    @Binding var draft: String
    @Binding var isSpoiler: Bool
    let viewer: ProfileViewerKey?
    var replyingTo: String?
    var isSending: Bool
    var onCancelReply: (() -> Void)?
    let onSend: () -> Void

    var body: some View {
        VStack(alignment: .leading, spacing: 10) {
            Divider()
            if let viewer, viewer != env.session.viewerKey {
                Text("Сессия изменилась. Откройте комментарии заново.")
                    .font(.ax(.subheadline)).foregroundStyle(.secondary).padding()
            } else if viewer?.account != nil {
                if let replyingTo {
                    HStack {
                        Text("Ответ \(replyingTo)").font(.ax(.caption)).foregroundStyle(.secondary)
                        Button { onCancelReply?() } label: { Image(systemName: "xmark.circle.fill") }
                            .buttonStyle(.plain).accessibilityLabel("Отменить ответ")
                            .disabled(isSending)
                    }
                    .padding(.horizontal)
                }
                TextField("Ваш комментарий", text: $draft, axis: .vertical).font(.ax(.body)).lineLimit(1...4).padding(.horizontal)
                    .disabled(isSending)
                HStack(spacing: 12) {
                    Button { isSpoiler.toggle() } label: {
                        Label("Спойлер", systemImage: isSpoiler ? "eye.slash.fill" : "eye.slash")
                            .padding(.horizontal, 14).padding(.vertical, 9)
                            .background {
                                if isSpoiler { Capsule().fill(Theme.accent.opacity(0.22)) }
                                else { Capsule().stroke(.quaternary, lineWidth: 1) }
                            }
                            .foregroundStyle(isSpoiler ? Theme.accent : Color.primary)
                    }
                    .buttonStyle(.plain)
                    Link(destination: AnixartEnvironment.webBaseURL.appendingPathComponent("rules")) {
                        Label("Правила", systemImage: "list.clipboard")
                            .padding(.horizontal, 14).padding(.vertical, 9)
                            .overlay(Capsule().stroke(.quaternary, lineWidth: 1))
                            .foregroundStyle(Color.primary)
                    }
                    Spacer()
                    Button(action: onSend) {
                        CommentSendLabel(isSending: isSending)
                    }
                    .buttonStyle(.plain)
                    .disabled(draft.trimmingCharacters(in: .whitespacesAndNewlines).isEmpty)
                    .accessibilityLabel("Отправить комментарий")
                }
                .font(.ax(.subheadline)).padding(.horizontal).padding(.bottom, 10)
                .disabled(isSending)
            } else {
                Button("Войдите, чтобы комментировать") { env.session.promptSignIn() }
                    .frame(maxWidth: .infinity).padding(.vertical, 12)
            }
        }
        .background(Theme.composerBackground)
    }
}

@MainActor
struct ProfileCommentParentDestination: View {
    let location: ProfileCommentLocation
    var comment: ProfileComment?
    var viewer: ProfileViewerKey?
    var body: some View {
        switch location.category {
        case .releases:
            ReleaseDetailView(releaseID: location.parentID, preloaded: comment?.release?.value, viewer: viewer)
        case .collections:
            ProfileCollectionDestination(collectionID: location.parentID, preloaded: comment?.collection?.value, viewer: viewer)
        case .articles:
            ProfileArticleView(articleID: location.parentID, preloaded: comment?.article?.value, viewer: viewer)
        }
    }
}

@MainActor
struct ProfileCollectionDestination: View {
    @Environment(AppEnvironment.self) private var env
    let collectionID: Int
    var preloaded: ReleaseCollection?
    @State private var viewer: ProfileViewerKey?
    @State private var resource = ProfileResource<CollectionResponse>()

    init(collectionID: Int, preloaded: ReleaseCollection? = nil, viewer: ProfileViewerKey? = nil) {
        self.collectionID = collectionID
        self.preloaded = preloaded?.id == collectionID ? preloaded : nil
        _viewer = State(initialValue: viewer)
    }

    var body: some View {
        Group {
            if let viewer, viewer != env.session.viewerKey {
                ProfileViewerNotice(viewer: viewer)
            } else if viewer == env.session.viewerKey, let collection = resource.value?.collection ?? preloaded {
                CollectionDetailView(collection: collection, viewer: viewer)
            } else {
                ProfileResourceState(resource: resource, title: "Не удалось загрузить коллекцию", retry: load)
            }
        }
        .navigationTitle("Коллекция")
        .navigationBarTitleDisplayMode(.inline)
        .toolbar(.visible, for: .navigationBar)
        .task {
            if viewer == nil { viewer = env.session.viewerKey }
            await load()
        }
        .onChange(of: env.session.viewerKey) { _, current in
            if viewer != current { resource.reset() }
        }
    }

    private func load() async {
        guard let viewer, viewer == env.session.viewerKey else { return }
        await resource.load {
            let response = try await env.session.sendViewerRequest(CollectionEndpoints.collection(id: collectionID), for: viewer)
            guard response.collection?.id == collectionID else {
                throw AnixartError.decoding(message: "Ответ не содержит коллекцию", path: "collection/\(collectionID)")
            }
            return response
        }
    }
}
