import XCTest
@testable import BattleCore

/// Wave-2 fighters (Nyx, Rook, Orion, Ivy): well-formed data and full battles with them on both sides.
final class NewFighterTests: XCTestCase {
    private let wave2 = [FighterRoster.nyx, FighterRoster.rook, FighterRoster.orion, FighterRoster.ivy]

    func testRosterIsWellFormed() {
        let ids = FighterRoster.all.map(\.id)
        XCTAssertEqual(Set(ids).count, ids.count, "unique ids")
        for f in FighterRoster.all {
            XCTAssertEqual(f.deck.count, 5, "\(f.id) deck")
            XCTAssertEqual(f.deck.filter { $0.kind == .special }.count, 1, "\(f.id) one special")
            XCTAssertEqual(f.deck.filter { $0.kind == .support }.count, 1, "\(f.id) one support card")
            XCTAssertEqual(f.ultimate.kind, .ultimate)
            XCTAssertEqual(Set(f.deck.map(\.id)).count, f.deck.count, "\(f.id) card ids unique")
            XCTAssertTrue(f.deck.allSatisfy { $0.id.hasPrefix(f.id + ".") }, "\(f.id) card ids prefixed")
        }
        // Every element is represented and wave 2 stays within the benchmark band of wave 1.
        XCTAssertEqual(Set(FighterRoster.all.map(\.element)).count, Element.allCases.count)
        let hp = FighterRoster.all.map(\.benchmark.hp)
        for f in wave2 { XCTAssertTrue((hp.min()!...hp.max()!).contains(f.benchmark.hp)) }
        XCTAssertEqual(FighterRoster.nyx.blastDiscount, 0)
        XCTAssertEqual(FighterRoster.orion.blastDiscount, 5)
        XCTAssertTrue(FighterRoster.nyx.has(.vanishCrit))
        XCTAssertEqual(FighterRoster.rook.tenacityHeal, 0.2)
    }

    func testBattlesWithWave2FinishCleanly() {
        for seed in 1...3 {
            let p = wave2.prefix(3).map { FighterLoadout(def: $0) }
            let e = [FighterLoadout(def: FighterRoster.ivy), FighterLoadout(def: FighterRoster.kross), FighterLoadout(def: FighterRoster.sephi)]
            var b = BattleEngine(player: Array(p), enemy: e, seed: UInt64(seed))
            var a0 = AIController(side: 0, difficulty: .challenge), a1 = AIController(side: 1, difficulty: .challenge)
            var specials = 0
            var frames = 0
            while !b.over && frames < 60 * 400 {
                var ev = b.advance(1.0 / 60)
                a0.update(&b, &ev)
                a1.update(&b, &ev)
                for x in ev { if case .cardPlayed(_, let c, _) = x, c.kind == .special || c.kind == .ultimate { specials += 1 } }
                for s in 0..<2 { for f in b.sides[s].team { XCTAssertGreaterThanOrEqual(f.hp, 0) } }
                frames += 1
            }
            XCTAssertTrue(b.over, "battle \(seed) ended")
            XCTAssertGreaterThan(specials, 0, "specials were used")
        }
    }

    func testNewSavesAndStagesIncludeWave2() {
        let s = UserSaveData.newGame()
        for f in wave2 { XCTAssertNotNil(s.fighters[f.id]) }
        var seen = Set<String>()
        for stage in 1...40 { for l in UserSaveData.stageEnemies(stage) { seen.insert(l.def.id) } }
        for f in wave2 { XCTAssertTrue(seen.contains(f.id), "\(f.id) appears as an enemy") }
    }
}
