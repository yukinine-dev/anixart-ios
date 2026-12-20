import XCTest
@testable import AnixartKit

final class TelegramOAuthTests: XCTestCase {
    /// The example of RFC 7636, appendix B.
    func testChallengeMatchesTheStandardExample() {
        XCTAssertEqual(TelegramOAuth.challenge(for: "dBjftJeZ4CVP-mB92K27uhbUJU1p1r_wW1gFWFOEjXk"),
                       "E9Melhoa2OwvFrEMTJguCHaoeK1t8URWbuGJSstw-cM")
    }

    func testVerifierIsFreshAndURLSafe() {
        let first = TelegramOAuth.makeVerifier()
        XCTAssertEqual(first.count, 43)
        XCTAssertNotEqual(first, TelegramOAuth.makeVerifier())
        XCTAssertNil(first.rangeOfCharacter(from: CharacterSet(charactersIn: "+/=")))
    }

    func testOnlyTheReturnAddressIsRead() throws {
        func parse(_ text: String) throws -> TelegramOAuth.Return? {
            TelegramOAuth.parseReturn(try XCTUnwrap(URL(string: text)))
        }
        XCTAssertEqual(try parse("https://app1593901251-login.tg.dev/tglogin?code=abc"), .code("abc"))
        XCTAssertEqual(try parse("https://app1593901251-login.tg.dev/tglogin?error=denied"), .failure("denied"))
        XCTAssertNil(try parse("https://oauth.telegram.org/auth?code=abc"))
        XCTAssertNil(try parse("http://app1593901251-login.tg.dev/tglogin?code=abc"))
    }

    func testTokenBodyIsEncodedAndAnswerRead() {
        let request = TelegramOAuth.tokenRequest(code: "a b&c", verifier: "v")
        let body = String(decoding: request.httpBody ?? Data(), as: UTF8.self)
        XCTAssertTrue(body.contains("code=a%20b%26c"))
        XCTAssertEqual(TelegramOAuth.idToken(from: Data("{\"id_token\":\"t\"}".utf8)), "t")
        XCTAssertNil(TelegramOAuth.idToken(from: Data("{}".utf8)))
    }
}
