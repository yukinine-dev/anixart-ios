import XCTest
@testable import AnixartKit

final class DiagnosticsTests: XCTestCase {
    func testTokensPasswordsAndAddressesNeverStayInALine() {
        let line = "GET https://api.example/profile/1?token=abc123def&page=2 login=nick password=p%40ss "
            + "{\"hash\": \"zzz\", \"code\": 2} mail a.b@c-d.ru id 0123456789abcdef0123456789abcdef "
            + "Authorization Bearer qwe.rty jwt eyJhbGci.eyJzdWIi.c2lnbg"
        let clean = DiagnosticRedactor.clean(line)
        for secret in ["abc123def", "login=nick", "p%40ss", "zzz", "a.b@c-d.ru",
                       "0123456789abcdef0123456789abcdef", "qwe.rty", "eyJhbGci"] {
            XCTAssertFalse(clean.contains(secret), "left in: \(secret)")
        }
        XCTAssertTrue(clean.contains("page=2"))
        XCTAssertTrue(clean.contains("\"code\": 2"))
    }

    func testClassNamesAndGeometrySurvive() {
        let line = "_TtGC7SwiftUI14_UIHostingViewVS_7AnyView_ frame=(0.0, 0.0, 390.0, 844.0) alpha=1.0"
        XCTAssertEqual(DiagnosticRedactor.clean(line), line)
    }

    func testALoginIsDescribedWithoutBeingRepeated() {
        let described = DiagnosticRedactor.describeIdentifier(" Nick\u{200B}ник ")
        XCTAssertEqual(described, "looks like nickname, edge spaces: yes, invisible characters: yes, "
                       + "non-latin letters: mixed with latin")
        XCTAssertFalse(described.contains("Nick"))
    }

    func testOnlyTheChosenSecondsGoIntoAReport() {
        let log = DiagnosticLog(capacity: 100)
        let now = Date(timeIntervalSince1970: 1_000_000)
        log.add(.app, "old", at: now.addingTimeInterval(-61))
        log.add(.app, "recent", at: now.addingTimeInterval(-14))
        XCTAssertEqual(log.events(last: 15, now: now).map(\.text), ["recent"])
        XCTAssertEqual(log.events(last: 120, now: now).map(\.text), ["old", "recent"])
        XCTAssertEqual(log.events(last: nil, now: now).count, 2)
    }

    func testTheLogKeepsOnlyTheNewestLines() {
        let log = DiagnosticLog(capacity: 4)
        for index in 0..<20 { log.add(.app, "line \(index)") }
        XCTAssertEqual(log.events(last: nil).map(\.text), ["line 16", "line 17", "line 18", "line 19"])
    }

    func testAReportCleansSectionsThatSkippedTheLog() {
        let report = DiagnosticReport.compose(
            header: [("Version", "1")],
            sections: [.init("System log", ["url ?token=SECRETVALUE"]), .init("Crashes", [])])
        XCTAssertFalse(report.contains("SECRETVALUE"))
        XCTAssertTrue(report.contains("=== Crashes (0) ===\n(empty)"))
    }
}
