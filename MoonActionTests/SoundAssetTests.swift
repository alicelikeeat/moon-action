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

    /// Every voice line the game speaks ships for all three voices, plus the announcer.
    func testVoiceLinesAreBundled() throws {
        let bundle = Bundle(for: Sound.self)
        let fighter = ["attack1", "attack2", "attack3", "damaged1", "damaged2", "damaged3", "jump1", "jump2", "jump3",
                       "healed2", "fire", "hellstorm", "ice", "blizzard", "hex", "cyclone", "curse", "corruption",
                       "wind", "tornado", "aqua", "burn", "freeze", "twister"]
        for t in 0..<3 {
            for w in fighter {
                let url = try XCTUnwrap(bundle.url(forResource: "vo_\(t)_\(w)", withExtension: "wav"), "vo_\(t)_\(w).wav")
                let file = try AVAudioFile(forReading: url)
                XCTAssertEqual(file.processingFormat.sampleRate, 44_100)
                XCTAssertEqual(file.processingFormat.channelCount, 1)
            }
        }
        for w in ["ready", "go", "final_round", "you_win", "you_lose", "its_a_tie", "power_up"] {
            XCTAssertNotNil(bundle.url(forResource: "vo_ann_\(w)", withExtension: "wav"), "vo_ann_\(w).wav")
        }
    }
}
