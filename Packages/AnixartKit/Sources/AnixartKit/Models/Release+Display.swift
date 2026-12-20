import Foundation

extension Release {
    /// Title to show in lists, preferring the Russian title as the Android app does.
    public var displayTitle: String {
        let candidates = [titleRu, titleOriginal, titleAlt]
        return candidates.compactMap { $0 }.first { !$0.isEmpty } ?? "Без названия"
    }

    /// Secondary title, shown under `displayTitle` when it adds information.
    public var displaySubtitle: String? {
        guard let original = titleOriginal, !original.isEmpty, original != displayTitle else { return nil }
        return original
    }

    public var posterURL: URL? { AnixartURL.image(image) }

    public var screenshotURLs: [URL] {
        (screenshotImages ?? []).compactMap { AnixartURL.image($0) }
    }

    /// `genres` arrives as one comma-separated string, not an array.
    public var genreList: [String] {
        (genres ?? "")
            .split(separator: ",")
            .map { $0.trimmingCharacters(in: .whitespaces) }
            .filter { !$0.isEmpty }
    }

    /// Rating out of 5, or `nil` when the server withholds it for want of votes.
    public var ratingValue: Double? {
        guard let grade, grade > 0 else { return nil }
        return grade
    }

    public var ratingText: String? {
        ratingValue.map { String(format: "%.1f", $0) }
    }

    /// The detail histogram header keeps two decimals; compact rows use one.
    public var ratingDetailText: String? {
        ratingValue.map { String(format: "%.2f", $0) }
    }

    public var validatedYourVote: Int? {
        guard let yourVote, (1...5).contains(yourVote) else { return nil }
        return yourVote
    }

    /// Today's discussion count is not the release's lifetime comment count.
    public var dailyDiscussionText: String? {
        guard let commentPerDayCount, commentPerDayCount >= 0 else { return nil }
        let word: String
        if (11...14).contains(commentPerDayCount % 100) { word = "комментариев" }
        else {
            switch commentPerDayCount % 10 {
            case 1: word = "комментарий"
            case 2...4: word = "комментария"
            default: word = "комментариев"
            }
        }
        return "\(commentPerDayCount) \(word)"
    }

    /// `ProfileUiController` uses my_vote for the profile being viewed. your_vote
    /// belongs to the viewer and must never fill a missing score on someone else's page.
    public var profileRating: Int? {
        guard let myVote, (1...5).contains(myVote) else { return nil }
        return myVote
    }

    /// Episode counter, worded exactly as `ReleaseModel` in the APK does it.
    ///
    /// The branch order matters. A finished run, or an announcement, shows the total
    /// alone rather than `N из N`; otherwise either side can be unknown and is printed
    /// as `?`. `nil` means the Android app hides the label entirely.
    /// The release payload carries the airing status as a nested `status` object;
    /// the flat `status_id` is only present on some endpoints.
    /// `status_id` is `0` in the full release payload (checked against a live response:
    /// `status_id: 0`, `status: {id: 2}`), so a zero must not hide the nested status.
    public var resolvedStatusId: Int? {
        if let statusId, statusId > 0 { return statusId }
        return status?.id
    }

    /// An announcement by id, or by the status name when the id does not line up.
    public var isAnnouncement: Bool {
        resolvedStatusId == AiringStatus.announced.rawValue
            || status?.name?.trimmingCharacters(in: .whitespaces).lowercased() == "анонс"
    }

    /// «ВЕСНА 2027 ГОД» -- the pill Android shows in place of the play button
    /// while a title is still an announcement.
    public var announcementPillText: String {
        // «Скоро · 9 янв. 2027 г.»; without an exact date just «Скоро».
        if let date = ReleaseWording.airDate(airedOnDate) { return "Скоро · \(date)" }
        return "Скоро"
    }

    public var episodeProgressText: String? {
        let released = episodesReleased
        let total = episodesTotal
        let isAnnouncement = self.isAnnouncement

        if (released != nil && released == total) || isAnnouncement {
            guard let total else { return "? эп" }
            return "\(total) эп"
        }

        switch (released, total) {
        case (let released?, let total?): return "\(released) из \(total) эп"
        case (let released?, nil): return "\(released) из ? эп"
        case (nil, let total?): return "? из \(total) эп"
        case (nil, nil): return nil
        }
    }

    public var seasonAndYear: String? {
        let seasonName = season.flatMap { ReleaseSeason(rawValue: $0)?.title }
        switch (seasonName, year) {
        case (let s?, let y?) where !y.isEmpty: return "\(s) \(y)"
        case (_, let y?) where !y.isEmpty: return y
        case (let s?, _): return s
        default: return nil
        }
    }

    /// Release wire values are 1...5; the catalogue filter's 0...4 is separate.
    public var ageRatingText: String? {
        let labels = ["0+", "6+", "12+", "16+", "18+"]
        guard let ageRating, (1...5).contains(ageRating) else { return nil }
        return labels[ageRating - 1]
    }

    public var listStatus: ProfileListStatus? {
        profileListStatus.flatMap(ProfileListStatus.init(rawValue:))
    }

    public var isInAnyList: Bool { listStatus != nil || (isFavorite ?? false) }

    /// True when playback is unavailable -- removed, geo-blocked, or disabled upstream.
    public var isPlaybackUnavailable: Bool {
        (isPlayDisabled ?? false) || (isViewBlocked ?? false) || (isDeleted ?? false)
    }

    /// Reason to show in place of the play button.
    public var playbackBlockedReason: String? {
        if isDeleted ?? false { return "Релиз удалён" }
        if isRuBlocked ?? false { return "Недоступно в вашей стране" }
        if isViewBlocked ?? false { return "Просмотр недоступен" }
        if isPlayDisabled ?? false { return "Недоступно" }
        return nil
    }

    /// "Продолжить: Серия 4 (AniLibria)" for a release already in progress.
    public var continueWatchingText: String? {
        guard let episodeName = lastViewedEpisodeText else { return nil }
        if let typeName = lastViewEpisodeTypeName?.trimmingCharacters(in: .whitespacesAndNewlines), !typeName.isEmpty {
            return "\(episodeName) · \(typeName)"
        }
        return episodeName
    }

    /// Profile previews may return the embedded episode without the flat history
    /// label. Do not confuse its position with the release's total episode count.
    public var lastViewedEpisodeText: String? {
        for candidate in [lastViewEpisodeName, lastViewEpisode?.name] {
            if let text = candidate?.trimmingCharacters(in: .whitespacesAndNewlines), !text.isEmpty {
                return text
            }
        }
        if let position = lastViewEpisode?.position, position > 0 { return "\(position) серия" }
        return nil
    }

    public var lastViewedDate: Date? {
        guard let lastViewTimestamp, lastViewTimestamp > 0 else { return nil }
        return Date(timeIntervalSince1970: TimeInterval(lastViewTimestamp))
    }
}

extension EpisodeType {
    public var displayName: String { (name?.isEmpty == false ? name : nil) ?? "Без названия" }
    public var iconURL: URL? { AnixartURL.image(icon) }

    public var episodeCountText: String? {
        guard let episodesCount, episodesCount > 0 else { return nil }
        return "\(episodesCount) эп."
    }
}

extension EpisodeSource {
    public var displayName: String { (name?.isEmpty == false ? name : nil) ?? "Источник" }
}

extension Episode {
    public var displayName: String {
        if let name, !name.isEmpty { return name }
        if let position { return "Серия \(position)" }
        return "Серия"
    }

    /// `true` when the episode is an embeddable player page rather than a direct
    /// video file, which decides whether it goes to `AVPlayer` or a web view.
    public var isEmbed: Bool { iframe ?? false }

    /// The episode's URL, cleaned up.
    ///
    /// Some rows do not hold a URL but the middle of an iframe tag -- the CI
    /// probe found Sibnet episodes stored as
    /// `https://video.sibnet.ru/shell.php?videoid=2882842" frameborder="0" scrolling="no`.
    /// `URL(string:)` rejects that outright, so those episodes looked as if they
    /// had no URL at all. Cutting at the attribute quote recovers them.
    public var playbackURL: URL? {
        guard let url, !url.isEmpty else { return nil }
        let cleaned = url
            .prefix { $0 != "\"" && $0 != "'" && $0 != "<" && !$0.isWhitespace }
            .trimmingCharacters(in: .whitespacesAndNewlines)
        guard !cleaned.isEmpty else { return nil }
        return URL(string: cleaned)
    }

    /// Where to resume from, or `nil` when there is nothing to resume.
    ///
    /// `playbackPosition` is milliseconds -- `EpisodeModel` divides it by 1000 before
    /// formatting it. `-1` is the Android client's sentinel for "finished", which the
    /// `> 0` check also rules out.
    public var resumePosition: TimeInterval? {
        guard let playbackPosition, playbackPosition > 0 else { return nil }
        return TimeInterval(playbackPosition) / 1000
    }
}

extension Profile {
    public var displayLogin: String { (login?.isEmpty == false ? login : nil) ?? "Профиль" }
    public var avatarURL: URL? { AnixartURL.image(avatar) }

    public var isCurrentlyBanned: Bool {
        (isPermBanned ?? false) || (isBanned ?? false)
    }

    public func listCount(for status: ProfileListStatus) -> Int {
        switch status {
        case .watching: return watchingCount ?? 0
        case .plan: return planCount ?? 0
        case .completed: return completedCount ?? 0
        case .holdOn: return holdOnCount ?? 0
        case .dropped: return droppedCount ?? 0
        }
    }
}

extension ReleaseCollection {
    public var displayTitle: String { (title?.isEmpty == false ? title : nil) ?? "Коллекция" }
    public var coverURL: URL? { AnixartURL.image(image) }
}

extension ReleaseComment {
    public var authorLogin: String { profile?.login ?? "Пользователь" }
    public var authorAvatarURL: URL? { AnixartURL.image(profile?.avatar) }
    public var postedAt: Date? {
        guard let timestamp, timestamp > 0 else { return nil }
        return Date(timeIntervalSince1970: TimeInterval(timestamp))
    }
    public var containsSpoiler: Bool { isSpoiler ?? false }
}

extension ScheduleResponse {
    /// Rolls the week forward so the first entry is today, regardless of locale's first weekday.
    public func startingToday(on date: Date = .now, calendar: Calendar = .current) -> [(title: String, releases: [Release])] {
        let days = byWeekday
        let offset = (calendar.component(.weekday, from: date) + 5) % 7
        return Array(days[offset...] + days[..<offset])
    }

    /// Weekday-ordered schedule, Monday first, as the Android app lays it out.
    public var byWeekday: [(title: String, releases: [Release])] {
        [
            ("Понедельник", monday ?? []),
            ("Вторник", tuesday ?? []),
            ("Среда", wednesday ?? []),
            ("Четверг", thursday ?? []),
            ("Пятница", friday ?? []),
            ("Суббота", saturday ?? []),
            ("Воскресенье", sunday ?? [])
        ]
    }
}

// MARK: - Release detail lines
//
// The Android release page is a column of one-line facts, each with its own icon,
// assembled from `strings.xml` format strings. These rebuild the same lines.

extension Release {
    /// "Япония, весна 2023 г." -- `format_year_short` after the country and season.
    public var countryAndSeasonLine: String? {
        var parts: [String] = []
        if let country, !country.isEmpty { parts.append(country) }
        let seasonName = season.flatMap { ReleaseSeason(rawValue: $0)?.title }
        switch (seasonName, year) {
        case (let s?, let y?) where !y.isEmpty: parts.append("\(s) \(y) г.")
        case (nil, let y?) where !y.isEmpty: parts.append("\(y) г.")
        case (let s?, _): parts.append(s)
        default: break
        }
        return parts.isEmpty ? nil : parts.joined(separator: ", ")
    }

    /// "154 из ? эп. по ~23 мин." -- the dotted counter plus `format_duration_minutes`.
    public var episodesAndDurationLine: String? {
        guard var line = episodeProgressText else {
            guard let minutes = duration, minutes > 0 else { return nil }
            return "~\(minutes) мин."
        }
        line += "."
        if let minutes = duration, minutes > 0 {
            line += " по ~\(minutes) мин."
        }
        return line
    }

    /// "Сериал, выходит каждую пятницу" -- the category, the airing status and,
    /// while it is still airing, the weekday new episodes land on.
    public var broadcastLine: String? {
        var parts: [String] = []
        if let category = category?.name, !category.isEmpty { parts.append(category) }
        if let status = status?.name, !status.isEmpty {
            var phrase = status.lowercased()
            if resolvedStatusId == AiringStatus.ongoing.rawValue, let weekday = broadcastWeekday {
                phrase += " \(weekday)"
            }
            parts.append(phrase)
        }
        return parts.isEmpty ? nil : parts.joined(separator: ", ")
    }

    /// `broadcast` is a weekday, Monday first, and `0` means "not on a schedule".
    private var broadcastWeekday: String? {
        let names = [
            "каждый понедельник", "каждый вторник", "каждую среду", "каждый четверг",
            "каждую пятницу", "каждую субботу", "каждое воскресенье"
        ]
        guard let broadcast, (1...7).contains(broadcast) else { return nil }
        return names[broadcast - 1]
    }

    /// "Студия OLM, режиссёр Саори Дэн" -- `format_studio` and `format_director`.
    public var studioAndDirectorLine: String? {
        var parts: [String] = []
        if let studio, !studio.isEmpty { parts.append("Студия \(studio)") }
        if let director, !director.isEmpty { parts.append("режиссёр \(director)") }
        if let author, !author.isEmpty { parts.append("автор \(author)") }
        return parts.isEmpty ? nil : parts.joined(separator: ", ")
    }

    /// "Добавлено: 153 серия | Субтитры | Pokefans Community" -- `format_episode_added`.
    public var lastEpisodeAddedLine: String? {
        guard let update = episodeLastUpdate else { return nil }
        let parts = [
            update.lastEpisodeUpdateName,
            update.lastEpisodeTypeUpdateName,
            update.lastEpisodeSourceUpdateName
        ].compactMap { $0 }.filter { !$0.isEmpty }
        return parts.isEmpty ? nil : "Добавлено: " + parts.joined(separator: " | ")
    }

    /// Votes per score, 5 first, as the rating histogram draws them.
    public var voteDistribution: [(score: Int, count: Int)] {
        [
            (5, vote5Count ?? 0),
            (4, vote4Count ?? 0),
            (3, vote3Count ?? 0),
            (2, vote2Count ?? 0),
            (1, vote1Count ?? 0)
        ]
    }

    /// How many people hold the release in each list, for the "В списках у людей" bar.
    public var listDistribution: [(status: ProfileListStatus, count: Int)] {
        [
            (.watching, watchingCount ?? 0),
            (.plan, planCount ?? 0),
            (.completed, completedCount ?? 0),
            (.holdOn, holdOnCount ?? 0),
            (.dropped, droppedCount ?? 0)
        ]
    }

    /// The source material, which the Android page renders as a tappable link.
    public var sourceMaterialName: String? {
        guard let source, !source.isEmpty else { return nil }
        return source
    }
}

extension EpisodeType {
    /// "152 эпизода" -- the count the voice-over picker shows under each name.
    public var episodeCountLine: String? {
        guard let episodesCount, episodesCount > 0 else { return nil }
        let mod100 = episodesCount % 100
        let word: String
        if (11...14).contains(mod100) {
            word = "эпизодов"
        } else {
            switch episodesCount % 10 {
            case 1: word = "эпизод"
            case 2...4: word = "эпизода"
            default: word = "эпизодов"
            }
        }
        return "\(episodesCount) \(word)"
    }

    public var isSubtitles: Bool { isSub ?? false }
}
