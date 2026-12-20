import XCTest
@testable import AnixartKit

final class ScheduleOrderTests: XCTestCase {
    func testEveryDayStartsWithTodayAndRetainsWholeWeek() throws {
        var calendar = Calendar(identifier: .gregorian)
        calendar.timeZone = try XCTUnwrap(TimeZone(secondsFromGMT: 0))
        let monday = try XCTUnwrap(calendar.date(from: DateComponents(year: 2026, month: 12, day: 14)))
        let schedule = try JSONDecoder().decode(ScheduleResponse.self, from: Data("{}".utf8))
        for offset in 0..<7 {
            let date = try XCTUnwrap(calendar.date(byAdding: .day, value: offset, to: monday))
            let days = schedule.startingToday(on: date, calendar: calendar)
            XCTAssertEqual(days.count, 7)
            XCTAssertEqual(days.map(\.title), Array(schedule.byWeekday[offset...] + schedule.byWeekday[..<offset]).map(\.title))
        }
    }

    func testRotationPreservesReleasesAndUsesLocalDay() throws {
        let schedule = try JSONDecoder().decode(ScheduleResponse.self, from: Data(#"{"monday":[{"id":1}],"sunday":[{"id":7}]}"#.utf8))
        var calendar = Calendar(identifier: .gregorian)
        calendar.timeZone = try XCTUnwrap(TimeZone(secondsFromGMT: -5 * 3600))
        // Monday in UTC is still Sunday in this time zone.
        let date = try XCTUnwrap(ISO8601DateFormatter().date(from: "2026-12-21T02:00:00Z"))
        let days = schedule.startingToday(on: date, calendar: calendar)
        XCTAssertEqual(days.first?.title, "Воскресенье")
        XCTAssertEqual(days.first?.releases.map(\.id), [7])
        XCTAssertEqual(days[1].releases.map(\.id), [1])
    }
}
