import XCTest
import AVFoundation
@testable import MoonAction

/// The recorded SFX ship in the app bundle and decode as 44.1 kHz mono.
final class SoundAssetTests: XCTestCase {
    func testRecordedEffectsAreBundledAndDecode() throws {
        let bundle = Bundle(for: Sound.self)
        for name in ["hit", "heavy", "thud", "crack", "slap", "blast", "zap", "boom", "explode", "beam", "charge",
                     "ultimate", "ko", "card", "ui", "whoosh"] {
            let url = try XCTUnwrap(bundle.url(forResource: "sfx_\(name)_0", withExtension: "wav"), "sfx_\(name)_0.wav bundled")
            let file = try AVAudioFile(forReading: url)
            XCTAssertEqual(file.processingFormat.sampleRate, 44_100)
            XCTAssertEqual(file.processingFormat.channelCount, 1)
            XCTAssertGreaterThan(file.length, 1000, "\(name) has audio")
        }
    }
}
