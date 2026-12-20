import Foundation

/// The voice-over and source of the last started episode of each release, for
/// «Продолжать с прошлого просмотра». Kept on the device only.
enum LastPlaybackPick {
    private static let storageKey = "playback.lastPick"
    private static let limit = 400

    static func store(typeID: Int, sourceID: Int, releaseID: Int, defaults: UserDefaults = .standard) {
        var all = defaults.dictionary(forKey: storageKey) as? [String: [Int]] ?? [:]
        let key = String(releaseID)
        all[key] = [typeID, sourceID]
        // Only a convenience; keep it from growing without bound.
        if all.count > limit, let other = all.keys.first(where: { $0 != key }) { all[other] = nil }
        defaults.set(all, forKey: storageKey)
    }

    private static func pick(releaseID: Int, defaults: UserDefaults) -> [Int]? {
        let all = defaults.dictionary(forKey: storageKey) as? [String: [Int]]
        guard let pick = all?[String(releaseID)], pick.count == 2 else { return nil }
        return pick
    }

    static func typeID(releaseID: Int, defaults: UserDefaults = .standard) -> Int? {
        pick(releaseID: releaseID, defaults: defaults)?[0]
    }

    static func sourceID(releaseID: Int, typeID: Int, defaults: UserDefaults = .standard) -> Int? {
        guard UserDefaults.standard.object(forKey: PlaybackPreferenceKey.continuesFromLast) as? Bool ?? true,
              let pick = pick(releaseID: releaseID, defaults: defaults), pick[0] == typeID else { return nil }
        return pick[1]
    }
}
