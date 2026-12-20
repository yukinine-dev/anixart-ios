import XCTest
@testable import AnixartKit

final class StreamQualityPickTests: XCTestCase {
    private let variants = [360, 1080, 720].map {
        StreamVariant(url: URL(string: "https://example.com/\($0).m3u8")!, height: $0)
    }

    func testSettingsChooseTheExpectedHeight() {
        func height(_ wanted: Int) -> Int? { StreamQualityPick.pick(variants, wanted: wanted)?.height }
        XCTAssertEqual(height(StreamQualityPick.highest), 1080)
        XCTAssertEqual(height(StreamQualityPick.lowest), 360)
        XCTAssertEqual(height(720), 720)
        XCTAssertEqual(height(480), 360)
        XCTAssertEqual(height(2160), 1080)
        XCTAssertEqual(height(StreamQualityPick.ask), 1080)
        XCTAssertNil(StreamQualityPick.pick([], wanted: 720))
    }
}
