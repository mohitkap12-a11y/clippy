import AppKit
import XCTest
@testable import Clippy

/// A throwaway HistoryStore in a temp folder, plus a private pasteboard,
/// so tests never touch the real clipboard or the user's history.
class ClippyTestCase: XCTestCase {
    var tempDir: URL!
    var pasteboard: NSPasteboard!

    override func setUpWithError() throws {
        tempDir = FileManager.default.temporaryDirectory
            .appendingPathComponent("ClippyTests-\(UUID().uuidString)", isDirectory: true)
        try FileManager.default.createDirectory(at: tempDir, withIntermediateDirectories: true)
        pasteboard = NSPasteboard.withUniqueName()
    }

    override func tearDownWithError() throws {
        pasteboard.releaseGlobally()
        try? FileManager.default.removeItem(at: tempDir)
    }

    func makeStore(maxItems: Int = 1000, retentionDays: Int = 0) -> HistoryStore {
        let store = HistoryStore(baseURL: tempDir)
        store.limits = { (maxItems, retentionDays) }
        return store
    }

    /// Puts a string on the private pasteboard and captures it.
    /// The pasteboard server now and then answers empty under parallel
    /// tests, so this tries a few times before failing.
    func captureText(_ text: String) throws -> CapturedClip {
        for _ in 0..<3 {
            pasteboard.clearContents()
            pasteboard.setString(text, forType: .string)
            if let clip = ClipCapture.capture(pasteboard, ignoreConfidential: true) { return clip }
            Thread.sleep(forTimeInterval: 0.05)
        }
        return try XCTUnwrap(ClipCapture.capture(pasteboard, ignoreConfidential: true))
    }

    func pngData(width: Int, height: Int) -> Data {
        let rep = NSBitmapImageRep(
            bitmapDataPlanes: nil, pixelsWide: width, pixelsHigh: height,
            bitsPerSample: 8, samplesPerPixel: 4, hasAlpha: true, isPlanar: false,
            colorSpaceName: .deviceRGB, bytesPerRow: 0, bitsPerPixel: 0
        )!
        NSGraphicsContext.saveGraphicsState()
        NSGraphicsContext.current = NSGraphicsContext(bitmapImageRep: rep)
        NSColor.systemOrange.setFill()
        NSRect(x: 0, y: 0, width: width, height: height).fill()
        NSGraphicsContext.restoreGraphicsState()
        return rep.representation(using: .png, properties: [:])!
    }
}
