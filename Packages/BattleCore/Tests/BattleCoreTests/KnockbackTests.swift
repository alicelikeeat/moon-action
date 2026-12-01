import XCTest
@testable import BattleCore

/// Dragon Ball-style spacing: a card's finisher blows the defender away (fast launch, sliding stop) and the next
/// strike card dashes back in to chase.
final class KnockbackTests: XCTestCase {
    private let strike = ArtsCard(id: "t.s", en: "S", zh: "S", kind: .strike, power: 1, hits: 3)

    private func engine() -> BattleEngine {
        var b = BattleEngine(player: [FighterRoster.kai, FighterRoster.sera, FighterRoster.lan],
                             enemy: [FighterRoster.lan, FighterRoster.sephi, FighterRoster.kross])
        b.sides[0].ki = 100
        b.sides[1].ki = 100
        b.rng = SplitMix64(seed: 7)
        return b
    }

    private func run(_ e: inout BattleEngine, _ seconds: Double) -> [BattleEvent] {
        var out: [BattleEvent] = []
        var t = 0.0
        while t < seconds - 1e-9 { out += e.advance(1.0 / 60); t += 1.0 / 60 }
        return out
    }

    func testEaseOutLaunchesFast() {
        var a = engine(), b = engine()
        a.moveGap(to: 2.2, over: 0.01)
        b.moveGap(to: 2.2, over: 0.01)
        _ = run(&a, 0.05)
        _ = run(&b, 0.05)
        a.moveGap(to: 6.5, over: 0.4, easeOut: true)
        b.moveGap(to: 6.5, over: 0.4)
        _ = run(&a, 0.1)
        _ = run(&b, 0.1)
        XCTAssertGreaterThan(a.gap, b.gap, "knockback covers more ground early than a smooth move")
        XCTAssertGreaterThan(a.gap, 2.2 + (6.5 - 2.2) * 0.5, "over half the knockback in the first quarter")
        _ = run(&a, 0.4)
        XCTAssertEqual(a.gap, 6.5, accuracy: 0.01)
    }

    func testFinisherBlowsAwayThenNextStrikeDashesIn() {
        var b = engine()
        b.moveGap(to: 2.2, over: 0.01)
        _ = run(&b, 0.05)
        b.setHand(side: 0, slot: 0, card: strike)
        XCTAssertTrue(b.apply(.play(0), side: 0))
        let ev = run(&b, 0.9)
        XCTAssertTrue(ev.contains { if case .hit(let h) = $0 { return h.heavy && h.attacker == 0 } else { return false } })
        XCTAssertGreaterThanOrEqual(b.zone, .mid, "the finisher knocks the defender out of close range")
        // Chase: the next strike card dashes back in.
        b.setHand(side: 0, slot: 1, card: strike)
        var played: [BattleEvent] = []
        XCTAssertTrue(b.apply(.play(1), side: 0, events: &played))
        XCTAssertTrue(played.contains { if case .dash(let s, _) = $0 { return s == 0 } else { return false } },
                      "playing a strike from mid range dashes in")
        _ = run(&b, 0.5)
        XCTAssertEqual(b.zone, .close)
    }
}
