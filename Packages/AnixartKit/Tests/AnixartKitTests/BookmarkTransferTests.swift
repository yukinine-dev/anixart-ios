import XCTest
@testable import AnixartKit

final class BookmarkTransferTests: XCTestCase {
    private func release(_ json: String) throws -> Release {
        try JSONDecoder().decode(Release.self, from: Data(json.utf8))
    }

    func testTableHasAHeaderAndQuotedNames() throws {
        let item = try release(#"{"id":1,"title_ru":"Имя \"в кавычках\"","is_favorite":true,"profile_list_status":2}"#)
        let text = BookmarkTransfer.file([item], format: .table, extra: [.originalTitle, .status, .vote])
        XCTAssertEqual(text, "#,Русское название,Оригинальное название,Добавлено в избранное,Статус просмотра,Моя оценка\n"
                       + "1,\"Имя \"\"в кавычках\"\"\",Не указано,Добавлено,В планах,Не оценено\n")
    }

    func testTextDocumentHasNoHeader() throws {
        let item = try release(#"{"id":1,"title_alt":"A\nB","your_vote":5}"#)
        let text = BookmarkTransfer.file([item], format: .text, extra: [.alternativeTitles, .vote])
        XCTAssertEqual(text, "1 / Не указано русское название / \"A, B\" / 5 из 5\n")
    }

    func testShikimoriListsAreSorted() throws {
        let json = #"[{"target_id":2,"status":"planned"},{"target_id":1,"status":"planned"},{"target_id":3,"status":"on_hold"},{"target_id":4,"status":"rewatching"}]"#
        let request = try XCTUnwrap(BookmarkTransfer.shikimori(Data(json.utf8)))
        XCTAssertEqual(request.plans, [1, 2])
        XCTAssertEqual(request.holdOn, [3])
        XCTAssertEqual(request.count, 3)
    }

    func testOtherFilesAreRefused() {
        XCTAssertNil(BookmarkTransfer.shikimori(Data("{}".utf8)))
        XCTAssertNil(BookmarkTransfer.shikimori(Data("[]".utf8)))
        XCTAssertNil(BookmarkTransfer.shikimori(Data(#"[{"status":"planned"}]"#.utf8)))
    }
}
