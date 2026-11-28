import XCTest
@testable import AnixartKit

final class CommentBadgeDecodingTests: XCTestCase {
    /// The author object as `release/comment/all` sends it.
    func testCommentAuthorCarriesTheBadge() throws {
        let json = """
        {"id":1,"login":"user","badge_id":7,"badge_name":"Значок","badge_type":0,
         "badge_url":"https://example.com/badge.webp","is_verified":true}
        """
        let profile = try JSONDecoder().decode(ProfileCompact.self, from: Data(json.utf8))
        XCTAssertEqual(profile.badgeId, 7)
        XCTAssertEqual(profile.badgeName, "Значок")
        XCTAssertEqual(profile.badgeType, 0)
        XCTAssertEqual(profile.badgeUrl, "https://example.com/badge.webp")
    }
}
