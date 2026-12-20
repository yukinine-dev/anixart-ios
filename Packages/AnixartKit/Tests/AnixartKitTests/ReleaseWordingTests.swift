import XCTest
@testable import AnixartKit

final class ReleaseWordingTests: XCTestCase {
    func testListCountsAreCutToTenthsOfThousands() {
        XCTAssertEqual(ReleaseWording.listCount(467), "467")
        XCTAssertEqual(ReleaseWording.listCount(7_597), "7,5 тыс.")
        XCTAssertEqual(ReleaseWording.listCount(2_000), "2 тыс.")
        XCTAssertEqual(ReleaseWording.listCount(16_999), "16 тыс.")
        XCTAssertEqual(ReleaseWording.listCount(1_250_000), "1,2 млн")
    }

    func testAirDateReadsInMoscow() {
        XCTAssertEqual(ReleaseWording.airDate(1_799_442_000), "9 янв. 2027 г.")
        XCTAssertNil(ReleaseWording.airDate(0))
        XCTAssertNil(ReleaseWording.airDate(nil))
    }
}
