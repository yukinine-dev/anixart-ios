import Foundation

/// One line of the diagnostic log.
public struct DiagnosticEvent: Sendable, Equatable {
    public enum Category: String, Sendable {
        case app, screen, tap, network, window, keyboard, system, crash, mark
    }

    public let date: Date
    public let category: Category
    public let text: String

    public init(date: Date, category: Category, text: String) {
        self.date = date
        self.category = category
        self.text = text
    }

    public var line: String {
        "\(Self.timestamp(date)) [\(category.rawValue)] \(text)"
    }

    public static func timestamp(_ date: Date) -> String {
        let formatter = ISO8601DateFormatter()
        formatter.formatOptions = [.withInternetDateTime, .withFractionalSeconds]
        return formatter.string(from: date)
    }
}

/// What the app did lately, kept in memory so a report can cover the last seconds or
/// minutes. Secrets are cut out before a line is stored, so nothing downstream (the
/// file on disk, the shared report) ever holds them.
public final class DiagnosticLog: @unchecked Sendable {
    public static let shared = DiagnosticLog()

    private let lock = NSLock()
    private let capacity: Int
    private var events: [DiagnosticEvent] = []
    private var sink: (@Sendable (DiagnosticEvent) -> Void)?

    public init(capacity: Int = 4_000) {
        self.capacity = max(1, capacity)
    }

    /// Called with every stored event; the app uses it to write the log to disk.
    public func setSink(_ sink: (@Sendable (DiagnosticEvent) -> Void)?) {
        lock.lock()
        self.sink = sink
        lock.unlock()
    }

    public func add(_ category: DiagnosticEvent.Category, _ text: String, at date: Date = Date()) {
        let event = DiagnosticEvent(date: date, category: category, text: DiagnosticRedactor.clean(text))
        lock.lock()
        events.append(event)
        // Trimmed in batches, so a full log does not shift the array on every line.
        if events.count > capacity + capacity / 4 { events.removeFirst(events.count - capacity) }
        let sink = self.sink
        lock.unlock()
        sink?(event)
    }

    /// The events of the last `seconds` before `now`; everything kept when nil.
    public func events(last seconds: TimeInterval?, now: Date = Date()) -> [DiagnosticEvent] {
        lock.lock()
        let kept = Array(events.suffix(capacity))
        lock.unlock()
        guard let seconds else { return kept }
        let start = now.addingTimeInterval(-seconds)
        return kept.filter { $0.date >= start && $0.date <= now }
    }
}
