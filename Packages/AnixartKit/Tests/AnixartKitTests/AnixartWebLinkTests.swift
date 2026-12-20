import XCTest
@testable import AnixartKit

final class AnixartWebLinkTests: XCTestCase {
    private func parse(_ text: String) throws -> AnixartWebLink? {
        AnixartWebLink.parse(try XCTUnwrap(URL(string: text)))
    }

    func testPagesWithAScreenAreRecognised() throws {
        XCTAssertEqual(try parse("https://anixart-app.com/release/20817"), .release(20817))
        XCTAssertEqual(try parse("http://www.anixart.tv/profile/5"), .profile(5))
        XCTAssertEqual(try parse("https://anixart-app.com/article/9/"), .article(9))
    }

    func testEverythingElseStaysAWebLink() throws {
        XCTAssertNil(try parse("https://anixart-app.com/rules/"))
        XCTAssertNil(try parse("https://example.com/release/1"))
        XCTAssertNil(try parse("https://anixart-app.com/release/abc"))
        XCTAssertNil(try parse("anixart://release/1"))
    }
}
