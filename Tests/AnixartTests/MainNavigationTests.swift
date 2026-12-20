import XCTest
@testable import Anixart

final class MainNavigationTests: XCTestCase {
    func testMainSectionsMatchVersion11Order() {
        XCTAssertEqual(MainNavigationTab.allCases, [.home, .discover, .bookmarks, .feed])
    }

    func testDragSelectsEverySectionAcrossMenu() {
        XCTAssertEqual(MainNavigationTab.at(horizontalFraction: 0.1), .home)
        XCTAssertEqual(MainNavigationTab.at(horizontalFraction: 0.3), .discover)
        XCTAssertEqual(MainNavigationTab.at(horizontalFraction: 0.6), .bookmarks)
        XCTAssertEqual(MainNavigationTab.at(horizontalFraction: 0.9), .feed)
    }

    func testDraggingBeyondMenuKeepsEdgeSection() {
        XCTAssertEqual(MainNavigationTab.at(horizontalFraction: -1), .home)
        XCTAssertEqual(MainNavigationTab.at(horizontalFraction: 1), .feed)
        XCTAssertEqual(MainNavigationTab.at(horizontalFraction: 100), .feed)
    }

    func testInvalidCoordinatesHaveSafeFallback() {
        XCTAssertEqual(MainNavigationTab.at(horizontalFraction: .nan), .home)
        XCTAssertEqual(MainNavigationTab.at(horizontalFraction: .infinity), .home)
    }
}
