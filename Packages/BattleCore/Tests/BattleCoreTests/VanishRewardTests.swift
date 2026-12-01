import XCTest
@testable import BattleCore

/// Successful vanishes pay off (Ki / HP / counter gauge; perfect: stagger + refund), a full counter gauge turns the
/// vanish into a counter-attack, and the AI plays a mind-game after its own vanish instead of an instant card.
final class VanishRewardTests: XCTestCase {
    private let strike = ArtsCard(id: "t.s", en: "S", zh: "S", kind: .strike, power: 1, hits: 3)

    private func engine(seed: UInt64 = 5) -> BattleEngine {
        var b = BattleEngine(player: [FighterRoster.kai, FighterRoster.sera, FighterRoster.lan],
                             enemy: [FighterRoster.lan, FighterRoster.sephi, FighterRoster.kross], seed: seed)
        b.sides[0].ki = 50
        b.sides[1].ki = 100
        b.timerPaused = true
        return b
    }

    /// Enemy strike card on its way; advance until the impact is `lead` seconds out.
    private func incoming(_ b: inout BattleEngine, lead: Double) {
        b.setHand(side: 1, slot: 0, card: strike)
        XCTAssertTrue(b.apply(.play(0), side: 1))
        while (b.incomingThreat(on: 0) ?? 1) > lead { b.advance(1.0 / 60) }
    }

    func testNormalVanishGivesKiHpAndACounterPip() {
        var b = engine()
        b.sides[0].current.hp = b.sides[0].current.maxHP * 0.5
        incoming(&b, lead: 0.3)
        let ki = b.sides[0].ki, hp = b.sides[0].current.hp
        var ev: [BattleEvent] = []
        XCTAssertTrue(b.apply(.sidestep(1), side: 0, events: &ev))
        XCTAssertTrue(ev.contains(.vanished(side: 0)))
        XCTAssertFalse(ev.contains(.perfectVanish(side: 0)))
        let f = CombatFeelConfig.standard
        XCTAssertEqual(b.sides[0].ki, ki + f.vanishKi, accuracy: 1e-9)
        XCTAssertEqual(b.sides[0].current.hp, hp + b.sides[0].current.maxHP * f.vanishHeal, accuracy: 1e-6)
        XCTAssertEqual(b.sides[0].current.counterGauge, 1)
        XCTAssertNotEqual(b.sides[1].current.phase, .stunned, "a normal vanish doesn't stagger the attacker")
    }

    func testPerfectVanishStaggersRefundsAndGivesTwoPips() {
        var b = engine()
        incoming(&b, lead: 0.1)
        let ki = b.sides[0].ki
        var ev: [BattleEvent] = []
        XCTAssertTrue(b.apply(.sidestep(1), side: 0, events: &ev))
        XCTAssertTrue(ev.contains(.perfectVanish(side: 0)))
        let f = CombatFeelConfig.standard
        XCTAssertEqual(b.sides[0].ki, ki + f.perfectVanishKi, accuracy: 1e-9)
        XCTAssertEqual(b.sides[0].current.vanish, f.perfectVanishRefund, accuracy: 1e-9, "100 spent, 25 refunded")
        XCTAssertEqual(b.sides[0].current.counterGauge, 2)
        XCTAssertEqual(b.sides[1].current.phase, .stunned, "attacker reels")
        XCTAssertEqual(b.sides[1].current.hitstun, .light)
    }

    func testFullCounterGaugeTurnsTheVanishIntoACounterAttack() {
        var b = engine()
        b.sides[0].current.counterGauge = 2
        incoming(&b, lead: 0.3)
        var ev: [BattleEvent] = []
        XCTAssertTrue(b.apply(.sidestep(-1), side: 0, events: &ev))
        XCTAssertTrue(ev.contains(.vanishCounter(side: 0)))
        let counterHit = ev.compactMap { if case .hit(let h) = $0, h.attacker == 0 { return h } else { return nil } }.first
        XCTAssertNotNil(counterHit)
        XCTAssertEqual(counterHit?.heavy, true)
        XCTAssertEqual(b.sides[0].current.counterGauge, 0, "spent")
        XCTAssertEqual(b.sides[1].current.phase, .stunned)
        XCTAssertLessThan(b.sides[1].current.hp, b.sides[1].current.maxHP)
    }

    func testAIDoesNotFireAnInstantCardAfterItsOwnVanish() {
        var checked = 0
        for seed in 1...40 where checked < 3 {
            var b = engine(seed: UInt64(seed))
            b.sides[1].ki = 100
            var ai = AIController(side: 1, difficulty: .challenge)
            b.setHand(side: 0, slot: 0, card: strike)
            b.sides[0].ki = 100
            XCTAssertTrue(b.apply(.play(0), side: 0))
            var vanishedAt: Double?
            for _ in 0..<(60 * 2) {
                var ev = b.advance(1.0 / 60)
                ai.update(&b, &ev)
                if ev.contains(.vanished(side: 1)) { vanishedAt = b.time }
                if let t = vanishedAt {
                    let card = ev.contains { if case .cardPlayed(1, _, _) = $0 { return true } else { return false } }
                    if card { XCTAssertGreaterThanOrEqual(b.time - t, 0.1 - 1e-9, "no instant card after a vanish (seed \(seed))") }
                }
            }
            if vanishedAt != nil { checked += 1 }
        }
        XCTAssertGreaterThan(checked, 0, "the challenge AI vanished in at least one seed")
    }
}
