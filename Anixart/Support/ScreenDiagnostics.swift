import SwiftUI
import UIKit
import AnixartKit

/// A small log for the «black screen» reports: what is on screen after the app returns
/// and after settings open, and whether the main thread stopped answering. It holds
/// class names and view geometry only, nothing about the account, stays on the device
/// and leaves it only when the viewer shares it.
final class ScreenDiagnostics: @unchecked Sendable {
    static let shared = ScreenDiagnostics()

    let fileURL: URL = (FileManager.default.urls(for: .cachesDirectory, in: .userDomainMask).first
        ?? FileManager.default.temporaryDirectory).appendingPathComponent("screen-log.txt")

    private let queue = DispatchQueue(label: "app.anixart.client.screen-log", qos: .utility)
    private let lock = NSLock()
    private var lastAnswer = Date()
    private var isActive = false
    private var isStalled = false
    private var timer: DispatchSourceTimer?
    private static let limit = 60_000

    func record(_ text: String) {
        DiagnosticLog.shared.add(.screen, text)
        let line = ISO8601DateFormatter().string(from: Date()) + " " + text + "\n"
        queue.async { [fileURL] in
            var log = (try? String(contentsOf: fileURL, encoding: .utf8)) ?? ""
            log += line
            if log.count > Self.limit { log = String(log.suffix(Self.limit / 2)) }
            try? log.write(to: fileURL, atomically: true, encoding: .utf8)
        }
    }

    /// Pings the main thread once a second while the app is active.
    func setActive(_ active: Bool) {
        lock.lock()
        isActive = active
        lastAnswer = Date()
        lock.unlock()
        guard timer == nil else { return }
        let timer = DispatchSource.makeTimerSource(queue: queue)
        timer.schedule(deadline: .now() + 1, repeating: 1)
        timer.setEventHandler { [weak self] in self?.ping() }
        self.timer = timer
        timer.resume()
    }

    private func ping() {
        lock.lock()
        let active = isActive
        let silence = Date().timeIntervalSince(lastAnswer)
        let wasStalled = isStalled
        if active, silence > 5 { isStalled = true }
        lock.unlock()
        guard active else { return }
        if silence > 5, !wasStalled { record("MAIN THREAD silent for \(Int(silence)) s") }
        DispatchQueue.main.async { [weak self] in
            guard let self else { return }
            self.lock.lock()
            let recovered = self.isStalled
            let silence = Date().timeIntervalSince(self.lastAnswer)
            self.isStalled = false
            self.lastAnswer = Date()
            self.lock.unlock()
            if recovered { self.record("main thread answers again after \(Int(silence)) s") }
        }
    }

    /// Writes down the windows and what is presented in them, a moment after `event`.
    @MainActor
    func snapshot(_ event: String, after delay: TimeInterval = 1.5) {
        Task { @MainActor in
            try? await Task.sleep(for: .seconds(delay))
            let windows = UIApplication.shared.connectedScenes.compactMap { $0 as? UIWindowScene }.flatMap(\.windows)
            record((["\(event):"] + Self.describe(windows: windows)).joined(separator: "\n"))
        }
    }

    /// The windows and what is presented in them, one line each.
    @MainActor
    static func describe(windows: [UIWindow]) -> [String] {
        var lines = ["windows \(windows.count)"]
        for window in windows {
            lines.append("  window \(type(of: window)) hidden=\(window.isHidden) alpha=\(window.alpha) key=\(window.isKeyWindow) level=\(window.windowLevel.rawValue) background=\(window.backgroundColor?.cgColor.alpha ?? 0) subviews=\(window.subviews.count)")
            for view in window.subviews { lines.append("    top view " + describe(view)) }
            var controller = window.rootViewController
            while let current = controller {
                let view = current.viewIfLoaded
                lines.append("    controller \(type(of: current)) " + (view.map { describe($0) } ?? "not loaded")
                             + " leaving=\(current.isBeingDismissed) arriving=\(current.isBeingPresented)")
                // What is inside the page on top: an empty page looks the same as a
                // shown one in the lines above.
                if current.presentedViewController == nil, let view { lines += tree(view, depth: 1).prefix(80) }
                controller = current.presentedViewController
            }
        }
        return lines
    }

    /// The views under `view`, a few levels down and not endlessly many.
    @MainActor
    private static func tree(_ view: UIView, depth: Int) -> [String] {
        guard depth <= 6 else { return [] }
        let indent = String(repeating: "  ", count: depth + 2)
        return view.subviews.prefix(8).flatMap { child in
            [indent + describe(child)] + tree(child, depth: depth + 1)
        }
    }

    @MainActor
    private static func describe(_ view: UIView) -> String {
        "\(type(of: view)) hidden=\(view.isHidden) alpha=\(view.alpha) frame=\(view.frame) inWindow=\(view.window != nil) subviews=\(view.subviews.count)"
    }
}
