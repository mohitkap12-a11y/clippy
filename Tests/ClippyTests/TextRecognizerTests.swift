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
