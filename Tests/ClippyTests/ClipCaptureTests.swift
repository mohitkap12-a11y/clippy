import AppKit
import XCTest
@testable import Clippy

final class ClipCaptureTests: ClippyTestCase {
    func testEmptyPasteboardCapturesNothing() {
        pasteboard.clearContents()
        XCTAssertNil(ClipCapture.capture(pasteboard, ignoreConfidential: true))
    }

    func testPlainText() throws {
        let clip = try captureText("Meeting moved to 3:30")
        XCTAssertEqual(clip.kind, .text)
        XCTAssertEqual(clip.title, "Meeting moved to 3:30")
        XCTAssertEqual(clip.plainText, "Meeting moved to 3:30")
        XCTAssertEqual(clip.detail, "21 characters")
    }

    func testTitleIsTrimmedButPlainTextIsKept() throws {
        let clip = try captureText("\n  hello  \n")
        XCTAssertEqual(clip.title, "hello")
        XCTAssertEqual(clip.plainText, "\n  hello  \n")
    }

    func testLink() throws {
        let clip = try captureText("https://developer.apple.com/design/")
        XCTAssertEqual(clip.kind, .link)
        XCTAssertEqual(clip.detail, "developer.apple.com")
    }

    func testTextWithURLAndSpacesIsNotALink() throws {
        let clip = try captureText("see https://example.com for details")
        XCTAssertEqual(clip.kind, .text)
    }

    func testHexColours() throws {
        XCTAssertEqual(try captureText("#F25C54").kind, .color)
        XCTAssertEqual(try captureText("#abc").kind, .color)
        XCTAssertEqual(try captureText("ff00aa").kind, .color)
    }

    func testDigitsAloneAreNotAColour() throws {
        XCTAssertEqual(try captureText("123456").kind, .text)
    }

    func testRichText() throws {
        let attributed = NSAttributedString(string: "Bold title", attributes: [.font: NSFont.boldSystemFont(ofSize: 14)])
        let rtf = try attributed.data(
            from: NSRange(location: 0, length: attributed.length),
            documentAttributes: [.documentType: NSAttributedString.DocumentType.rtf]
        )
        pasteboard.clearContents()
        let item = NSPasteboardItem()
        item.setData(rtf, forType: .rtf)
        item.setString("Bold title", forType: .string)
        pasteboard.writeObjects([item])

        let clip = try XCTUnwrap(ClipCapture.capture(pasteboard, ignoreConfidential: true))
        XCTAssertEqual(clip.kind, .richText)
        XCTAssertEqual(clip.title, "Bold title")
        let types = clip.entries.flatMap { $0.map(\.0) }
        XCTAssertTrue(types.contains(NSPasteboard.PasteboardType.rtf.rawValue))
        XCTAssertTrue(types.contains(NSPasteboard.PasteboardType.string.rawValue))
    }

    func testImage() throws {
        pasteboard.clearContents()
        pasteboard.setData(pngData(width: 40, height: 20), forType: .png)
        let clip = try XCTUnwrap(ClipCapture.capture(pasteboard, ignoreConfidential: true))
        XCTAssertEqual(clip.kind, .image)
        XCTAssertEqual(clip.detail, "40 × 20")
        XCTAssertNotNil(clip.thumbnail)
    }

    func testFiles() throws {
        let a = tempDir.appendingPathComponent("report.pdf")
        let b = tempDir.appendingPathComponent("notes.txt")
        try Data("x".utf8).write(to: a)
        try Data("y".utf8).write(to: b)
        pasteboard.clearContents()
        pasteboard.writeObjects([a as NSURL, b as NSURL])

        let clip = try XCTUnwrap(ClipCapture.capture(pasteboard, ignoreConfidential: true))
        XCTAssertEqual(clip.kind, .file)
        XCTAssertEqual(clip.title, "2 files")
        XCTAssertEqual(clip.detail, "report.pdf, notes.txt")
        XCTAssertEqual(clip.childTitles, ["report.pdf", "notes.txt"])
        XCTAssertEqual(clip.childThumbnails.count, 2)
        XCTAssertEqual(clip.plainText, [a.path, b.path].joined(separator: "\n"))
        XCTAssertEqual(clip.entries.count, 2)
        XCTAssertNotNil(clip.thumbnail)
    }

    func testSingleFileIsNotAGroup() throws {
        let a = tempDir.appendingPathComponent("solo.txt")
        try Data("x".utf8).write(to: a)
        pasteboard.clearContents()
        pasteboard.writeObjects([a as NSURL])
        let clip = try XCTUnwrap(ClipCapture.capture(pasteboard, ignoreConfidential: true))
        XCTAssertEqual(clip.title, "solo.txt")
        XCTAssertTrue(clip.childTitles.isEmpty)
    }

    func testSeveralImageFilesAreCalledImages() throws {
        let urls = try (1...3).map { i -> URL in
            let url = tempDir.appendingPathComponent("shot\(i).png")
            try pngData(width: 10, height: 10).write(to: url)
            return url
        }
        pasteboard.clearContents()
        pasteboard.writeObjects(urls.map { $0 as NSURL })
        let clip = try XCTUnwrap(ClipCapture.capture(pasteboard, ignoreConfidential: true))
        XCTAssertEqual(clip.title, "3 images")
        XCTAssertEqual(clip.childTitles, ["shot1.png", "shot2.png", "shot3.png"])
    }

    func testSeveralImagesCopiedTogetherBecomeAGroup() throws {
        pasteboard.clearContents()
        let items: [NSPasteboardItem] = [(30, 20), (40, 10), (8, 8), (12, 6)].map { w, h in
            let item = NSPasteboardItem()
            item.setData(pngData(width: w, height: h), forType: .png)
            return item
        }
        pasteboard.writeObjects(items)

        let clip = try XCTUnwrap(ClipCapture.capture(pasteboard, ignoreConfidential: true))
        XCTAssertEqual(clip.kind, .image)
        XCTAssertEqual(clip.title, "4 images")
        XCTAssertEqual(clip.entries.count, 4)
        XCTAssertEqual(clip.childTitles.first, "Image 1 · 30 × 20")
        XCTAssertEqual(clip.childTitles.last, "Image 4 · 12 × 6")
        XCTAssertEqual(clip.childThumbnails.compactMap { $0 }.count, 4)
    }

    func testConfidentialCopiesAreSkippedOnlyWhenAsked() throws {
        pasteboard.clearContents()
        let item = NSPasteboardItem()
        item.setString("hunter2", forType: .string)
        item.setString("", forType: NSPasteboard.PasteboardType("org.nspasteboard.ConcealedType"))
        pasteboard.writeObjects([item])

        XCTAssertNil(ClipCapture.capture(pasteboard, ignoreConfidential: true))
        XCTAssertNotNil(ClipCapture.capture(pasteboard, ignoreConfidential: false))
    }

    func testSameTextGivesSameHash() throws {
        let first = try captureText("same")
        let second = try captureText("same")
        let other = try captureText("different")
        XCTAssertEqual(first.hash, second.hash)
        XCTAssertNotEqual(first.hash, other.hash)
    }

    func testUnknownTypeIsKeptAsOther() throws {
        pasteboard.clearContents()
        let type = NSPasteboard.PasteboardType("com.example.custom")
        pasteboard.setData(Data([1, 2, 3]), forType: type)
        let clip = try XCTUnwrap(ClipCapture.capture(pasteboard, ignoreConfidential: true))
        XCTAssertEqual(clip.kind, .other)
        XCTAssertEqual(clip.title, "com.example.custom")
        XCTAssertEqual(clip.byteCount, 3)
    }
}
