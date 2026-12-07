import XCTest
@testable import AnixartKit

final class ObjectReferencesTests: XCTestCase {
    private func comments(_ json: String) throws -> [ProfileComment] {
        struct Page: Decodable { let content: [ProfileComment] }
        return try JSONDecoder().decode(Page.self, from: ObjectReferences.resolved(Data(json.utf8))).content
    }

    func testANumberStandsForTheReleaseWrittenEarlier() throws {
        let value = try comments("""
        {"content":[{"id":1,"release":{"@id":23,"id":8939,"title_ru":"Первое"}},{"id":2,"release":23}]}
        """)
        XCTAssertEqual(value[1].release?.id, 8939)
        XCTAssertEqual(value[1].release?.value?.titleRu, "Первое")
    }

    func testEachKindHasItsOwnNumbers() throws {
        let value = try comments("""
        {"content":[{"id":1,"release":{"@id":1,"id":10,"title_ru":"Релиз"}},
        {"id":2,"collection":{"@id":1,"id":20,"title":"Коллекция","favorites_count":0}},
        {"id":3,"collection":1},{"id":4,"release":1}]}
        """)
        XCTAssertEqual(value[2].collection?.id, 20)
        XCTAssertEqual(value[3].release?.id, 10)
    }

    func testADataWithoutSuchNumbersIsLeftAsItCame() {
        let data = Data("{\"content\":[{\"id\":1,\"release\":{\"@id\":1,\"id\":10,\"title_ru\":\"Релиз\"}}]}".utf8)
        XCTAssertEqual(ObjectReferences.resolved(data), data)
    }
}
