import XCTest
@testable import Clippy

final class TransformTests: XCTestCase {
    private func t(_ transform: TextTransform, _ text: String) -> String? { transform.apply(text) }

    func testCase() {
        XCTAssertEqual(t(.uppercase, "Hello world"), "HELLO WORLD")
        XCTAssertEqual(t(.lowercase, "Hello World"), "hello world")
        XCTAssertEqual(t(.titleCase, "the lord of the rings"), "The Lord of the Rings")
        XCTAssertEqual(t(.titleCase, "using an iPhone with macOS"), "Using an iPhone With macOS")
        XCTAssertEqual(t(.sentenceCase, "HELLO THERE. how ARE you? i am fine"), "Hello there. How are you? I am fine")
    }

    func testCleanUp() {
        XCTAssertEqual(t(.trimWhitespace, "  hi there  \n  next   \n\n"), "hi there\n  next")
        XCTAssertEqual(t(.joinLines, "one\n  two\n\nthree"), "one two three")
        XCTAssertEqual(t(.removeExtraBlankLines, "\n\na\n\n\n\nb\n  \nc\n\n"), "a\n\nb\n\nc")
    }

    func testJSON() {
        XCTAssertEqual(t(.prettyJSON, #"{"b":1,"a":[1,2]}"#), "{\n  \"a\" : [\n    1,\n    2\n  ],\n  \"b\" : 1\n}")
        XCTAssertEqual(t(.compactJSON, "{\n  \"a\" : \"x/y\"\n}"), #"{"a":"x/y"}"#)
        XCTAssertNil(t(.prettyJSON, "not json"))
        XCTAssertNil(t(.prettyJSON, "42"))
    }

    func testEncoding() {
        XCTAssertEqual(t(.urlEncode, "a b&c=d/é"), "a%20b%26c%3Dd%2F%C3%A9")
        XCTAssertEqual(t(.urlDecode, "a%20b+c%26"), "a b c&")
        XCTAssertEqual(t(.base64Encode, "Clippy"), "Q2xpcHB5")
        XCTAssertEqual(t(.base64Decode, "Q2xpcHB5"), "Clippy")
        XCTAssertEqual(t(.base64Decode, "Q2xpcHB5\n"), "Clippy")
        XCTAssertNil(t(.base64Decode, "not base64!"))
    }

    func testIdentifiers() {
        XCTAssertEqual(t(.camelCase, "Hello big World"), "helloBigWorld")
        XCTAssertEqual(t(.camelCase, "user_id-value"), "userIdValue")
        XCTAssertEqual(t(.snakeCase, "someValueHere"), "some_value_here")
        XCTAssertEqual(t(.snakeCase, "Hello big World"), "hello_big_world")
        XCTAssertEqual(TextTransform.words("parseHTML2Value"), ["parse", "HTML2", "Value"])
    }

    func testExtract() {
        let text = "Mail me at Ann@Example.com or ann@example.com, see https://example.com/a and www.apple.com."
        XCTAssertEqual(t(.extractEmails, text), "Ann@Example.com")
        let links = t(.extractLinks, text)?.components(separatedBy: "\n")
        XCTAssertEqual(links?.first, "https://example.com/a")
        XCTAssertTrue(links?.contains("www.apple.com") ?? false)
        XCTAssertFalse(links?.contains { $0.contains("@") } ?? true)
        XCTAssertNil(t(.extractLinks, "no links here"))
    }

    func testCounts() {
        let c = TextTransform.counts("Hello there,\nworld!")
        XCTAssertEqual(c, TextTransform.Counts(words: 3, characters: 19, lines: 2))
        XCTAssertEqual(TextTransform.counts("one").summary, "1 word · 3 characters · 1 line")
    }

    func testEveryTransformHasACategoryAndTitle() {
        let grouped = TextTransform.Category.allCases.flatMap(\.transforms)
        XCTAssertEqual(Set(grouped), Set(TextTransform.allCases))
        XCTAssertTrue(TextTransform.allCases.allSatisfy { !$0.title.isEmpty })
    }

    func testOnlyTextLikeItemsTransform() {
        func item(_ kind: ClipKind, _ text: String?) -> ClipItem {
            ClipItem(id: UUID(), date: Date(), kind: kind, title: "x", detail: nil, plainText: text,
                     sourceBundleID: nil, sourceName: nil, pinned: false, hash: "h", entries: [],
                     byteCount: 0, hasThumbnail: false)
        }
        XCTAssertEqual(item(.text, "hi").transformableText, "hi")
        XCTAssertEqual(item(.link, "https://a.b").transformableText, "https://a.b")
        XCTAssertNil(item(.file, "/tmp/a.txt").transformableText)
        XCTAssertNil(item(.image, nil).transformableText)
    }
}
