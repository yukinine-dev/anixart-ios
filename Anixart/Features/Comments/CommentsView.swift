import SwiftUI
import AnixartKit

/// All comments for a release, with a composer at the bottom.
@MainActor
struct CommentsView: View {
    @Environment(AppEnvironment.self) private var env

    let releaseID: Int
    let releaseTitle: String
    let initialReplyTo: ReleaseComment?

    @State private var paginator: Paginator<ReleaseComment>?
    @State private var sort = ProfileCommentSort.newest.rawValue
    @State private var composer: ProfileCommentDraft
    @State private var votingIDs = Set<Int>()
    @State private var actionError: String?
    @State private var openThread: ReleaseComment?

    init(releaseID: Int, releaseTitle: String, viewer: ProfileViewerKey? = nil,
         initialReplyTo: ReleaseComment? = nil) {
        self.releaseID = releaseID
        self.releaseTitle = releaseTitle
        self.initialReplyTo = initialReplyTo
        _composer = State(initialValue: ProfileCommentDraft(viewer: viewer))
    }

    private var hasCurrentViewer: Bool { composer.viewer == env.session.viewerKey }
    private var errorMessage: String? { actionError ?? composer.errorMessage }

    var body: some View {
        VStack(spacing: 0) {
            List {
                ProfileViewerNotice(viewer: composer.viewer)
                if hasCurrentViewer, let paginator {
                    sortHeader(total: paginator.totalCount)
                    PaginatedContent(
                        paginator: paginator,
                        emptyTitle: "Нет комментариев",
                        emptyMessage: "Будьте первым, кто поделится впечатлением"
                    ) { comment in
                        CommentRow(
                            comment: comment,
                            onReply: { if !composer.isSending { composer.replyingTo = ProfileComment(releaseComment: comment) } },
                            onVote: { vote in Task { await self.vote(comment, vote) } },
                            onOpenReplies: { openThread = comment },
                            isVoting: votingIDs.contains(comment.id),
                            actionsEnabled: !composer.isSending
                        )
                    }
                }
            }
            .listStyle(.plain)
            // Android separates comments by space only.
            .listRowSeparator(.hidden)
            .pullToRefresh { await paginator?.reload() }

            CommentComposerBar(composer: composer) { await send() }
        }
        .navigationTitle("Комментарии")
        .navigationBarTitleDisplayMode(.inline)
        .navigationDestination(item: $openThread) { comment in
            CommentThreadView(comment: comment, releaseID: releaseID, viewer: composer.viewer)
        }
        .task(id: sort) {
            let viewer = composer.captureViewer(env.session.viewerKey)
            guard viewer == env.session.viewerKey else { return }
            if composer.replyingTo == nil, let initialReplyTo {
                composer.replyingTo = ProfileComment(releaseComment: initialReplyTo)
            }
            let session = env.session
            let id = releaseID
            let currentSort = sort
            paginator = Paginator { page in
                try await session.sendViewerRequest(CommentEndpoints.comments(releaseID: id, page: page, sort: currentSort), for: viewer)
            }
            await paginator?.loadFirstPageIfNeeded()
        }
        .onChange(of: env.session.viewerKey) { _, current in
            composer.invalidate(for: current)
            if composer.viewer != current { paginator = nil; openThread = nil; actionError = nil }
        }
        .alert("Комментарии", isPresented: Binding(
            get: { errorMessage != nil },
            set: { if !$0 { clearError() } }
        )) {
            Button("Понятно", role: .cancel) { clearError() }
        } message: {
            Text(errorMessage ?? "")
        }
    }

    /// «N всего» and the sort pill above the first comment, as on Android.
    private func sortHeader(total: Int?) -> some View {
        HStack(spacing: 12) {
            Text(total.map { "\(Format.count($0)) всего" } ?? " ")
                .font(.ax(.subheadline)).foregroundStyle(.secondary).monospacedDigit()
            Spacer(minLength: 0)
            Menu {
                Picker("Сортировка", selection: $sort) {
                    ForEach(ProfileCommentSort.allCases) { Text($0.title).tag($0.rawValue) }
                }
            } label: {
                HStack(spacing: 8) {
                    Image(systemName: "line.3.horizontal.decrease")
                    Text(ProfileCommentSort(rawValue: sort)?.title ?? "").lineLimit(1)
                    Image(systemName: "chevron.down").font(.system(size: 12, weight: .semibold))
                }
                .font(.ax(.subheadline, .medium)).foregroundStyle(Color.primary)
                .padding(.horizontal, 16).frame(height: 44)
                .background(Color.primary.opacity(0.09), in: Capsule())
            }
            .accessibilityLabel("Сортировка")
        }
        .listRowSeparator(.hidden)
    }

    /// The server toggles repeated `1` / `2` requests, as the Android arrows do.
    private func vote(_ comment: ReleaseComment, _ vote: CommentVote) async {
        guard hasCurrentViewer, !votingIDs.contains(comment.id), comment.isDeleted != true, comment.canLike != false else { return }
        guard let account = composer.viewer?.account else {
            env.session.promptSignIn()
            return
        }
        votingIDs.insert(comment.id)
        actionError = nil
        let list = paginator
        defer { votingIDs.remove(comment.id) }
        do {
            try await env.session.sendConfirmedAccountRequest(CommentEndpoints.vote(commentID: comment.id, vote: vote), for: account)
            AppHaptics.shared.play(.voteCast)
            await list?.reload()
        } catch {
            if hasCurrentViewer, !ProfileRequestFailure.isCancellation(error) {
                actionError = Paginator<Release>.message(for: error)
                AppHaptics.shared.play(.error)
            }
        }
    }

    private func send() async {
        let list = paginator
        let account = composer.viewer?.account
        let location = ProfileCommentLocation(category: .releases, parentID: releaseID)
        if await composer.send(at: location, parentCommentID: composer.replyingTo?.threadRootID, session: env.session) {
            AppHaptics.shared.play(.commentSent)
            await list?.reload()
            if let account { await env.session.refreshProfile(for: account) }
        } else {
            AppHaptics.shared.play(.commentFailed)
        }
    }

    private func clearError() { actionError = nil; composer.errorMessage = nil }
}

/// The comment field with its Спойлер / Правила chips and send button.
@MainActor
struct CommentComposerBar: View {
    @Environment(AppEnvironment.self) private var env
    @Bindable var composer: ProfileCommentDraft
    var showsDivider = true
    let onSend: () async -> Void

    var body: some View {
        VStack(alignment: .leading, spacing: 10) {
            if showsDivider { Divider() }
            if let viewer = composer.viewer, viewer != env.session.viewerKey {
                Text("Сессия изменилась. Откройте комментарии заново.")
                    .font(.ax(.subheadline)).foregroundStyle(.secondary).padding()
            } else if composer.viewer?.account != nil {
                if let replyingTo = composer.replyingTo {
                    HStack(spacing: 8) {
                        Text("Ответ \(replyingTo.profile?.login ?? "Пользователь")")
                            .font(.ax(.caption))
                            .foregroundStyle(.secondary)
                        Button {
                            composer.replyingTo = nil
                        } label: {
                            Image(systemName: "xmark.circle.fill").foregroundStyle(.secondary)
                        }
                        .buttonStyle(.plain)
                        .disabled(composer.isSending)
                    }
                    .padding(.horizontal)
                }

                TextField("Ваш комментарий", text: $composer.message, axis: .vertical)
                    .font(.ax(.title3))
                    .lineLimit(1...4)
                    .padding(.horizontal)
                    .disabled(composer.isSending)

                if !showsDivider, let message = composer.errorMessage {
                    // The full-screen list shows this in an alert; inline there is none.
                    Text(message).font(.ax(.caption)).foregroundStyle(.red).padding(.horizontal)
                }

                HStack(spacing: 12) {
                    Button {
                        composer.isSpoiler.toggle()
                    } label: {
                        Label("Спойлер", systemImage: composer.isSpoiler ? "eye.slash.fill" : "eye.slash")
                            .font(.ax(.subheadline))
                            .padding(.horizontal, 14)
                            .padding(.vertical, 9)
                            .background {
                                if composer.isSpoiler {
                                    Capsule().fill(Theme.accent.opacity(0.22))
                                } else {
                                    Capsule().stroke(.quaternary, lineWidth: 1)
                                }
                            }
                            .foregroundStyle(composer.isSpoiler ? Theme.accent : .primary)
                    }
                    .buttonStyle(.plain)

                    Link(destination: URL(string: "https://anixart-app.com/rules/")!) {
                        Label("Правила", systemImage: "list.clipboard")
                            .font(.ax(.subheadline))
                            .padding(.horizontal, 14)
                            .padding(.vertical, 9)
                            .overlay(Capsule().stroke(.quaternary, lineWidth: 1))
                            .foregroundStyle(.primary)
                    }

                    Spacer()

                    Button {
                        Task { await onSend() }
                    } label: {
                        CommentSendLabel(isSending: composer.isSending)
                    }
                    .buttonStyle(.plain)
                    .disabled(composer.isSending || composer.message.trimmingCharacters(in: .whitespacesAndNewlines).isEmpty)
                }
                .padding(.horizontal)
                .padding(.bottom, 8)
                .disabled(composer.isSending)
            } else {
                Button("Войдите, чтобы комментировать") { env.session.promptSignIn() }
                    .font(.ax(.subheadline))
                    .frame(maxWidth: .infinity)
                    .padding(.vertical, 10)
            }
        }
        .padding(.top, showsDivider ? 0 : 14)
        .background(Theme.composerBackground)
    }
}

/// One comment, laid out as the Android list lays it out: avatar beside the
/// author and time, the message, the episode it was written at, then the reply
/// action and the vote arrows. Spoilers stay hidden until tapped.
@MainActor
struct CommentRow: View {
    @Environment(\.accessibilityReduceMotion) private var reduceMotion
    @AppStorage(DeviceAppearancePreferenceKey.resourceSaving) private var resourceSaving = false
    let comment: ReleaseComment
    var showsRelease = false
    var onReply: (() -> Void)?
    var onVote: ((CommentVote) -> Void)?
    var onOpenReplies: (() -> Void)?
    var isVoting = false
    var actionsEnabled = true

    @Environment(AppEnvironment.self) private var env
    @State private var isSpoilerRevealed = false
    @State private var showsActions = false
    @State private var showsVoters = false
    @State private var report: ProfileReportPresentation?
    @State private var openedProfileID: Int?

    private var motion: AppMotionPolicy { AppMotionPolicy(reduceMotion: reduceMotion, resourceSaving: resourceSaving) }

    /// The author's profile, opened from the avatar or the name. A button and not a
    /// NavigationLink: inside a List row a link draws a chevron and splits the row in two.
    @ViewBuilder
    private func profileLink<Label: View>(@ViewBuilder _ label: () -> Label) -> some View {
        if let id = comment.profile?.id, id > 0 {
            Button { openedProfileID = id } label: { label() }
                .buttonStyle(.plain)
        } else {
            label()
        }
    }

    var body: some View {
        HStack(alignment: .top, spacing: 20) {
            profileLink { Avatar(url: comment.authorAvatarURL, size: 44) }

            VStack(alignment: .leading, spacing: 6) {
                HStack(spacing: 8) {
                    profileLink { Text(comment.authorLogin).font(.ax(.body, .medium)).lineLimit(1) }
                    if comment.profile?.isVerified == true {
                        VerifiedMark(size: 20)
                    }
                    if comment.profile?.isSponsor == true {
                        Image(systemName: "crown.fill").font(.ax(.subheadline)).foregroundStyle(Theme.sponsorGold)
                    }
                    CommentAuthorBadge(url: comment.profile?.badgeUrl, type: comment.profile?.badgeType,
                                       name: comment.profile?.badgeName)
                    if let date = Format.commentDate(comment.postedAt) {
                        Text(date).font(.ax(.subheadline)).foregroundStyle(.secondary).lineLimit(1).fixedSize()
                    }
                    if comment.isEdited == true {
                        Image(systemName: "pencil").font(.ax(.caption)).foregroundStyle(.secondary)
                            .accessibilityLabel("Изменён")
                    }
                    Spacer(minLength: 0)
                }

                // `discover/comments` inlines the release the comment belongs to, which is
                // what makes a comment legible outside its own release page.
                if showsRelease, let release = comment.release?.value {
                    Text(release.displayTitle).font(.ax(.caption)).foregroundStyle(Theme.accent)
                }

                if comment.isDeleted == true {
                    Text("Комментарий удалён").font(.ax(.subheadline)).foregroundStyle(.secondary)
                } else if comment.containsSpoiler && !isSpoilerRevealed {
                    Button { revealSpoiler() } label: {
                        // Android: a dark rounded panel, two centred lines (the second one
                        // brighter), no icon and no accent color.
                        VStack(spacing: 4) {
                            Text("Комментарий может содержать спойлер.")
                                .font(.ax(.subheadline))
                                .foregroundStyle(.secondary)
                            Text("Нажмите, чтобы прочитать")
                                .font(.ax(.subheadline, .medium))
                                .foregroundStyle(.primary.opacity(0.85))
                        }
                        .multilineTextAlignment(.center)
                        .frame(maxWidth: .infinity)
                        .padding(.horizontal, 12)
                        .padding(.vertical, 14)
                        .background(Color.primary.opacity(0.1), in: RoundedRectangle(cornerRadius: 20, style: .continuous))
                    }
                    .buttonStyle(.plain)
                    .onKeyPress(.return) { revealSpoiler(fromKeyboard: true); return .handled }
                    .onKeyPress(.space) { revealSpoiler(fromKeyboard: true); return .handled }
                } else {
                    Text(comment.message ?? "")
                        .font(.ax(.body))
                        .textSelection(.enabled)
                        .fixedSize(horizontal: false, vertical: true)
                }

                if let episode = comment.episodeAtPosting, episode >= 0 {
                    Text(episode == 0 ? "На момент анонса" : "На момент выхода \(episode) серии")
                        .font(.ax(.caption))
                        .foregroundStyle(.secondary)
                }

                HStack(spacing: 16) {
                    if let onReply {
                        Button("Ответить", action: onReply)
                            .font(.ax(.subheadline))
                            .foregroundStyle(.secondary)
                            .buttonStyle(.plain)
                            .disabled(!actionsEnabled || comment.isDeleted == true)
                    }
                    Spacer(minLength: 0)
                    voteControls
                }
                .padding(.top, 2)

                if let replies = comment.replyCount, replies > 0 {
                    Button {
                        onOpenReplies?()
                    } label: {
                        Label("Показать \(Plural.replies(replies))", systemImage: "chevron.right")
                            .labelStyle(.trailingIcon)
                            .font(.ax(.subheadline, .medium))
                            .foregroundStyle(.primary)
                    }
                    .buttonStyle(.plain)
                    .frame(height: 28)
                    .padding(.top, 14)
                    .disabled(onOpenReplies == nil)
                }
            }
        }
        .padding(.vertical, 8)
        // A tap on the empty part of a comment opens its menu, as on Android: who rated
        // it, copy the text, report it. Buttons and links inside the row still win.
        .contentShape(Rectangle())
        .onTapGesture { if comment.isDeleted != true { showsActions = true } }
        .confirmationDialog("Комментарий", isPresented: $showsActions, titleVisibility: .hidden) {
            Button("Оценили") { showsVoters = true }
            Button("Скопировать") { UIPasteboard.general.string = comment.message ?? "" }
            Button("Пожаловаться") {
                guard let account = env.session.accountKey else { env.session.promptSignIn(); return }
                report = ProfileReportPresentation(kind: .comment(.releases), entityID: comment.id,
                                                   title: comment.authorLogin, account: account)
            }
            Button("Отмена", role: .cancel) { }
        }
        .popupSheet(isPresented: $showsVoters) {
            NavigationStack { ProfileVotersView(source: .comment(comment.id, .releases), viewer: env.session.viewerKey) }
        }
        .popupSheet(item: $report) { ProfileReportView(target: $0) }
        .navigationDestination(item: $openedProfileID) { id in
            ProfileView(profileID: id, viewer: env.session.viewerKey)
        }
        // A thread line leaves the avatar and curves into «Показать N ответов».
        .background(alignment: .topLeading) {
            if (comment.replyCount ?? 0) > 0 {
                GeometryReader { geometry in
                    Path { path in
                        let radius: CGFloat = 14
                        let endY = geometry.size.height - 8 - 14
                        path.move(to: CGPoint(x: 22, y: 8 + 44 + 4))
                        path.addLine(to: CGPoint(x: 22, y: endY - radius))
                        path.addQuadCurve(to: CGPoint(x: 22 + radius, y: endY), control: CGPoint(x: 22, y: endY))
                        path.addLine(to: CGPoint(x: 54, y: endY))
                    }
                    .stroke(Color.primary.opacity(0.2), lineWidth: 2)
                }
                .accessibilityHidden(true)
            }
        }
    }

    private func revealSpoiler(fromKeyboard: Bool = false) {
        guard !isSpoilerRevealed, comment.isDeleted != true, comment.containsSpoiler else { return }
        motion.perform(animated: !fromKeyboard, using: .default) { isSpoilerRevealed = true }
    }

    /// The down / score / up triple. The score takes the colour of the viewer's
    /// own vote, which is how the Android row shows what you pressed.
    private var voteControls: some View {
        HStack(spacing: 14) {
            Button {
                onVote?(.negative)
            } label: {
                Image(systemName: "chevron.down")
                    .foregroundStyle(CommentVote.negative.isSelected(currentVote: comment.vote) ? Theme.newBadge : Color.secondary)
            }
            .buttonStyle(.plain)
            .disabled(!actionsEnabled || onVote == nil || isVoting || comment.isDeleted == true || comment.canLike == false)

            Text(Format.count(comment.voteCount))
                .font(.ax(.subheadline, .medium))
                .monospacedDigit()
                .foregroundStyle(voteColor)

            Button {
                onVote?(.positive)
            } label: {
                Image(systemName: "chevron.up")
                    .foregroundStyle(CommentVote.positive.isSelected(currentVote: comment.vote) ? Theme.listColor(.watching) : Color.secondary)
            }
            .buttonStyle(.plain)
            .disabled(!actionsEnabled || onVote == nil || isVoting || comment.isDeleted == true || comment.canLike == false)
        }
    }

    private var voteColor: Color {
        if CommentVote.positive.isSelected(currentVote: comment.vote) { return Theme.listColor(.watching) }
        if CommentVote.negative.isSelected(currentVote: comment.vote) { return Theme.newBadge }
        return (comment.voteCount ?? 0) > 0 ? Theme.listColor(.watching) : .secondary
    }
}

/// The send button of both comment fields: a pale circle with a black arrow.
struct CommentSendLabel: View {
    let isSending: Bool
    @Environment(\.isEnabled) private var isEnabled

    var body: some View {
        Group {
            if isSending { ProgressView().tint(.black) }
            else { Image(systemName: "arrow.up").font(.ax(.headline)) }
        }
        .foregroundStyle(.black)
        .frame(width: 44, height: 44)
        .background(Color(white: 0.86), in: Circle())
        .opacity(isEnabled || isSending ? 1 : 0.5)
    }
}

/// Label with the icon after the text, for "Показать N ответов".
struct TrailingIconLabelStyle: LabelStyle {
    func makeBody(configuration: Configuration) -> some View {
        HStack(spacing: 6) {
            configuration.title
            configuration.icon.font(.ax(.caption))
        }
    }
}

extension LabelStyle where Self == TrailingIconLabelStyle {
    static var trailingIcon: TrailingIconLabelStyle { TrailingIconLabelStyle() }
}

/// The replies under one comment.
@MainActor
struct CommentThreadView: View {
    let comment: ReleaseComment
    let releaseID: Int
    var viewer: ProfileViewerKey?

    var body: some View {
        ProfileCommentDetailView(commentID: comment.id, category: .releases,
                                 preloaded: ProfileComment(releaseComment: comment),
                                 fallbackLocation: ProfileCommentLocation(category: .releases, parentID: releaseID), viewer: viewer)
    }
}