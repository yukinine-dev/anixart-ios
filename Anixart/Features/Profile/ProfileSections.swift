import SwiftUI
import UIKit
import AnixartKit

struct ProfileEmptySection: View {
    var message = "Нет данных для отображения"

    var body: some View {
        Text(message)
            .font(.ax(.subheadline))
            .foregroundStyle(.secondary)
            .multilineTextAlignment(.center)
            .frame(maxWidth: .infinity)
            .padding(.horizontal, 32)
            .padding(.vertical, 36)
    }
}

/// The social networks a profile can publish, with the icons shipped in the Android app.
enum ProfileSocialService {
    static func contacts(of profile: Profile) -> [(name: String, icon: String, value: String)] {
        guard profile.isSocialHidden != true else { return [] }
        return [("VK", "SocialVK", profile.vkPage), ("Telegram", "SocialTelegram", profile.tgPage),
                ("Discord", "SocialDiscord", profile.discordPage), ("TikTok", "SocialTikTok", profile.ttPage)]
            .compactMap { name, icon, value in
                guard let value = value?.trimmingCharacters(in: .whitespacesAndNewlines), !value.isEmpty else { return nil }
                return (name, icon, value)
            }
    }
}

enum ProfileSocialAddress {
    static func url(_ input: String, service: String) -> URL? {
        let value = input.trimmingCharacters(in: .whitespacesAndNewlines)
        guard !value.isEmpty else { return nil }
        if let url = URL(string: value), let scheme = url.scheme {
            guard ["http", "https"].contains(scheme.lowercased()), url.host != nil else { return nil }
            return url
        }
        let name = value.hasPrefix("@") ? String(value.dropFirst()) : value
        let address: String
        if value.contains("/") || value.contains(".") { address = "https://\(value)" }
        else {
            switch service {
            case "VK": address = "https://vk.com/\(name)"
            case "Telegram": address = "https://t.me/\(name)"
            case "TikTok": address = "https://www.tiktok.com/@\(name)"
            default: return nil
            }
        }
        guard let url = URL(string: address), url.host != nil else { return nil }
        return url
    }
}

/// The shared card behind the blocks of the statistics tab.
private struct ProfileStatisticsCard<Content: View>: View {
    @ViewBuilder var content: Content

    var body: some View {
        content
            .padding(.vertical, 20)
            .frame(maxWidth: .infinity, alignment: .leading)
            .background(Color.primary.opacity(0.08), in: RoundedRectangle(cornerRadius: 20, style: .continuous))
            .padding(.horizontal)
    }
}

/// Viewing dynamics and recent views, the lower half of the statistics tab.
@MainActor
struct ProfileActivitySection: View {
    let profile: Profile
    let viewer: ProfileViewerKey?
    @State private var showsHelp = false

    var body: some View {
        VStack(spacing: 8) {
            ProfileStatisticsCard {
                VStack(alignment: .leading, spacing: 12) {
                    HStack {
                        Text("Динамика просмотра").font(.ax(.title3, .semibold))
                        Spacer()
                        Button { showsHelp = true } label: {
                            Image(systemName: "info.circle").font(.ax(.title3)).foregroundStyle(.secondary)
                                .frame(width: 32, height: 32).contentShape(Rectangle())
                        }
                        .buttonStyle(.plain).accessibilityLabel("О динамике просмотра")
                    }
                    .padding(.horizontal, 20)
                    if let dynamics = profile.watchDynamics, !dynamics.isEmpty {
                        ProfileWatchChart(points: dynamics)
                    } else {
                        ProfileEmptySection(message: "Данных о просмотрах пока нет")
                    }
                }
            }
            if let history = profile.history, !history.isEmpty {
                ProfileStatisticsCard {
                    VStack(alignment: .leading, spacing: 14) {
                        Text("Просмотрено недавно").font(.ax(.title3, .semibold)).padding(.horizontal, 20)
                        recentRow(history)
                    }
                }
            }
        }
        .popupSheet(isPresented: $showsHelp) {
            ProfileHelpSheet(title: "Динамика просмотра", paragraphs: [
                "Динамика просмотра серий за текущий день станет доступна только на следующий день."
            ])
        }
    }

    private func recentRow(_ history: [Release]) -> some View {
        ScrollView(.horizontal, showsIndicators: false) {
            LazyHStack(alignment: .top, spacing: 12) {
                ForEach(history) { release in
                    NavigationLink {
                        ReleaseDetailView(releaseID: release.id, preloaded: release, viewer: viewer)
                    } label: {
                        VStack(alignment: .leading, spacing: 6) {
                            ReleasePoster(url: release.posterURL, width: 96, aspectRatio: 2.0 / 3.0)
                            Text(release.displayTitle).font(.ax(.footnote)).foregroundStyle(.primary)
                                .lineLimit(2).multilineTextAlignment(.leading)
                            if let episode = release.lastViewedEpisodeText {
                                Text(episode).font(.ax(.caption)).foregroundStyle(.secondary).lineLimit(1)
                            }
                        }
                        .frame(width: 96, alignment: .leading)
                        .contentShape(Rectangle())
                    }
                    .buttonStyle(.plain)
                }
            }
            .padding(.horizontal, 20)
        }
    }

}

/// All five watch lists, one row each, under the statistics.
@MainActor
struct ProfileAllListsCard: View {
    let profile: Profile
    let viewer: ProfileViewerKey?

    var body: some View {
        ProfileStatisticsCard {
            VStack(alignment: .leading, spacing: 0) {
                Text("Все списки").font(.ax(.title3, .semibold)).padding(.horizontal, 20).padding(.bottom, 6)
                ForEach(ProfileListStatus.allCases) { status in
                    NavigationLink {
                        ProfileListView(profileID: profile.id, status: status, viewer: viewer)
                    } label: {
                        HStack(spacing: 12) {
                            Circle().fill(Theme.listColor(status)).frame(width: 12, height: 12)
                            Text(status.title).font(.ax(.body)).foregroundStyle(.primary)
                            Spacer()
                            Text(Format.count(profile.listCount(for: status)))
                                .font(.ax(.body)).monospacedDigit().foregroundStyle(.secondary)
                            Image(systemName: "chevron.right").font(.ax(.caption)).foregroundStyle(.tertiary)
                        }
                        .padding(.horizontal, 20).padding(.vertical, 11)
                        .contentShape(Rectangle())
                    }
                    .buttonStyle(.plain)
                }
            }
        }
    }
}

struct ProfileWatchChart: View {
    let points: [ProfileWatchDynamics]
    private var maximum: Int { max(1, points.map { max(0, $0.count ?? 0) }.max() ?? 1) }

    var body: some View {
        ScrollViewReader { reader in
            ScrollView(.horizontal, showsIndicators: false) {
                HStack(alignment: .bottom, spacing: 12) {
                    ForEach(Array(points.enumerated()), id: \.offset) { index, point in
                        VStack(spacing: 8) {
                            VStack(spacing: 5) {
                                Spacer(minLength: 0)
                                Text("\(max(0, point.count ?? 0))")
                                    .font(.ax(.subheadline, .medium)).foregroundStyle(.secondary)
                                UnevenRoundedRectangle(topLeadingRadius: 9, topTrailingRadius: 9)
                                    .fill(Color.primary.opacity(0.85))
                                    .frame(width: 28, height: max(14, 116 * CGFloat(max(0, point.count ?? 0)) / CGFloat(maximum)))
                            }
                            .frame(height: 146)
                            Text(dayLabel(point))
                                .font(.ax(.caption2)).foregroundStyle(.secondary)
                                .lineLimit(1).fixedSize()
                        }
                        .frame(minWidth: 34)
                        .id(index)
                        .accessibilityElement(children: .ignore)
                        .accessibilityLabel("\(dayLabel(point)): просмотрено \(point.count ?? 0) серий")
                    }
                }
                .padding(.horizontal, 20)
            }
            .onAppear { reader.scrollTo(points.count - 1, anchor: .trailing) }
            .onChange(of: points) { _, _ in reader.scrollTo(points.count - 1, anchor: .trailing) }
        }
    }

    private func dayLabel(_ point: ProfileWatchDynamics) -> String {
        guard let timestamp = point.timestamp, timestamp > 0 else { return point.day.map(String.init) ?? "—" }
        let date = Date(timeIntervalSince1970: TimeInterval(timestamp))
        return date.formatted(.dateTime.day(.twoDigits).month(.twoDigits).locale(Locale(identifier: "ru_RU")))
    }
}

@MainActor
struct ProfileStatisticsHelpView: View {
    var body: some View {
        ProfileHelpSheet(title: "Как работает статистика", paragraphs: [
            "Здесь собираются данные о количестве релизов в ваших списках, времени просмотра и жанровых предпочтениях.",
            "Просмотренные серии, время и жанры рассчитываются ежедневно на основе релизов из списка «Просмотрено».",
            "Для расчёта жанровых предпочтений нужно не менее 10 релизов в списке «Просмотрено». Показываются до трёх основных жанров, а также по одному для аудитории и тематики.",
            "Например, после добавления «Самурай чамплу» (26 серий по 24 минуты) в «Просмотрено» на следующий день статистика увеличится на 26 серий и примерно 10 часов."
        ])
    }
}

@MainActor
struct ProfileHelpSheet: View {
    @Environment(\.dismiss) private var dismiss
    @Environment(\.verticalSizeClass) private var verticalSizeClass
    @Environment(\.dynamicTypeSize) private var dynamicTypeSize
    let title: String
    let paragraphs: [String]

    var body: some View {
        NavigationStack {
            ScrollView {
                VStack(alignment: .leading, spacing: 20) {
                    ForEach(paragraphs, id: \.self) { paragraph in
                        Text(paragraph).font(.ax(.body)).frame(maxWidth: .infinity, alignment: .leading)
                    }
                }
                .padding(24)
            }
            .background(Theme.popupBackground)
            .toolbarBackground(Theme.popupBackground, for: .navigationBar)
            .navigationTitle(title)
            .navigationBarTitleDisplayMode(.inline)
            .toolbar { ToolbarItem(placement: .confirmationAction) { Button("Понятно") { dismiss() } } }
        }
        .presentationDetents(ProfileInfoPresentationPolicy.sheetDetents(vertical: verticalSizeClass, dynamicType: dynamicTypeSize))
        .presentationBackground(Theme.popupBackground)
    }
}

@MainActor
struct ProfileVotesSection: View {
    let profile: Profile
    let viewer: ProfileViewerKey?

    var body: some View {
        VStack(spacing: 16) {
            if let votes = profile.votes, !votes.isEmpty {
                ForEach(votes) { release in
                    NavigationLink {
                        ReleaseDetailView(releaseID: release.id, preloaded: release, viewer: viewer)
                    } label: { ProfileRatedReleaseRow(release: release).padding(.horizontal) }
                    .buttonStyle(.plain)
                }
            } else { ProfileEmptySection() }
            NavigationLink("Показать все") { ProfileVotesView(profileID: profile.id, viewer: viewer) }
                .font(.ax(.subheadline, .medium)).frame(maxWidth: .infinity).padding(.vertical, 10)
        }
    }
}

@MainActor
struct ProfileRatedReleaseRow: View {
    let release: Release
    var unrated = false

    var body: some View {
        HStack(spacing: 16) {
            ReleasePoster(url: release.posterURL, width: 52)
            VStack(alignment: .leading, spacing: 6) {
                Text(release.displayTitle).font(.ax(.subheadline)).foregroundStyle(.primary).lineLimit(2)
                HStack(spacing: 8) {
                    if unrated {
                        Text("Без оценки").font(.ax(.caption)).foregroundStyle(.secondary)
                    } else {
                        ProfileRatingStars(score: release.profileRating ?? 0)
                        if let timestamp = release.votedAt, timestamp > 0 {
                            Text("• \(ProfileDate.text(timestamp))").font(.ax(.caption)).foregroundStyle(.secondary)
                        }
                    }
                }
            }
            Spacer(minLength: 0)
        }
        .contentShape(Rectangle())
    }
}

struct ProfileRatingStars: View {
    let score: Int
    var body: some View {
        HStack(spacing: 2) {
            ForEach(1...5, id: \.self) { star in
                Image(systemName: "star.fill")
                    .foregroundStyle(star <= score ? Color.primary : Color.primary.opacity(0.13))
            }
        }
        .font(.ax(.caption))
        .accessibilityElement(children: .ignore)
        .accessibilityLabel("Оценка \(score) из 5")
    }
}

@MainActor
struct ProfileCommentsSection: View {
    let profile: Profile
    let viewer: ProfileViewerKey?

    var body: some View {
        VStack(spacing: 16) {
            if let comments = profile.commentsPreview, !comments.isEmpty {
                ForEach(comments) { comment in
                    ProfileCommentLink(comment: comment, viewer: viewer).padding(.horizontal)
                }
                NavigationLink("Показать все") { ProfileCommentsView(profileID: profile.id, viewer: viewer) }
                    .font(.ax(.subheadline, .medium)).frame(maxWidth: .infinity).padding(.vertical, 10)
            } else { ProfileEmptySection() }
        }
    }
}

@MainActor
struct ProfileVideosSection: View {
    let profile: Profile
    let viewer: ProfileViewerKey?

    var body: some View {
        VStack(spacing: 16) {
            if let videos = profile.releaseVideosPreview, !videos.isEmpty {
                ForEach(videos) { video in
                    ProfileVideoEntry(video: video, viewer: viewer).padding(.horizontal)
                }
                NavigationLink("Показать все") { ProfileVideosView(profileID: profile.id, viewer: viewer) }
                    .font(.ax(.subheadline, .medium)).frame(maxWidth: .infinity).padding(.vertical, 10)
            } else { ProfileEmptySection() }
        }
    }
}

@MainActor
struct ProfileBadgesSection: View {
    let profile: Profile
    let viewer: ProfileViewerKey?
    var errorMessage: String?
    var retry: (() async -> Void)?

    var body: some View {
        let preview = ProfileBadgePreview(badges: profile.badgesPreview ?? [], totalCount: profile.badgeCount)
        VStack(spacing: 16) {
            if !preview.isEmpty {
                ProfileBadgePreviewGrid(badges: profile.badgesPreview ?? [], totalCount: profile.badgeCount,
                                        profileID: profile.id, viewer: viewer)
            } else if errorMessage == nil { ProfileEmptySection() }
            if let errorMessage {
                StatusMessageView(title: "Не удалось обновить значки", message: errorMessage, retry: retry)
            }
        }
    }
}
