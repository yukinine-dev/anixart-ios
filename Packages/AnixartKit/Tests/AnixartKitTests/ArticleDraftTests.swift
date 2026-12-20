import XCTest
@testable import AnixartKit

final class ArticleDraftTests: XCTestCase {
    func testBlankLinesSplitParagraphsAndSingleBreaksStay() {
        XCTAssertEqual(ArticleDraftPayload.paragraphs("a\nb\n\n  \nc"), ["a\nb", "c"])
        XCTAssertTrue(ArticleDraftPayload.paragraphs(" \n\n ").isEmpty)
    }

    func testTypedMarkupIsEscaped() {
        XCTAssertEqual(ArticleDraftPayload.html("<b>&\n"), "&lt;b&gt;&amp;<br>")
    }

    func testRequestMatchesTheServerShape() throws {
        let payload = try XCTUnwrap(ArticleDraftPayload.make(text: "Привет", time: 1, blockID: { "abcdefghij" }))
        let data = try JSONEncoder().encode(ArticleCreateRequest(payload: payload, isSigned: false))
        let object = try XCTUnwrap(JSONSerialization.jsonObject(with: data) as? [String: Any])
        XCTAssertEqual(object["is_signed"] as? Bool, false)
        let body = try XCTUnwrap(object["payload"] as? [String: Any])
        XCTAssertEqual(body["block_count"] as? Int, 1)
        XCTAssertEqual(body["version"] as? String, "2.26.5")
        let block = try XCTUnwrap((body["blocks"] as? [[String: Any]])?.first)
        XCTAssertEqual(block["type"] as? String, "paragraph")
        XCTAssertEqual(block["name"] as? String, "paragraph")
        XCTAssertEqual((block["data"] as? [String: Any])?["text_length"] as? Int, 6)
    }
}
