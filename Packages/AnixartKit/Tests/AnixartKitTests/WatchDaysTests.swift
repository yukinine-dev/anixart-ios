import XCTest
@testable import AnixartKit

final class WatchDaysTests: XCTestCase {
    func testEveryDayUpToYesterdayIsListed() throws {
        var calendar = Calendar(identifier: .gregorian)
        calendar.timeZone = try XCTUnwrap(TimeZone(secondsFromGMT: 0))
        let day = 86_400
        let now = Date(timeIntervalSince1970: TimeInterval(100 * day + 3_600))
        let days = WatchDays.last(10, points: [(99 * day + 5, 3), (95 * day, 2), (100 * day + 1, 9), (80 * day, 7)],
                                  now: now, calendar: calendar)
        XCTAssertEqual(days.map(\.count), [0, 0, 0, 0, 0, 2, 0, 0, 0, 3])
        XCTAssertEqual(days.first?.date, Date(timeIntervalSince1970: TimeInterval(90 * day)))
    }
}
