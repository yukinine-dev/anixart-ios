import XCTest
@testable import AnixartKit

final class InterestingDecodingTests: XCTestCase {
    /// A banner as `discover/interesting` sends it.
    func testBannerCarriesItsFilmAndHiddenFlag() throws {
        let json = #"{"id":1,"title":"T","image":"https://example.com/a.webp","image_animation":"https://example.com/a.mp4","is_hidden":true,"type":1,"action":"5"}"#
        let banner = try JSONDecoder().decode(Interesting.self, from: Data(json.utf8))
        XCTAssertEqual(banner.imageAnimation, "https://example.com/a.mp4")
        XCTAssertEqual(banner.isHidden, true)
    }
}
