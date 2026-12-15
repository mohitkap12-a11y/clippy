import AppKit
import XCTest
@testable import Clippy

final class CopySoundTests: XCTestCase {
    func testFiveSoundsAreShortQuietAndClickFree() {
        XCTAssertEqual(CopySound.allCases.count, 5)
        for sound in CopySound.allCases {
            let s = sound.samples()
            let seconds = Double(s.count) / CopySound.sampleRate
            XCTAssertGreaterThan(seconds, 0.1, sound.rawValue)
            XCTAssertLessThanOrEqual(seconds, 0.5, sound.rawValue)
            let peak = s.map { abs($0) }.max() ?? 0
            XCTAssertEqual(peak, 0.6, accuracy: 0.001, sound.rawValue)
            // Starts and ends at silence, so there is no click.
            XCTAssertLessThan(abs(s.first!), 0.01, sound.rawValue)
            XCTAssertLessThan(abs(s.last!), 0.01, sound.rawValue)
        }
    }

    func testWavHeader() {
        let wav = CopySound.pop.wavData()
        XCTAssertEqual(String(data: wav.prefix(4), encoding: .ascii), "RIFF")
        XCTAssertEqual(String(data: wav[8..<16], encoding: .ascii), "WAVEfmt ")
        XCTAssertEqual(wav.count, 44 + CopySound.pop.samples().count * 2)
        XCTAssertNotNil(NSSound(data: wav))
    }

    func testDefaults() {
        Prefs.registerDefaults()
        XCTAssertTrue(UserDefaults.standard.object(forKey: PrefKey.copySoundEnabled) as? Bool ?? false)
        XCTAssertEqual(CopySound(rawValue: "nope") ?? .marimba, .marimba)
    }
}
