import AppKit
import XCTest
@testable import Clippy

final class TextRecognizerTests: XCTestCase {
    func testReadsTextInAnImage() throws {
        let size = NSSize(width: 900, height: 220)
        let rep = NSBitmapImageRep(
            bitmapDataPlanes: nil, pixelsWide: Int(size.width), pixelsHigh: Int(size.height),
            bitsPerSample: 8, samplesPerPixel: 4, hasAlpha: true, isPlanar: false,
            colorSpaceName: .deviceRGB, bytesPerRow: 0, bitsPerPixel: 0
        )!
        NSGraphicsContext.saveGraphicsState()
        NSGraphicsContext.current = NSGraphicsContext(bitmapImageRep: rep)
        NSColor.white.setFill()
        NSRect(origin: .zero, size: size).fill()
        ("Invoice Clippy 2041" as NSString).draw(at: NSPoint(x: 40, y: 70), withAttributes: [
            .font: NSFont.systemFont(ofSize: 72, weight: .bold), .foregroundColor: NSColor.black,
        ])
        NSGraphicsContext.restoreGraphicsState()
        let image = try XCTUnwrap(rep.cgImage)

        guard let text = TextRecognizer.recognize(image) else {
            throw XCTSkip("Text recognition isn't available on this machine")
        }
        XCTAssertTrue(text.localizedCaseInsensitiveContains("Clippy"), text)
        XCTAssertTrue(text.contains("2041"), text)
    }
}
