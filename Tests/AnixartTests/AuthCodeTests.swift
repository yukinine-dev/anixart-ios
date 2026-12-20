import XCTest
import AnixartKit
@testable import Anixart

@MainActor
final class AuthCodeTests: XCTestCase {
    func testCodeKeepsOnlyAsManyDigitsAsItHas() {
        XCTAssertEqual(AuthView.codeDigits(" 12-3a4 567", length: 5), "12345")
        XCTAssertEqual(AuthView.codeDigits("1234567890", length: nil), "1234567890")
        XCTAssertEqual(AuthView.codeDigits("abc", length: 4), "")
    }

    func testBoxesAreUsedOnlyForALengthTheyCanShow() {
        XCTAssertEqual(AuthView.usableCodeLength(5), 5)
        XCTAssertNil(AuthView.usableCodeLength(nil))
        XCTAssertNil(AuthView.usableCodeLength(0))
        XCTAssertNil(AuthView.usableCodeLength(36))
    }

    func testCodeAnswersHaveWords() {
        XCTAssertEqual(AuthView.codeFailure(AnixartError.api(code: 7, path: "auth/verify")), "Неверный код.")
        XCTAssertEqual(AuthView.codeFailure(AnixartError.api(code: 8, path: "auth/verify")), "Код более не действителен.")
        XCTAssertNil(AuthView.codeFailure(AnixartError.api(code: 7, path: "auth/signUp")))
    }
}
