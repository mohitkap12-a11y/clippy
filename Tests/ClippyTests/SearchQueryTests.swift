import XCTest
@testable import Clippy

final class SearchQueryTests: XCTestCase {
    private func item(_ text: String, app: String?, date: Date) -> ClipItem {
        ClipItem(id: UUID(), date: date, kind: .text, title: text, detail: nil, plainText: text,
                 sourceBundleID: nil, sourceName: app, pinned: false, hash: text, entries: [],
                 byteCount: 0, hasThumbnail: false)
    }

    func testParsing() {
        XCTAssertEqual(SearchQuery(parsing: "invoice app:Safari today"),
                       SearchQuery(text: "invoice", app: "Safari", period: .today))
        XCTAssertEqual(SearchQuery(parsing: #"app:"Google Chrome" draft notes"#),
                       SearchQuery(text: "draft notes", app: "Google Chrome"))
        XCTAssertEqual(SearchQuery(parsing: "WEEK"), SearchQuery(period: .week))
        XCTAssertEqual(SearchQuery(parsing: "app:"), SearchQuery())
        XCTAssertTrue(SearchQuery(parsing: "   ").isEmpty)
    }

    func testMatching() {
        let cal = Calendar.current
        let now = cal.date(from: DateComponents(year: 2027, month: 5, day: 10, hour: 15))!
        let today = item("Invoice 2041", app: "Safari", date: now.addingTimeInterval(-3600))
        let yesterday = item("Notes", app: "Notes", date: now.addingTimeInterval(-86_400))
        let old = item("Old invoice", app: "Mail", date: now.addingTimeInterval(-20 * 86_400))

        func hits(_ q: String) -> [String] {
            [today, yesterday, old].filter { SearchQuery(parsing: q).matches($0, now: now) }.map(\.title)
        }
        XCTAssertEqual(hits("invoice"), ["Invoice 2041", "Old invoice"])
        XCTAssertEqual(hits("invoice today"), ["Invoice 2041"])
        XCTAssertEqual(hits("yesterday"), ["Notes"])
        XCTAssertEqual(hits("week"), ["Invoice 2041", "Notes"])
        XCTAssertEqual(hits("month"), ["Invoice 2041", "Notes", "Old invoice"])
        XCTAssertEqual(hits("app:safari"), ["Invoice 2041"])
        XCTAssertEqual(hits("app:mail invoice"), ["Old invoice"])
        XCTAssertEqual(hits("app:Xcode"), [])
    }

    func testSettingFilters() {
        XCTAssertEqual(SearchQuery.setting(app: "Google Chrome", in: "notes app:Mail"), #"app:"Google Chrome" notes "#)
        XCTAssertEqual(SearchQuery.setting(app: nil, in: #"app:"Google Chrome" notes"#), "notes ")
        XCTAssertEqual(SearchQuery.setting(period: .today, in: "notes week"), "notes today ")
        XCTAssertEqual(SearchQuery.setting(period: nil, in: "today"), "")
    }

    func testRecognizedTextIsSearchable() {
        var shot = item("Image", app: nil, date: Date())
        XCTAssertFalse(shot.matches(query: "receipt"))
        shot.recognizedText = "Coffee receipt total 4.50"
        XCTAssertTrue(shot.matches(query: "receipt"))
        XCTAssertTrue(shot.hasRecognizedText)
    }

    func testSizes() {
        XCTAssertEqual(UISize.allCases.map(\.title), ["Default", "Large", "Largest"])
        XCTAssertEqual(UISize.standard.scale, 1)
        XCTAssertLessThan(UISize.large.scale, UISize.largest.scale)
        XCTAssertEqual(px(10), 10 * UIScale.factor)
    }
}
