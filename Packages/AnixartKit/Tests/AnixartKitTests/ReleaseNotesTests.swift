import XCTest
@testable import AnixartKit

final class ReleaseNotesTests: XCTestCase {
    func testSectionsKeepTheirPointsAndFixesGoLast() {
        let notes = "Preview.\r\n\r\n## Что нового\r\n\r\n### Исправления\r\n- a\r\n\r\n### Релиз\r\n- b\r\n- c\r\n"
        XCTAssertEqual(ReleaseNotes.sections(of: notes), [
            .init(title: "Релиз", items: ["b", "c"]),
            .init(title: "Исправления", items: ["a"])
        ])
    }

    func testAFlatListIsOneUntitledSection() {
        XCTAssertEqual(ReleaseNotes.sections(of: "## Что нового\n- a\n- b"), [.init(title: "", items: ["a", "b"])])
    }

    func testNotesWithoutTheHeadingHaveNothing() {
        XCTAssertTrue(ReleaseNotes.sections(of: "- a").isEmpty)
    }
}
