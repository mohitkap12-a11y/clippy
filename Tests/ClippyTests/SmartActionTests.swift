import XCTest
@testable import Clippy

final class SmartActionTests: XCTestCase {
    private func kinds(_ text: String) -> [SmartAction.Kind] { SmartActions.actions(in: text).map(\.kind) }

    func testPhoneNumber() {
        let actions = SmartActions.actions(in: "Call me on +1 (415) 555-0132 tomorrow")
        XCTAssertTrue(actions.contains { $0.kind == .call && $0.url?.absoluteString == "tel:+14155550132" })
        XCTAssertTrue(actions.contains { $0.kind == .faceTime })
        XCTAssertTrue(actions.contains { $0.kind == .message })
    }

    func testAddressOpensMaps() {
        let actions = SmartActions.actions(in: "1 Infinite Loop, Cupertino, CA 95014")
        let maps = actions.first { $0.kind == .maps }
        XCTAssertNotNil(maps)
        XCTAssertEqual(maps?.url?.scheme, "maps")
    }

    func testEmail() {
        let action = SmartActions.actions(in: "write to ann@example.com").first { $0.kind == .email }
        XCTAssertEqual(action?.url?.absoluteString, "mailto:ann@example.com")
    }

    func testDateMakesAnEvent() throws {
        let action = try XCTUnwrap(SmartActions.actions(in: "Team lunch on March 3, 2027 at 1:30 PM").first { $0.kind == .calendar })
        let event = try XCTUnwrap(action.event)
        XCTAssertFalse(event.allDay)
        XCTAssertTrue(event.title.hasPrefix("Team lunch"), event.title)
        let parts = Calendar.current.dateComponents([.year, .month, .day, .hour, .minute], from: event.start)
        XCTAssertEqual([parts.year, parts.month, parts.day, parts.hour, parts.minute], [2027, 3, 3, 13, 30])
    }

    func testIcsFile() {
        let start = Date(timeIntervalSince1970: 1_800_000_000)
        let ics = CalendarEvent.ics(title: "Lunch, team", start: start, duration: 1800, allDay: false, now: start)
        XCTAssertTrue(ics.contains("BEGIN:VEVENT"))
        XCTAssertTrue(ics.contains("SUMMARY:Lunch\\, team"))
        XCTAssertTrue(ics.contains("DTSTART:20270115T080000Z"))
        XCTAssertTrue(ics.contains("DTEND:20270115T083000Z"))
        let allDay = CalendarEvent.ics(title: "Trip", start: start, duration: 0, allDay: true)
        XCTAssertTrue(allDay.contains("DTSTART;VALUE=DATE:"))
    }

    func testTrackingNumbers() {
        XCTAssertEqual(SmartActions.trackingAction("1Z999AA10123456784")?.title, "Track UPS Package")
        XCTAssertEqual(SmartActions.trackingAction("9400 1000 0000 0000 0000 00")?.title, "Track USPS Package")
        XCTAssertNil(SmartActions.trackingAction("hello"))
    }

    func testPlainTextHasNoActions() {
        XCTAssertTrue(kinds("just some words").isEmpty)
        XCTAssertTrue(kinds("").isEmpty)
    }

    func testOnlyTextItemsGetActions() {
        let link = ClipItem(id: UUID(), date: Date(), kind: .link, title: "x", detail: nil,
                            plainText: "https://example.com", sourceBundleID: nil, sourceName: nil,
                            pinned: false, hash: "h", entries: [], byteCount: 0, hasThumbnail: false)
        XCTAssertTrue(SmartActions.actions(for: link).isEmpty)
    }
}
