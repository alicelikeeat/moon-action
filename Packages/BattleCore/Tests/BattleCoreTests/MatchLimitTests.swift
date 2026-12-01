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

    func testUltimateChargesStartAtOneAndGrowWithTeammateKOs() {
        var b = engine()
        XCTAssertTrue(b.sides[0].team.allSatisfy { $0.ultCharges == 1 }, "everyone starts with one")
        for i in b.sides[0].team.indices { b.sides[0].team[i].tenacityUsed = true }   // no survive-at-1-HP
        var ev = b.damage(1e12, to: 0)
        XCTAssertTrue(ev.contains(.ultimateGranted(side: 0)))
        let alive = b.sides[0].team.filter { !$0.isKO }
        XCTAssertEqual(alive.count, 2)
        XCTAssertTrue(alive.allSatisfy { $0.ultCharges == 2 }, "both survivors gain one")
        ev = b.damage(1e12, to: 0)
        let last = b.sides[0].team.filter { !$0.isKO }
        XCTAssertEqual(last.count, 1)
        XCTAssertEqual(last.first?.ultCharges, 3, "the last fighter reaches three")
    }

    func testUltimateButtonSpendsAChargeAfterTheUnlock() {
        var b = engine()
        b.sides[0].ki = 100
        XCTAssertFalse(b.ultimateReady(side: 0), "locked until the fighter's ability unlock time")
        b.timer = 1                                   // late in the match (timer paused)
        XCTAssertTrue(b.ultimateReady(side: 0))
        var ev: [BattleEvent] = []
        XCTAssertTrue(b.apply(.ultimate, side: 0, events: &ev))
        XCTAssertTrue(ev.contains { if case .cardPlayed(0, let c, _) = $0 { return c.kind == .ultimate } else { return false } })
        XCTAssertEqual(b.sides[0].current.ultCharges, 0)
        for _ in 0..<(60 * 4) { _ = b.advance(1.0 / 60); b.sides[1].current.hp = b.sides[1].current.maxHP }
        b.sides[0].ki = 100
        XCTAssertFalse(b.apply(.ultimate, side: 0), "no charge left")
    }

    func testSpecialsAndUltimatesCannotBeVanished() {
        var b = engine()
        b.timer = 1
        b.moveGap(to: 2.2, over: 0.01)
        for _ in 0..<5 { _ = b.advance(1.0 / 60) }
        b.sides[1].ki = 100
        XCTAssertTrue(b.apply(.ultimate, side: 1))
        while (b.incomingThreat(on: 0) ?? 9) > 0.3 { _ = b.advance(1.0 / 60) }
        XCTAssertTrue(b.undodgeableThreat(on: 0))
        var ev: [BattleEvent] = []
        _ = b.apply(.sidestep(1), side: 0, events: &ev)
        XCTAssertFalse(ev.contains(.vanished(side: 0)), "no vanish against an ultimate")
        let hp = b.sides[0].current.hp
        for _ in 0..<(60 * 2) { _ = b.advance(1.0 / 60) }
        XCTAssertLessThan(b.sides[0].current.hp, hp, "the ultimate lands")
    }

    func testRisingRushCanBeDodgedButLocksVanishFor3s() {
        var b = engine()
        b.sides[1].orbs = Tune.rushOrbs
        XCTAssertTrue(b.apply(.risingRush, side: 1))
        var ev: [BattleEvent] = []
        XCTAssertTrue(b.apply(.sidestep(-1), side: 0, events: &ev), "vanish out of the rush")
        XCTAssertTrue(ev.contains { if case .rushDodged(0, _) = $0 { return true } else { return false } })
        var later: [BattleEvent] = []
        for _ in 0..<60 { later += b.advance(1.0 / 60) }
        XCTAssertTrue(later.contains(.rushMissed(side: 1)))
        XCTAssertGreaterThan(b.sides[0].current.vanishLockUntil - b.time, 1.5, "no vanish for ~3 s")
        b.sides[0].current.vanish = Tune.vanishMax
        XCTAssertGreaterThan(b.sides[0].current.vanishLockUntil, b.time)
    }

    func testUltimateCountScalingFollowsWhoIsAlive() {
        var b = engine()
        for i in b.sides[0].team.indices { b.sides[0].team[i].tenacityUsed = true }
        // 3 alive: the 4th ultimate of the match onwards is halved.
        XCTAssertEqual(b.ultimateScale(side: 0, ordinal: 3), 1)
        XCTAssertEqual(b.ultimateScale(side: 0, ordinal: 4), 0.5)
        // A teammate falls: back to normal damage until the 7th.
        _ = b.damage(1e12, to: 0)
        XCTAssertEqual(b.ultimateScale(side: 0, ordinal: 5), 1, "after a KO ultimates hit normally again")
        XCTAssertEqual(b.ultimateScale(side: 0, ordinal: 6), 1)
        XCTAssertEqual(b.ultimateScale(side: 0, ordinal: 7), 0.5)
        // Last fighter standing: never halved.
        _ = b.damage(1e12, to: 0)
        XCTAssertEqual(b.ultimateScale(side: 0, ordinal: 12), 1)
    }

    func testHandUltimateDoesNotSpendAChargeButCounts() {
        var b = engine()
        b.sides[0].ki = 100
        b.setHand(side: 0, slot: 0, card: b.sides[0].current.def.ultimate)
        var ev: [BattleEvent] = []
        XCTAssertTrue(b.apply(.play(0), side: 0, events: &ev))
        XCTAssertEqual(b.sides[0].current.ultCharges, 1, "the main ability's ultimate is extra")
        XCTAssertEqual(b.sides[0].ultimatesUsed, 1)
        XCTAssertTrue(ev.contains(.ultimateCount(side: 0, ordinal: 1, scale: 1)))
    }

    func testSpecialsCannotKO() {
        var b = engine()
        b.sides[0].ki = 100
        b.moveGap(to: 2.2, over: 0.01)
        let sp = b.sides[0].current.def.deck.first { $0.kind == .special }!
        b.setHand(side: 0, slot: 0, card: sp)
        b.sides[1].current.hp = 50
        XCTAssertTrue(b.apply(.play(0), side: 0))
        for _ in 0..<(60 * 3) { _ = b.advance(1.0 / 60) }
        XCTAssertEqual(b.sides[1].current.hp, 1, accuracy: 1e-9, "a special leaves the target at 1 HP")
        XCTAssertFalse(b.sides[1].current.isKO)
    }

    func testUltimatesTakeComboCompensation() {
        func ultDamage(comboCards: Int, comboHits: Int) -> Double {
            var b = engine()
            b.sides[0].ki = 100
            if comboCards > 0 {
                b.stun(side: 1, until: b.time + 4)
                b.sides[0].comboCards = comboCards
                b.sides[0].comboHits = comboHits
            }
            b.setHand(side: 0, slot: 0, card: b.sides[0].current.def.ultimate)
            var ev: [BattleEvent] = []
            XCTAssertTrue(b.apply(.play(0), side: 0, events: &ev))
            for _ in 0..<(60 * 3) { ev += b.advance(1.0 / 60) }
            return ev.compactMap { if case .hit(let h) = $0, h.attacker == 0, h.kind == .ultimate { return h.damage } else { return nil } }
                .reduce(0, +)
        }
        let fresh = ultDamage(comboCards: 0, comboHits: 0)
        let late = ultDamage(comboCards: 6, comboHits: 40)
        XCTAssertGreaterThan(fresh, 0)
        XCTAssertLessThan(late / fresh, 0.2, "ultimates are combo-scaled too (7th card 50 % × 30+ hits 30 %)")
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
