import UIKit
import OSLog
import AnixartKit

/// The screen as it was when the report was asked for, and the report built from it.
struct DiagnosticsCapture {
    let date: Date
    let header: [(String, String)]
    let screen: [String]
    let screenshot: UIImage?

    /// Taken before the panel opens, so the panel is in neither the picture nor the list.
    @MainActor
    static func now() -> DiagnosticsCapture {
        let windows = DiagnosticsRecorder.appWindows()
        return DiagnosticsCapture(date: Date(), header: makeHeader(),
                                  screen: ScreenDiagnostics.describe(windows: windows),
                                  screenshot: picture(of: windows))
    }

    @MainActor
    private static func picture(of windows: [UIWindow]) -> UIImage? {
        let shown = windows.filter { !$0.isHidden && $0.alpha > 0.01 }
            .sorted { $0.windowLevel.rawValue < $1.windowLevel.rawValue }
        guard let bounds = shown.first?.screen.bounds else { return nil }
        return UIGraphicsImageRenderer(bounds: bounds).image { _ in
            for window in shown { window.drawHierarchy(in: window.frame, afterScreenUpdates: false) }
        }
    }

    @MainActor
    private static func makeHeader() -> [(String, String)] {
        let info = Bundle.main.infoDictionary
        let defaults = UserDefaults.standard
        let screen = UIScreen.main
        var lines: [(String, String)] = [
            ("Version", "\(info?["AnixartVersionLabel"] as? String ?? "?") "
                + "(\(info?["CFBundleShortVersionString"] as? String ?? "?"), build \(info?["CFBundleVersion"] as? String ?? "?"))"),
            ("Device", "\(deviceModel()), iOS \(UIDevice.current.systemVersion)"),
            ("Screen", "\(Int(screen.bounds.width))x\(Int(screen.bounds.height)) @\(screen.scale)"),
            ("Language", Locale.preferredLanguages.first ?? "?"),
            ("Memory used", memoryUsed()),
            ("Thermal state", "\(ProcessInfo.processInfo.thermalState.rawValue)"),
            ("Low power mode", ProcessInfo.processInfo.isLowPowerModeEnabled ? "yes" : "no"),
            ("System appearance", screen.traitCollection.userInterfaceStyle == .dark ? "dark" : "light"),
            ("Launched", DiagnosticEvent.timestamp(DiagnosticsRecorder.shared.launchDate))
        ]
        let settings = [
            DeviceAppearancePreferenceKey.colorScheme, DeviceAppearancePreferenceKey.deepBlack,
            DeviceAppearancePreferenceKey.accent, DeviceAppearancePreferenceKey.resourceSaving,
            DeviceAppearancePreferenceKey.launchTab, AppFont.preferenceStorageKey,
            "onboarding.welcomeShown", AnixartClient.alternativeConnectionKey,
            "diagnostics.omitAPIVersion", "diagnostics.androidUserAgent"
        ]
        lines += settings.map { ("Setting \($0)", defaults.object(forKey: $0).map { "\($0)" } ?? "default") }
        return lines
    }

    /// The whole report. `seconds` nil means everything kept since the launch.
    func report(last seconds: TimeInterval?, signedIn: Bool) async -> String {
        // Plain values only cross to the background task; the picture stays here.
        let date = self.date, screen = self.screen
        let span = seconds.map { "last \(Int($0)) s" } ?? "since launch"
        let header = self.header + [("Signed in", signedIn ? "yes" : "no"),
                                    ("Captured", DiagnosticEvent.timestamp(date)),
                                    ("Time span", span)]
        return await Task.detached(priority: .userInitiated) {
            let events = DiagnosticLog.shared.events(last: seconds, now: date)
            let start = seconds.map { date.addingTimeInterval(-$0) }
            return DiagnosticReport.compose(
                header: header,
                sections: [
                    .init("Screen at capture", screen),
                    .init("Events, \(span)", events.map(\.line)),
                    .init("System log, \(span)", DiagnosticsCapture.systemLog(since: start, limit: 1_500)),
                    .init("Crashes", DiagnosticsFiles.lines(of: DiagnosticsFiles.crashes, last: 400)),
                    .init("Previous launch, end of log", DiagnosticsFiles.lines(of: DiagnosticsFiles.previous, last: 500)),
                    .init("Launch before that, end of log", DiagnosticsFiles.lines(of: DiagnosticsFiles.earlier, last: 250))
                ])
        }.value
    }

    /// What this process wrote to the iOS log: the app's own messages and the warnings
    /// of the system frameworks inside it.
    private static func systemLog(since: Date?, limit: Int) -> [String] {
        do {
            let store = try OSLogStore(scope: .currentProcessIdentifier)
            let entries = try store.getEntries(at: since.map { store.position(date: $0) })
            var lines: [String] = []
            for case let entry as OSLogEntryLog in entries {
                if let since, entry.date < since { continue }
                lines.append("\(DiagnosticEvent.timestamp(entry.date)) level \(entry.level.rawValue) "
                             + "\(entry.subsystem) \(entry.category): \(entry.composedMessage.prefix(500))")
                if lines.count >= limit * 2 { lines.removeFirst(limit) }
            }
            return Array(lines.suffix(limit))
        } catch {
            return ["the system log could not be read: \(error.localizedDescription)"]
        }
    }

    private static func deviceModel() -> String {
        var name = utsname()
        uname(&name)
        return withUnsafeBytes(of: name.machine) { String(decoding: $0.prefix { $0 != 0 }, as: UTF8.self) }
    }

    private static func memoryUsed() -> String {
        var info = task_vm_info_data_t()
        var count = mach_msg_type_number_t(MemoryLayout<task_vm_info_data_t>.size / MemoryLayout<natural_t>.size)
        let result = withUnsafeMutablePointer(to: &info) { pointer in
            pointer.withMemoryRebound(to: integer_t.self, capacity: Int(count)) {
                task_info(mach_task_self_, task_flavor_t(TASK_VM_INFO), $0, &count)
            }
        }
        return result == KERN_SUCCESS ? "\(info.phys_footprint / 1_048_576) MB" : "unknown"
    }
}
