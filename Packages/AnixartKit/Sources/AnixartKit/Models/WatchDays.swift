import Foundation

/// The days of «Динамика просмотра»: the server lists only days with views, Android
/// draws every day up to yesterday.
public enum WatchDays {
    public struct Day: Equatable, Sendable {
        public let date: Date
        public let count: Int
    }

    public static func last(_ number: Int, points: [(timestamp: Int, count: Int)],
                            now: Date, calendar: Calendar) -> [Day] {
        var counts: [Date: Int] = [:]
        for point in points where point.timestamp > 0 {
            let day = calendar.startOfDay(for: Date(timeIntervalSince1970: TimeInterval(point.timestamp)))
            counts[day, default: 0] += max(0, point.count)
        }
        let today = calendar.startOfDay(for: now)
        return (1...max(1, number)).reversed().compactMap { back in
            calendar.date(byAdding: .day, value: -back, to: today).map { Day(date: $0, count: counts[$0] ?? 0) }
        }
    }
}
