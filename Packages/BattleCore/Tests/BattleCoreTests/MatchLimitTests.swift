import XCTest
@testable import BattleCore

/// Per-match limits, the same for every character: 3 ultimates and 3 unique-gauge triggers per side.
final class MatchLimitTests: XCTestCase {
    private func engine() -> BattleEngine {
        var b = BattleEngine(player: [FighterRoster.sera, FighterRoster.kai, FighterRoster.lan],
                             enemy: [FighterRoster.lan, FighterRoster.sephi, FighterRoster.kross], seed: 4)
        b.timerPaused = true
        return b
    }

    func testEveryCharacterHasAGauge() {
        for d in FighterRoster.all {
            var b = BattleEngine(player: [d], enemy: [FighterRoster.kai], seed: 1)
            b.timerPaused = true
            XCTAssertNotNil(b.gaugeType(0), "\(d.id) has a unique gauge")
        }
    }

    func testAtMostThreeUltimatesPerMatch() {
        var b = engine()
        let ult = b.sides[0].current.def.ultimate
        var played = 0
        for _ in 0..<5 {
            b.sides[0].ki = 100
            b.setHand(side: 0, slot: 0, card: ult)
            // Wait until the fighter is free again.
            for _ in 0..<(60 * 6) where !b.sides[0].current.canAct {
                _ = b.advance(1.0 / 60)
                b.sides[1].current.hp = b.sides[1].current.maxHP
            }
            b.sides[1].current.hp = b.sides[1].current.maxHP
            if b.apply(.play(0), side: 0) { played += 1 }
            for _ in 0..<(60 * 5) {
                _ = b.advance(1.0 / 60)
                b.sides[1].current.hp = b.sides[1].current.maxHP     // keep the target alive
            }
        }
        XCTAssertEqual(played, 3)
        XCTAssertEqual(b.ultimatesLeft(side: 0), 0)
    }

    func testGaugeStopsAfterThreeTriggers() {
        var b = engine()
        b.sides[0].gaugeTriggersUsed = 3
        let before = b.sides[0].current.gauge
        var ev: [BattleEvent] = []
        b.addGauge(0, 100, &ev)
        XCTAssertEqual(b.sides[0].current.gauge, before, "no more filling once the 3 triggers are spent")
        XCTAssertFalse(ev.contains { if case .gaugeTriggered = $0 { return true } else { return false } })
        XCTAssertEqual(b.gaugeTriggersLeft(side: 0), 0)
    }
}
