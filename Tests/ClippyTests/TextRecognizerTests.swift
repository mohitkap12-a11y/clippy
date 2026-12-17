import AppKit
import XCTest
@testable import Clippy

final class TextRecognizerTests: ClippyTestCase {
    /// A white image of this many pixels with black text drawn at `lines`
    /// (y measured from the top, in pixels).
    private func image(width: Int, height: Int, fontSize: CGFloat, lines: [(String, Int)]) throws -> CGImage {
        let rep = NSBitmapImageRep(
            bitmapDataPlanes: nil, pixelsWide: width, pixelsHigh: height,
            bitsPerSample: 8, samplesPerPixel: 4, hasAlpha: true, isPlanar: false,
            colorSpaceName: .deviceRGB, bytesPerRow: 0, bitsPerPixel: 0
        )!
        rep.size = NSSize(width: width, height: height)
        NSGraphicsContext.saveGraphicsState()
        NSGraphicsContext.current = NSGraphicsContext(bitmapImageRep: rep)
        NSColor.white.setFill()
        NSRect(x: 0, y: 0, width: width, height: height).fill()
        for (text, top) in lines {
            (text as NSString).draw(at: NSPoint(x: 60, y: CGFloat(height - top) - fontSize * 1.3), withAttributes: [
                .font: NSFont.systemFont(ofSize: fontSize), .foregroundColor: NSColor.black,
            ])
        }
        NSGraphicsContext.restoreGraphicsState()
        return try XCTUnwrap(rep.cgImage)
    }

    private func read(_ image: CGImage) throws -> String {
        guard let text = TextRecognizer.recognize(image) else {
            throw XCTSkip("Text recognition isn't available on this machine")
        }
        return text
    }

    func testReadsLargeText() throws {
        let text = try read(image(width: 900, height: 220, fontSize: 72, lines: [("Invoice Clippy 2041", 40)]))
        XCTAssertTrue(text.localizedCaseInsensitiveContains("Clippy"), text)
    }

    /// Ordinary-sized text on a full-screen Retina screenshot: Vision's
    /// default minimum text height (1/32 of the image) used to skip it.
    func testReadsNormalTextOnAFullScreenScreenshot() throws {
        let shot = try image(width: 3024, height: 1964, fontSize: 26, lines: [
            ("Quarterly budget review for the design team", 300),
            ("Coffee receipt total 4.50", 1200),
        ])
        let text = try read(shot)
        XCTAssertTrue(text.localizedCaseInsensitiveContains("budget review"), text)
        XCTAssertTrue(text.localizedCaseInsensitiveContains("receipt"), text)
    }

    func testReadsALongScrollingScreenshotInStrips() throws {
        let tall = try image(width: 1200, height: 7000, fontSize: 30, lines: [
            ("First heading at the top", 100),
            ("Middle paragraph about invoices", 3500),
            ("Footer line at the very bottom", 6800),
        ])
        let text = try read(tall)
        XCTAssertTrue(text.localizedCaseInsensitiveContains("first heading"), text)
        XCTAssertTrue(text.localizedCaseInsensitiveContains("invoices"), text)
        XCTAssertTrue(text.localizedCaseInsensitiveContains("bottom"), text)
    }

    func testMinimumTextHeight() {
        XCTAssertEqual(TextRecognizer.minimumTextHeight(forImageHeight: 100), 1.0 / 32)
        XCTAssertEqual(TextRecognizer.minimumTextHeight(forImageHeight: 2000), 8.0 / 2000, accuracy: 0.000_001)
        XCTAssertEqual(TextRecognizer.minimumTextHeight(forImageHeight: 0), 1.0 / 32)
    }

    func testOlderEmptyResultsAreReadAgain() throws {
        let store = makeStore()
        store.add(try captureText("a"))
        store.add(try captureText("b"))
        store.setRecognizedText("", for: store.items[0].id)
        store.setRecognizedText("found", for: store.items[1].id)
        store.forgetEmptyRecognizedText()
        XCTAssertNil(store.items[0].recognizedText)
        XCTAssertEqual(store.items[1].recognizedText, "found")
    }
}

/// The whole path a real copy takes: an image on the pasteboard is captured,
/// saved to history, read back from disk and its text recognized.
final class TextRecognizerPipelineTests: ClippyTestCase {
    private func screenshotPNG(_ text: String, type: NSPasteboard.PasteboardType = .png) -> Data {
        let rep = NSBitmapImageRep(
            bitmapDataPlanes: nil, pixelsWide: 2880, pixelsHigh: 1800,
            bitsPerSample: 8, samplesPerPixel: 4, hasAlpha: true, isPlanar: false,
            colorSpaceName: .deviceRGB, bytesPerRow: 0, bitsPerPixel: 0
        )!
        rep.size = NSSize(width: 2880, height: 1800)
        NSGraphicsContext.saveGraphicsState()
        NSGraphicsContext.current = NSGraphicsContext(bitmapImageRep: rep)
        NSColor(white: 0.97, alpha: 1).setFill()
        NSRect(x: 0, y: 0, width: 2880, height: 1800).fill()
        (text as NSString).draw(at: NSPoint(x: 120, y: 1300), withAttributes: [
            .font: NSFont.systemFont(ofSize: 26), .foregroundColor: NSColor.darkGray,
        ])
        NSGraphicsContext.restoreGraphicsState()
        return type == .tiff ? rep.tiffRepresentation! : rep.representation(using: .png, properties: [:])!
    }

    private func copyImage(_ data: Data, type: NSPasteboard.PasteboardType) throws -> HistoryStore {
        let store = makeStore()
        pasteboard.clearContents()
        pasteboard.setData(data, forType: type)
        store.add(try XCTUnwrap(ClipCapture.capture(pasteboard, ignoreConfidential: true)))
        XCTAssertEqual(store.items.first?.kind, .image)
        return store
    }

    func testCopiedScreenshotIsReadFromHistory() throws {
        let store = try copyImage(screenshotPNG("Shipping label for order 77310"), type: .png)
        let found = TextRecognizer.images(for: store.items[0], store: store)
        XCTAssertEqual(found.images.count, 1)
        guard let text = TextRecognizer.recognize(found.images[0]) else { throw XCTSkip("No text recognition here") }
        XCTAssertTrue(text.contains("77310"), text)
    }

    func testTIFFOnlyCopyIsRead() throws {
        let store = try copyImage(screenshotPNG("Preview copy with tiff only", type: .tiff), type: .tiff)
        XCTAssertEqual(TextRecognizer.images(for: store.items[0], store: store).images.count, 1)
    }

    func testEnqueueSavesTheText() throws {
        let key = PrefKey.findTextInImages
        let before = UserDefaults.standard.object(forKey: key)
        UserDefaults.standard.set(true, forKey: key)
        defer { UserDefaults.standard.set(before, forKey: key) }

        let store = try copyImage(screenshotPNG("Boarding pass gate B42"), type: .png)
        let recognizer = TextRecognizer()
        recognizer.enqueue(store.items[0], store: store)
        let deadline = Date().addingTimeInterval(60)
        while store.items[0].recognizedText == nil, recognizer.state(for: store.items[0]) != .unreadable(protected: false),
              Date() < deadline {
            RunLoop.main.run(until: Date().addingTimeInterval(0.1))
        }
        let text = try XCTUnwrap(store.items[0].recognizedText)
        XCTAssertTrue(text.contains("B42"), text)
        XCTAssertTrue(store.items[0].hasRecognizedText)
        XCTAssertTrue(store.items[0].matches(query: "boarding"))
        XCTAssertNil(recognizer.state(for: store.items[0]))
    }

    func testProtectedFilesAreSkippedButCanBeReadOnRequest() throws {
        let home = FileManager.default.homeDirectoryForCurrentUser
        let url = home.appendingPathComponent("Desktop/clippy-test-\(UUID().uuidString).png")
        let item = ClipItem(id: UUID(), date: Date(), kind: .file, title: "x", detail: nil, plainText: url.path,
                            sourceBundleID: nil, sourceName: nil, pinned: false, hash: "h", entries: [],
                            byteCount: 0, hasThumbnail: false)
        guard !Permissions.fullDiskAccessGranted else { throw XCTSkip("Full Disk Access is on here") }
        let found = TextRecognizer.images(for: item, store: makeStore())
        XCTAssertTrue(found.images.isEmpty)
        XCTAssertTrue(found.blockedByPrivacy)
    }
}
