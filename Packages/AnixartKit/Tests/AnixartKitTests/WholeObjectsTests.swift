import XCTest
@testable import AnixartKit

final class WholeObjectsTests: XCTestCase {
    private func profile(_ fields: String) throws -> Profile {
        try JSONDecoder().decode(Profile.self, from: Data("{\"id\":7\(fields)}".utf8))
    }

    func testBareIDsInProfilePreviewsDoNotFailTheProfile() throws {
        // What `profile/{id}` sent: «Expected to decode Dictionary but found number».
        let value = try profile("""
        ,"release_videos_preview":[12],"history":[1,2],"votes":[3],"friends_preview":[4,{"id":5}],
        "comments_preview":[6],"collections_preview":[8],"badges_preview":[9]
        """)
        XCTAssertEqual(value.releaseVideosPreview, [])
        XCTAssertEqual(value.history, [])
        XCTAssertEqual(value.friendsPreview?.map(\.id), [5])
    }

    func testAMissingOrNullPreviewStaysAbsent() throws {
        XCTAssertNil(try profile("").history)
        XCTAssertNil(try profile(",\"history\":null").history)
        let encoded = String(decoding: try JSONEncoder().encode(try profile("")), as: UTF8.self)
        XCTAssertFalse(encoded.contains("history"))
    }

    func testAnObjectOfTheWrongShapeStillFails() {
        XCTAssertThrowsError(try profile(",\"friends_preview\":[{\"login\":\"no id\"}]"))
    }
}
