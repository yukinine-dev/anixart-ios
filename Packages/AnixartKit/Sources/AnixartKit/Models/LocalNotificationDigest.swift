import Foundation

/// A system notification to put on screen for one entry of the Anixart feed.
public struct LocalNotificationMessage: Equatable, Sendable {
    public let key: String
    public let title: String
    public let body: String

    public init(key: String, title: String, body: String) {
        self.key = key
        self.title = title
        self.body = body
    }
}

/// Which entries a device has already dealt with. Kept per account.
public struct LocalNotificationLedger: Codable, Equatable, Sendable {
    public var profileID: Int
    /// Oldest first, so trimming drops what is least likely to come back.
    public var seen: [String]

    public init(profileID: Int, seen: [String]) {
        self.profileID = profileID
        self.seen = seen
    }
}

/// Decides what a background check has to announce. Pure: no network, no clock.
public enum LocalNotificationDigest {
    /// Several pages of the feed, so an entry that moves down is still remembered.
    public static let capacity = 300

    /// The type is part of the key because nothing says ids are unique across kinds.
    public static func key(for notification: AnixartNotification) -> String? {
        guard let id = notification.base.id else { return nil }
        return "\(notification.base.type ?? "unknown"):\(id)"
    }

    /// With no ledger for this account the page only becomes the starting point:
    /// switching notifications on must not replay what is already there. Afterwards
    /// an entry is announced when the server calls it new and it was not seen before.
    public static func advance(
        _ ledger: LocalNotificationLedger?, with items: [AnixartNotification], profileID: Int
    ) -> (fresh: [LocalNotificationMessage], ledger: LocalNotificationLedger) {
        let previous = ledger?.profileID == profileID ? ledger : nil
        var seen = previous?.seen ?? []
        var known = Set(seen)
        var fresh: [LocalNotificationMessage] = []
        // The feed is newest first; the ledger and the announcements go oldest first.
        for item in items.reversed() {
            guard let key = key(for: item), known.insert(key).inserted else { continue }
            seen.append(key)
            if previous != nil, item.base.isNew == true { fresh.append(message(for: item, key: key)) }
        }
        if seen.count > capacity { seen.removeFirst(seen.count - capacity) }
        return (fresh, LocalNotificationLedger(profileID: profileID, seen: seen))
    }

    /// The newest few are shown one by one; the rest are only counted.
    public static func limited(_ fresh: [LocalNotificationMessage], to limit: Int = 5) -> [LocalNotificationMessage] {
        guard limit > 1, fresh.count > limit else { return fresh }
        let shown = fresh.suffix(limit - 1)
        let rest = fresh.count - shown.count
        let summary = LocalNotificationMessage(key: "summary", title: "Anixart",
                                               body: "Ещё новых уведомлений: \(rest)")
        return [summary] + shown
    }

    static func message(for notification: AnixartNotification, key: String) -> LocalNotificationMessage {
        let title: String
        let body: String
        switch notification {
        case .episode(let item):
            title = text(item.episode?.release?.titleRu) ?? "Новая серия"
            let details = [item.episode?.name, item.episode?.source?.type?.name].compactMap(text)
            body = details.isEmpty ? "Вышла новая серия" : details.joined(separator: " · ")
        case .relatedRelease(let item):
            title = text(item.release?.titleRu) ?? "Новый релиз"
            body = "Добавлено в знакомую вам франшизу"
        case .friend(let item):
            title = text(item.byProfile?.login) ?? "Друзья"
            body = "Активность в друзьях"
        case .article(let item):
            title = text(item.article?.value?.channel?.title) ?? "Новая запись"
            body = "Новая запись в блоге или канале"
        case .comment(let item):
            title = text(item.comment?.value?.profile?.login) ?? "Комментарий"
            body = text(item.comment?.value?.message) ?? "Новый комментарий или ответ"
        case .unsupported:
            title = "Anixart"
            body = "Новое уведомление"
        }
        return LocalNotificationMessage(key: key, title: title, body: body)
    }

    private static func text(_ value: String?) -> String? {
        guard let value = value?.trimmingCharacters(in: .whitespacesAndNewlines), !value.isEmpty else { return nil }
        return value
    }
}
