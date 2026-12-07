import SwiftUI
import AnixartKit
import Lottie

/// Device-local acknowledgement, not a server permission or a way around blocks.
enum ReleaseAccessPolicy {
    static let adultAcknowledgementKey = "release.adultAcknowledged.v1"

    static func requiresAdultConfirmation(_ release: Release, acknowledged: Bool) -> Bool {
        // Release ratings are 1-based; the filter's separate picker is 0-based.
        !acknowledged && release.ageRating == 5
    }

    static func playbackMessage(_ release: Release) -> String? {
        if release.isDeleted == true { return "Релиз удалён" }
        guard release.isRuBlocked == true || release.isViewBlocked == true || release.isPlayDisabled == true else { return nil }
        let reason = release.isRuBlocked == true || release.isViewBlocked == true
            ? "Недоступно в вашей стране. Просмотр данного релиза недоступен."
            : "Просмотр данного релиза недоступен."
        // Licensing wording is supplied by the release, not inferred from flags.
        let note = release.note?.replacingOccurrences(of: "<[^>]+>", with: " ", options: .regularExpression)
            .replacingOccurrences(of: "&nbsp;", with: " ")
            .replacingOccurrences(of: "&quot;", with: "\"")
            .replacingOccurrences(of: "&amp;", with: "&")
            .trimmingCharacters(in: .whitespacesAndNewlines)
        guard let note, !note.isEmpty else { return reason }
        return reason + "\n\n" + note
    }
}

@MainActor
private struct ReleaseAccessGate: ViewModifier {
    let release: Release
    @AppStorage(ReleaseAccessPolicy.adultAcknowledgementKey) private var acknowledged = false
    @Environment(\.dismiss) private var dismiss
    @State private var showsConfirmation = false

    private var needsConfirmation: Bool {
        ReleaseAccessPolicy.requiresAdultConfirmation(release, acknowledged: acknowledged)
    }

    func body(content: Content) -> some View {
        Group {
            if needsConfirmation {
                // Empty under the dialog: its dimming is see-through.
                Color.clear.frame(maxWidth: .infinity, minHeight: 1, maxHeight: .infinity)
            } else {
                content
            }
        }
        .task(id: needsConfirmation) { showsConfirmation = needsConfirmation }
        // The dialog is closed first and the page after it. Closed without a yes, the
        // page has nothing to show, so it goes too.
        .fullScreenCover(isPresented: $showsConfirmation, onDismiss: { if needsConfirmation { dismiss() } }) {
            StickerDialog(
                sticker: "sticker_4", title: "Возрастное ограничение",
                message: "Для просмотра подтвердите, что Вам уже исполнилось 18 лет",
                footnote: "После подтверждения это сообщение больше не будет показываться до выхода из аккаунта.",
                secondaryTitle: "Назад", primaryTitle: "Да, мне есть 18",
                onSecondary: { showsConfirmation = false },
                onPrimary: {
                    acknowledged = true
                    showsConfirmation = false
                })
            .interactiveDismissDisabled()
        }
    }
}

extension View {
    @MainActor
    func releaseAccessGate(release: Release) -> some View {
        modifier(ReleaseAccessGate(release: release))
    }
}

@MainActor
struct ReleasePlaybackButton: View {
    @Environment(AppEnvironment.self) private var env
    let release: Release
    var viewer: ProfileViewerKey?
    @State private var isShowingEpisodes = false
    @State private var isShowingOfficial = false
    @State private var isShowingRestriction = false
    @AppStorage(PlaybackPreferenceKey.prefersUnofficialSources) private var prefersUnofficialSources = true
    @AppStorage(PlaybackPreferenceKey.continuesFromLast) private var continuesFromLast = true

    /// «Продолжить 5 серию» when the viewer is mid-release and the setting is on.
    private var resumeEpisode: Int? {
        guard continuesFromLast, let position = release.lastViewEpisode?.position, position > 0 else { return nil }
        return position
    }

    /// Minutes left in the episode the player last stopped in, remembered on this device.
    private var minutesLeft: Int? {
        guard resumeEpisode != nil,
              let seconds = PlaybackMemory.value("resumeLeft", release: release.displayTitle), seconds >= 30 else { return nil }
        return Int((seconds / 60).rounded(.up))
    }

    private var title: String {
        if let resumeEpisode { return "Продолжить \(resumeEpisode) серию" }
        return !continuesFromLast || release.continueWatchingText == nil ? "Смотреть" : "Продолжить"
    }

    var body: some View {
        Button {
            guard viewer == nil || viewer == env.session.viewerKey else { return }
            if ReleaseAccessPolicy.playbackMessage(release) != nil {
                isShowingRestriction = true
            } else if prefersUnofficialSources {
                isShowingEpisodes = true
            } else {
                isShowingOfficial = true
            }
        } label: {
            VStack(spacing: 2) {
                Label(title, systemImage: "play.fill")
                    .font(.ax(.title3, .medium))
                if let minutesLeft {
                    Text("Осталось \(minutesLeft) мин").font(.ax(.caption))
                        .opacity(0.7)
                }
            }
                .frame(maxWidth: .infinity)
                .padding(.vertical, 16)
                .background(Color.primary.opacity(0.92), in: Capsule())
                .foregroundStyle(Color(.systemBackground))
        }
        .buttonStyle(.plain)
        .navigationDestination(isPresented: $isShowingEpisodes) {
            EpisodePickerView(release: release, viewer: viewer)
        }
        // A destination of its own: answering «Запомнить?» changes the setting while
        // this page is still on screen, and must not swap it out.
        .navigationDestination(isPresented: $isShowingOfficial) {
            StreamingPlatformsView(release: release, viewer: viewer, offersOtherSources: true)
        }
        .alert("Просмотр недоступен", isPresented: $isShowingRestriction) {
            Button("Понятно", role: .cancel) { }
        } message: {
            Text(ReleaseAccessPolicy.playbackMessage(release) ?? "Просмотр недоступен")
        }
        .onChange(of: env.session.viewerKey) { _, _ in
            isShowingEpisodes = false
            isShowingOfficial = false
            isShowingRestriction = false
        }
        .onChange(of: release.id) { _, _ in
            isShowingEpisodes = false
            isShowingOfficial = false
            isShowingRestriction = false
        }
    }
}
