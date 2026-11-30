import UIKit
import MetricKit
import AnixartKit

/// Feeds the diagnostic log from the moment the app starts: its life cycle, windows,
/// keyboard, touches, the page on screen and crashes.
@MainActor
final class DiagnosticsRecorder {
    static let shared = DiagnosticsRecorder()

    let launchDate = Date()
    private var isStarted = false
    private var timer: Timer?
    private var lastPage = ""
    private let crashReports = CrashReports()

    func start() {
        guard !isStarted else { return }
        isStarted = true
        DiagnosticsFiles.startLaunch()
        DiagnosticLog.shared.setSink { DiagnosticsFiles.append($0.line) }
        DiagnosticLog.shared.add(.app, "launch")
        CrashReports.watchExceptions()
        MXMetricManager.shared.add(crashReports)
        observe()
        let timer = Timer(timeInterval: 1, repeats: true) { _ in
            MainActor.assumeIsolated { DiagnosticsRecorder.shared.look() }
        }
        RunLoop.main.add(timer, forMode: .common)
        self.timer = timer
    }

    /// Windows of every scene, the floating button's own one left out.
    static func appWindows() -> [UIWindow] {
        UIApplication.shared.connectedScenes.compactMap { $0 as? UIWindowScene }
            .flatMap(\.windows).filter { !($0 is DiagnosticsWindow) }
    }

    /// Once a second: watches new windows for touches and notes a change of page.
    private func look() {
        guard UIApplication.shared.applicationState == .active else { return }
        let windows = Self.appWindows().filter {
            AppThemeUIKit.paints(level: $0.windowLevel, className: NSStringFromClass(type(of: $0)))
        }
        for window in windows where !(window.gestureRecognizers ?? []).contains(where: { $0 is TouchTrace }) {
            window.addGestureRecognizer(TouchTrace(target: nil, action: nil))
        }
        guard let window = windows.first(where: \.isKeyWindow) ?? windows.first else { return }
        let page = Self.page(in: window)
        if page != lastPage {
            lastPage = page
            DiagnosticLog.shared.add(.screen, "page: \(page)")
        }
    }

    /// The controllers behind what is drawn in the middle of the window, innermost
    /// first. Sections hidden by opacity are not hit, so this names the shown one.
    static func page(in window: UIWindow) -> String {
        let middle = CGPoint(x: window.bounds.midX, y: window.bounds.midY)
        var responder: UIResponder? = window.hitTest(middle, with: nil)
        var names: [String] = []
        while let current = responder {
            if let controller = current as? UIViewController {
                var name = String(String(describing: type(of: controller)).prefix(90))
                if let title = controller.navigationItem.title, !title.isEmpty { name += " «\(title.prefix(40))»" }
                names.append(name)
            }
            responder = current.next
        }
        return names.isEmpty ? "nothing answers in the middle of the screen" : names.joined(separator: " < ")
    }

    private func observe() {
        let plain: [(Notification.Name, DiagnosticEvent.Category, String)] = [
            (UIApplication.willResignActiveNotification, .app, "will resign active"),
            (UIApplication.didEnterBackgroundNotification, .app, "entered background"),
            (UIApplication.willEnterForegroundNotification, .app, "will enter foreground"),
            (UIApplication.didBecomeActiveNotification, .app, "became active"),
            (UIApplication.didReceiveMemoryWarningNotification, .system, "memory warning"),
            (UIApplication.willTerminateNotification, .app, "will terminate"),
            (UIResponder.keyboardDidHideNotification, .keyboard, "keyboard hidden"),
            (ProcessInfo.thermalStateDidChangeNotification, .system, "thermal state changed"),
            (.NSProcessInfoPowerStateDidChange, .system, "low power mode changed")
        ]
        for (name, category, text) in plain {
            NotificationCenter.default.addObserver(forName: name, object: nil, queue: .main) { _ in
                DiagnosticLog.shared.add(category, text)
            }
        }
        NotificationCenter.default.addObserver(forName: UIResponder.keyboardDidShowNotification,
                                               object: nil, queue: .main) { note in
            let frame = (note.userInfo?[UIResponder.keyboardFrameEndUserInfoKey] as? NSValue)?.cgRectValue
            DiagnosticLog.shared.add(.keyboard, "keyboard shown \(frame.map { "\($0)" } ?? "")")
        }
        let windowEvents: [(Notification.Name, String)] = [
            (UIWindow.didBecomeVisibleNotification, "visible"),
            (UIWindow.didBecomeHiddenNotification, "hidden"),
            (UIWindow.didBecomeKeyNotification, "became key")
        ]
        for (name, text) in windowEvents {
            NotificationCenter.default.addObserver(forName: name, object: nil, queue: .main) { note in
                guard let window = note.object as? UIWindow else { return }
                MainActor.assumeIsolated {
                    DiagnosticLog.shared.add(.window, "\(type(of: window)) \(text), level \(window.windowLevel.rawValue), "
                                             + "background alpha \(window.backgroundColor?.cgColor.alpha ?? 0)")
                }
            }
        }
        NotificationCenter.default.addObserver(forName: UIScene.didActivateNotification,
                                               object: nil, queue: .main) { _ in
            MainActor.assumeIsolated { DiagnosticsOverlay.shared.refresh() }
        }
    }
}

/// Exceptions are written as they happen; other crashes arrive from iOS through
/// MetricKit on a later launch, when iOS chooses to send them.
final class CrashReports: NSObject, MXMetricManagerSubscriber {
    private nonisolated(unsafe) static var earlierHandler: (@convention(c) (NSException) -> Void)?

    static func watchExceptions() {
        earlierHandler = NSGetUncaughtExceptionHandler()
        NSSetUncaughtExceptionHandler { exception in
            DiagnosticsFiles.appendCrash("uncaught exception \(exception.name.rawValue): \(exception.reason ?? "")\n"
                                         + exception.callStackSymbols.joined(separator: "\n"))
            CrashReports.earlierHandler?(exception)
        }
    }

    func didReceive(_ payloads: [MXDiagnosticPayload]) {
        for payload in payloads {
            let text = String(decoding: payload.jsonRepresentation(), as: UTF8.self)
            DiagnosticsFiles.appendCrash("MetricKit diagnostic: \(text.prefix(60_000))")
        }
    }
}
