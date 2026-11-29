import XCTest
@testable import AnixartKit

final class LocalNotificationDigestTests: XCTestCase {
    private func entry(_ id: Int, type: String = "somethingElse", isNew: Bool = true) throws -> AnixartNotification {
        let json = "{\"id\":\(id),\"type\":\"\(type)\",\"is_new\":\(isNew)}"
        return try JSONDecoder().decode(AnixartNotification.self, from: Data(json.utf8))
    }

    func testFirstCheckOnlyRemembers() throws {
        let result = LocalNotificationDigest.advance(nil, with: [try entry(2), try entry(1)], profileID: 7)
        XCTAssertTrue(result.fresh.isEmpty)
        XCTAssertEqual(result.ledger.seen, ["somethingElse:1", "somethingElse:2"])
    }

    func testLaterCheckAnnouncesUnseenUnreadOnce() throws {
        let start = LocalNotificationDigest.advance(nil, with: [try entry(1)], profileID: 7).ledger
        let page = [try entry(3), try entry(2, isNew: false), try entry(1)]
        let first = LocalNotificationDigest.advance(start, with: page, profileID: 7)
        XCTAssertEqual(first.fresh.map(\.key), ["somethingElse:3"])
        XCTAssertTrue(LocalNotificationDigest.advance(first.ledger, with: page, profileID: 7).fresh.isEmpty)
    }

    func testSameIDOfAnotherKindIsAnotherEntry() throws {
        let start = LocalNotificationDigest.advance(nil, with: [try entry(1, type: "one")], profileID: 7).ledger
        let result = LocalNotificationDigest.advance(start, with: [try entry(1, type: "two")], profileID: 7)
        XCTAssertEqual(result.fresh.map(\.key), ["two:1"])
    }

    func testAnotherAccountStartsAgain() throws {
        let start = LocalNotificationDigest.advance(nil, with: [try entry(1)], profileID: 7).ledger
        let result = LocalNotificationDigest.advance(start, with: [try entry(9)], profileID: 8)
        XCTAssertTrue(result.fresh.isEmpty)
        XCTAssertEqual(result.ledger.profileID, 8)
    }

    func testLedgerIsBounded() throws {
        let page = try (0..<(LocalNotificationDigest.capacity + 20)).reversed().map { try entry($0) }
        let result = LocalNotificationDigest.advance(nil, with: page, profileID: 7)
        XCTAssertEqual(result.ledger.seen.count, LocalNotificationDigest.capacity)
        XCTAssertEqual(result.ledger.seen.first, "somethingElse:20")
    }

    func testManyAreSummarised() {
        let fresh = (1...8).map { LocalNotificationMessage(key: "\($0)", title: "t", body: "b") }
        let shown = LocalNotificationDigest.limited(fresh, to: 5)
        XCTAssertEqual(shown.map(\.key), ["summary", "5", "6", "7", "8"])
        XCTAssertEqual(shown.first?.body, "Ещё новых уведомлений: 4")
        XCTAssertEqual(LocalNotificationDigest.limited(Array(fresh.prefix(5)), to: 5).count, 5)
    }
}
