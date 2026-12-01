import XCTest
@testable import BattleCore

/// A knockback nobody chains into ends the combo with a knockdown: the fighter lies on the ground (invulnerable, no
/// actions) for `getUpTime`, then gets up. A card chained inside the 0.5 s window keeps the combo going instead.
final class KnockdownTests: XCTestCase {
    private let strike = ArtsCard(id: "t.s", en: "S", zh: "S", kind: .strike, power: 1, hits: 3)

    private func engine() -> BattleEngine {
        var b = BattleEngine(player: [FighterRoster.kai, FighterRoster.sera, FighterRoster.lan],
                             enemy: [FighterRoster.lan, FighterRoster.sephi, FighterRoster.kross], seed: 9)
        b.sides[0].ki = 100
        b.sides[1].ki = 100
        b.timerPaused = true
        b.moveGap(to: 1.6, over: 0.01)
        return b
    }

    private func run(_ e: inout BattleEngine, _ seconds: Double) -> [BattleEvent] {
        var out: [BattleEvent] = []
        var t = 0.0
        while t < seconds - 1e-9 { out += e.advance(1.0 / 60); t += 1.0 / 60 }
        return out
    }

    func testUnchainedKnockbackBecomesAKnockdownThenGetUp() {
        var b = engine()
        _ = run(&b, 0.05)
        b.setHand(side: 0, slot: 0, card: strike)
        XCTAssertTrue(b.apply(.play(0), side: 0))
        let last = b.sides[0].current.action!.lastHitTime
        while b.time < last + 1.0 / 60 { _ = b.advance(1.0 / 60) }
        XCTAssertEqual(b.sides[1].current.hitstun, .heavy)
        var ev = run(&b, 0.52)
        XCTAssertTrue(ev.contains(.knockedDown(side: 1)))
        XCTAssertTrue(ev.contains { if case .comboEnded(0, _) = $0 { return true } else { return false } }, "combo over")
        XCTAssertEqual(b.sides[1].current.hitstun, .down)
        XCTAssertFalse(b.sides[1].current.canAct, "can't act while down")
        XCTAssertFalse(b.isOpen(1), "no follow-up on a downed fighter")
        XCTAssertGreaterThan(b.sides[1].current.invulnUntil, b.time, "invulnerable on the ground")
        ev = run(&b, CombatFeelConfig.standard.getUpTime + 0.05)
        XCTAssertTrue(ev.contains(.recovered(side: 1)))
        XCTAssertEqual(b.sides[1].current.phase, .idle)
    }

    func testChainedCardKeepsTheComboInsteadOfAKnockdown() {
        var b = engine()
        _ = run(&b, 0.05)
        b.setHand(side: 0, slot: 0, card: strike)
        b.setHand(side: 0, slot: 1, card: strike)
        XCTAssertTrue(b.apply(.play(0), side: 0))
        let last = b.sides[0].current.action!.lastHitTime
        while b.time < last + 0.2 { _ = b.advance(1.0 / 60) }
        var ev: [BattleEvent] = []
        XCTAssertTrue(b.apply(.play(1), side: 0, events: &ev))
        XCTAssertTrue(ev.contains(.cardPlayed(side: 0, card: strike, comboIndex: 2)))
        ev = run(&b, 0.5)
        XCTAssertFalse(ev.contains(.knockedDown(side: 1)), "chained: still in the combo")
    }
}
