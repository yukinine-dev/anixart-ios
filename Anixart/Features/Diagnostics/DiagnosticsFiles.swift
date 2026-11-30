import Foundation
import AnixartKit

/// The log on disk, so a report can still tell what happened before a restart: this
/// launch, the two before it and the crashes iOS or the app noted.
enum DiagnosticsFiles {
    static let folder: URL = (FileManager.default.urls(for: .cachesDirectory, in: .userDomainMask).first
        ?? FileManager.default.temporaryDirectory).appendingPathComponent("diagnostics", isDirectory: true)

    static var current: URL { folder.appendingPathComponent("session.log") }
    static var previous: URL { folder.appendingPathComponent("session-1.log") }
    static var earlier: URL { folder.appendingPathComponent("session-2.log") }
    static var crashes: URL { folder.appendingPathComponent("crashes.log") }

    private static let queue = DispatchQueue(label: "app.anixart.client.diagnostics", qos: .utility)
    private static let sessionLimit = 400_000
    private static let crashLimit = 200_000

    /// Called once per launch, before anything is written. A background wake is a launch
    /// too, so two earlier ones are kept rather than one.
    static func startLaunch() {
        let manager = FileManager.default
        try? manager.createDirectory(at: folder, withIntermediateDirectories: true)
        try? manager.removeItem(at: earlier)
        try? manager.moveItem(at: previous, to: earlier)
        try? manager.moveItem(at: current, to: previous)
    }

    static func append(_ line: String) {
        queue.async { write(line, to: current, limit: sessionLimit) }
    }

    /// Written at once: the process may be gone a moment later.
    static func appendCrash(_ text: String) {
        let line = DiagnosticEvent.timestamp(Date()) + " " + DiagnosticRedactor.clean(text)
        queue.sync { write(line, to: crashes, limit: crashLimit) }
    }

    static func lines(of url: URL, last count: Int) -> [String] {
        queue.sync {
            guard let data = try? Data(contentsOf: url) else { return [] }
            return String(decoding: data, as: UTF8.self)
                .split(separator: "\n", omittingEmptySubsequences: true)
                .suffix(count).map(String.init)
        }
    }

    private static func write(_ line: String, to url: URL, limit: Int) {
        let data = Data((line + "\n").utf8)
        guard let handle = try? FileHandle(forWritingTo: url) else {
            try? data.write(to: url)
            return
        }
        defer { try? handle.close() }
        guard let size = try? handle.seekToEnd() else { return }
        try? handle.write(contentsOf: data)
        if size > UInt64(limit), let all = try? Data(contentsOf: url) {
            try? Data(all.suffix(limit / 2)).write(to: url)
        }
    }
}
