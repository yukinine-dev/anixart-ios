import BackgroundTasks
import Foundation
import UserNotifications
import AnixartKit

/// Notifications without a push server: now and then iOS wakes the app, it reads the
/// Anixart notification feed and puts what is new on screen. Reading the feed does not
/// mark anything read; the app does that with a separate request.
@MainActor
enum BackgroundNotifications {
    /// Also listed in `BGTaskSchedulerPermittedIdentifiers` (project.yml).
    nonisolated static let taskIdentifier = "app.anixart.client.notifications"
    nonisolated static let enabledKey = "notifications.local.enabled"
    nonisolated static let lastRunDateKey = "notifications.local.lastRun.date"
    nonisolated static let lastRunResultKey = "notifications.local.lastRun.result"
    private static let ledgerKey = "notifications.local.ledger"
    private static let requestPrefix = "anixart."
    /// The soonest the next run may be. iOS picks the real moment, often much later.
    private static let earliestDelay: TimeInterval = 15 * 60

    enum Outcome: Equatable {
        case off, signedOut, notPermitted, failed
        case checked(shown: Int)

        var summary: String {
            switch self {
            case .off: return "уведомления выключены"
            case .signedOut: return "вход не выполнен"
            case .notPermitted: return "нет разрешения iOS на уведомления"
            case .failed: return "сервер не ответил"
            case .checked(let shown): return shown == 0 ? "новых нет" : "показано новых: \(shown)"
            }
        }
    }

    static var isEnabled: Bool { UserDefaults.standard.bool(forKey: enabledKey) }

    /// Asks for the next run. Replaces an already pending request of the same name.
    static func schedule() {
        guard isEnabled else { return }
        let request = BGAppRefreshTaskRequest(identifier: taskIdentifier)
        request.earliestBeginDate = Date(timeIntervalSinceNow: earliestDelay)
        // Fails on the simulator and when background refresh is off; the settings
        // page shows the latter.
        try? BGTaskScheduler.shared.submit(request)
    }

    static func disable() {
        BGTaskScheduler.shared.cancel(taskRequestWithIdentifier: taskIdentifier)
        forgetAccount()
    }

    /// After signing out nothing of the old account stays on the lock screen.
    static func forgetAccount() {
        UserDefaults.standard.removeObject(forKey: ledgerKey)
        UNUserNotificationCenter.current().removeAllDeliveredNotifications()
        UNUserNotificationCenter.current().removeAllPendingNotificationRequests()
    }

    /// The work of one background run. The app may have been started for it with no
    /// screen at all, so it relies on the stored token, not on the restored session.
    static func runInBackground(_ environment: AppEnvironment) async {
        schedule()
        let outcome = await check(client: environment.client, tokenStore: environment.tokenStore)
        guard !Task.isCancelled else { return }
        UserDefaults.standard.set(Date().timeIntervalSince1970, forKey: lastRunDateKey)
        UserDefaults.standard.set(outcome.summary, forKey: lastRunResultKey)
    }

    @discardableResult
    static func check(client: AnixartClient, tokenStore: any TokenStore) async -> Outcome {
        guard isEnabled else { return .off }
        guard let token = await tokenStore.token(), !token.isEmpty,
              let profileID = await tokenStore.profileID(), profileID > 0 else { return .signedOut }
        let center = UNUserNotificationCenter.current()
        switch await center.notificationSettings().authorizationStatus {
        case .authorized, .provisional, .ephemeral: break
        default: return .notPermitted
        }
        var endpoint = NotificationEndpoints.all(page: 0)
        endpoint.auth = .matchingToken(token)
        guard let items = try? await client.send(endpoint).content else { return .failed }
        // The account or the switch may have changed while the request was away.
        let current = await tokenStore.token()
        guard !Task.isCancelled, isEnabled, current == token else { return .failed }

        let stored = UserDefaults.standard.data(forKey: ledgerKey)
            .flatMap { try? JSONDecoder().decode(LocalNotificationLedger.self, from: $0) }
        let result = LocalNotificationDigest.advance(stored, with: items, profileID: profileID)
        if let data = try? JSONEncoder().encode(result.ledger) {
            UserDefaults.standard.set(data, forKey: ledgerKey)
        }
        for message in LocalNotificationDigest.limited(result.fresh) {
            let content = UNMutableNotificationContent()
            content.title = message.title
            content.body = message.body
            content.sound = .default
            try? await center.add(UNNotificationRequest(identifier: requestPrefix + message.key,
                                                        content: content, trigger: nil))
        }
        return .checked(shown: result.fresh.count)
    }
}

/// Set by a tap on a notification; `RootView` then opens the notification page.
@MainActor
@Observable
final class NotificationTapRoute {
    static let shared = NotificationTapRoute()
    var isRequested = false
}

final class LocalNotificationDelegate: NSObject, UNUserNotificationCenterDelegate {
    func userNotificationCenter(_ center: UNUserNotificationCenter, willPresent notification: UNNotification,
                                withCompletionHandler completionHandler:
                                @escaping (UNNotificationPresentationOptions) -> Void) {
        completionHandler([.banner, .list, .sound])
    }

    func userNotificationCenter(_ center: UNUserNotificationCenter, didReceive response: UNNotificationResponse,
                                withCompletionHandler completionHandler: @escaping () -> Void) {
        Task { @MainActor in NotificationTapRoute.shared.isRequested = true }
        completionHandler()
    }
}
