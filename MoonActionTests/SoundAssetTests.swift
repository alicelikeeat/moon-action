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

    /// Every fighter's own lines, the shared recorded efforts and the announcer ship and decode.
    func testVoiceLinesAreBundled() throws {
        let bundle = Bundle(for: Sound.self)
        func check(_ name: String) throws {
            let url = try XCTUnwrap(bundle.url(forResource: name, withExtension: "wav"), "\(name).wav bundled")
            let file = try AVAudioFile(forReading: url)
            XCTAssertEqual(file.processingFormat.sampleRate, 44_100, name)
            XCTAssertEqual(file.processingFormat.channelCount, 1, name)
            XCTAssertGreaterThan(file.length, 1000, name)
        }
        for t in 0..<3 {
            for w in ["attack1", "attack2", "attack3", "damaged1", "damaged2", "damaged3", "jump1", "jump2", "jump3", "healed2"] {
                try check("vo_\(t)_\(w)")
            }
        }
        for id in ["kross", "sephi", "kai", "nova", "lan", "sera", "nyx", "rook", "orion", "ivy"] {
            for line in ["intro", "tag", "vanish", "power", "special", "ult", "rush", "finish", "finish2", "ko", "win"] {
                try check("vo_\(id)_\(line)")
            }
        }
        for w in ["go", "final_round", "you_win", "you_lose", "its_a_tie", "power_up"] { try check("vo_ann_\(w)") }
        for e in ["elFire", "elThunder", "elVoid", "elWind", "elIce", "elStar"] { try check("sfx_\(e)_0") }
    }
}
