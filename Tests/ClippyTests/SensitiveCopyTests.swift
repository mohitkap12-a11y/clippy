import XCTest
@testable import Clippy

final class SensitiveCopyTests: ClippyTestCase {
    func testOneTimeCodes() {
        XCTAssertEqual(SensitiveCopy.detect("482913"), .oneTimeCode)
        XCTAssertEqual(SensitiveCopy.detect(" 482 913\n"), .oneTimeCode)
        XCTAssertEqual(SensitiveCopy.detect("482-913"), .oneTimeCode)
        XCTAssertEqual(SensitiveCopy.detect("12345678"), .oneTimeCode)
        // Short numbers only count when copied from Messages or Mail.
        XCTAssertNil(SensitiveCopy.detect("2024"))
        XCTAssertNil(SensitiveCopy.detect("4829"))
        XCTAssertEqual(SensitiveCopy.detect("4829", sourceBundleID: "com.apple.MobileSMS"), .oneTimeCode)
        XCTAssertNil(SensitiveCopy.detect("123456789"))
        XCTAssertNil(SensitiveCopy.detect("Your code is 482913"))
    }

    func testCardNumbers() {
        XCTAssertEqual(SensitiveCopy.detect("4111 1111 1111 1111"), .cardNumber)
        XCTAssertEqual(SensitiveCopy.detect("5500-0000-0000-0004"), .cardNumber)
        XCTAssertNil(SensitiveCopy.detect("4111 1111 1111 1112")) // fails Luhn
        XCTAssertNil(SensitiveCopy.detect("1234 5678 901"))
    }

    func testSecretKeys() {
        XCTAssertEqual(SensitiveCopy.detect("sk-proj-abcdefghijklmnopqrstuvwxyz012345"), .secretKey)
        XCTAssertEqual(SensitiveCopy.detect("sk_live_51HabcdefghijklmnopQRST"), .secretKey)
        XCTAssertEqual(SensitiveCopy.detect("ghp_" + String(repeating: "a1B2", count: 9)), .secretKey)
        XCTAssertEqual(SensitiveCopy.detect("AKIAIOSFODNN7EXAMPLE"), .secretKey)
        XCTAssertEqual(SensitiveCopy.detect("eyJhbGciOiJIUzI1NiJ9.eyJzdWIiOiIxMjM0NTY3ODkwIn0.dozjgNryP4J3jVmNHl0w5N_XgL0n3I9PlFUP0THsR8U"), .secretKey)
        XCTAssertEqual(SensitiveCopy.detect("-----BEGIN OPENSSH PRIVATE KEY-----\nabc\n-----END OPENSSH PRIVATE KEY-----"), .secretKey)
        XCTAssertNil(SensitiveCopy.detect("sk-short"))
        XCTAssertNil(SensitiveCopy.detect("hello world"))
        XCTAssertNil(SensitiveCopy.detect("https://example.com/sk-abcdefghijklmnopqrstuvwxyz"))
    }

    func testSensitiveCopiesExpireUnlessKept() throws {
        let store = makeStore()
        store.sensitiveLifetime = { 300 }
        let now = Date()
        store.add(try captureText("482913"), now: now)
        store.add(try captureText("just text"), now: now)
        let code = try XCTUnwrap(store.items.first { $0.title == "482913" })
        XCTAssertEqual(code.expiresAt, now.addingTimeInterval(300))
        XCTAssertNil(store.items.first { $0.title == "just text" }?.expiresAt)

        store.removeExpired(now: now.addingTimeInterval(299))
        XCTAssertEqual(store.items.count, 2)
        store.removeExpired(now: now.addingTimeInterval(301))
        XCTAssertEqual(store.items.map(\.title), ["just text"])
    }

    func testPinningKeepsASensitiveCopy() throws {
        let store = makeStore()
        store.sensitiveLifetime = { 60 }
        let now = Date()
        store.add(try captureText("4111 1111 1111 1111"), now: now)
        store.togglePin(store.items[0])
        XCTAssertNil(store.items[0].expiresAt)
        store.togglePin(store.items[0])
        store.removeExpired(now: now.addingTimeInterval(600))
        XCTAssertEqual(store.items.count, 1)
    }

    func testTurnedOffNothingExpires() throws {
        let store = makeStore()
        store.sensitiveLifetime = { nil }
        store.add(try captureText("482913"))
        XCTAssertNil(store.items[0].expiresAt)

        store.sensitiveLifetime = { 60 }
        store.add(try captureText("771204"))
        store.cancelExpiries()
        store.removeExpired(now: Date().addingTimeInterval(600))
        XCTAssertEqual(store.items.count, 2)
    }
}
