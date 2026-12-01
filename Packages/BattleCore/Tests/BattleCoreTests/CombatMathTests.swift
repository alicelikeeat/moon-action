import XCTest
@testable import BattleCore

final class CombatMathTests: XCTestCase {
    func testElementWheelIsOneCycleAndLightIsNeutral() {
        let wheel: [Element] = [.red, .yel, .pur, .grn, .blu]
        for (i, e) in wheel.enumerated() { XCTAssertEqual(e.beats, wheel[(i + 1) % wheel.count]) }
        XCTAssertNil(Element.lgt.beats)
        for e in Element.allCases where e != .lgt {
            XCTAssertEqual(Element.damageMultiplier(attacker: .lgt, defender: e), 1)
            XCTAssertEqual(Element.damageMultiplier(attacker: e, defender: .lgt), 1)
        }
        XCTAssertEqual(Element.damageMultiplier(attacker: .red, defender: .yel), 1.5)
        XCTAssertEqual(Element.damageMultiplier(attacker: .yel, defender: .red), 0.7)
    }

    func testComboCompensationTable() {
        let expected: [Double] = [1, 0.95, 0.85, 0.75, 0.65, 0.5, 0.5, 0.5]
        for (i, v) in expected.enumerated() {
            XCTAssertEqual(CombatMath.comboScale(cardIndex: i + 1), v, accuracy: 1e-12, "card \(i + 1)")
        }
    }

    func testLayeredFormulaExactly() {
        // Raw = 200000 × 1.2 − 100000 × 0.55 = 185000
        let base = CombatMath.damage(attack: 200_000, cardMultiplier: 1.2, defense: 100_000, attacker: .lgt, defender: .lgt)
        XCTAssertEqual(base, 185_000)
        // Buff = (1 + 0.3) × max(0.2, 1 − max(0, 0.4 − 0.1)) = 1.3 × 0.7 = 0.91
        let buffed = CombatMath.damage(attack: 200_000, cardMultiplier: 1.2, defense: 100_000, damageUp: 0.3, damageCut: 0.4,
                                       cutPenetration: 0.1, attacker: .lgt, defender: .lgt)
        XCTAssertEqual(buffed, 185_000 * 1.3 * 0.7, accuracy: 1)
        // Cut floor 0.2
        let floored = CombatMath.damage(attack: 200_000, cardMultiplier: 1.2, defense: 100_000, damageCut: 2, attacker: .lgt, defender: .lgt)
        XCTAssertEqual(floored, Double(Int(185_000 * 0.2)))
        // Element × combo × crit × variance
        let all = CombatMath.damage(attack: 200_000, cardMultiplier: 1.2, defense: 100_000, attacker: .red, defender: .yel,
                                    cardIndex: 3, crit: true, variance: 1.03)
        XCTAssertEqual(all, Double(Int(185_000 * 1.5 * 0.85 * 1.25 * 1.03)))
        // Raw never below 1
        XCTAssertEqual(CombatMath.damage(attack: 10, cardMultiplier: 1, defense: 1_000_000, attacker: .lgt, defender: .lgt), 1)
    }

    func testZones() {
        XCTAssertEqual(Zone.of(2.2), .close)
        XCTAssertEqual(Zone.of(6.5), .mid)
        XCTAssertEqual(Zone.of(12), .long)
        XCTAssertEqual(Zone.mid.closer, .close)
        XCTAssertEqual(Zone.long.farther, .long)
    }

    func testRosterTwoULTwoLLTwoSPEveryElementAndCardCosts() {
        let r = FighterRoster.all
        XCTAssertEqual(r.count, 10)
        XCTAssertEqual(r.filter { $0.rarity == .ul }.map(\.id), ["kross", "sephi", "rook"])
        XCTAssertEqual(r.filter { $0.rarity == .ll }.map(\.id), ["kai", "nova", "nyx", "orion"])
        XCTAssertEqual(r.filter { $0.rarity == .sp }.map(\.id), ["lan", "sera", "ivy"])
        XCTAssertEqual(Set(r.map(\.element)), Set(Element.allCases))
        XCTAssertEqual(FighterRoster.kai.element, .pur)
        for f in r {
            for c in f.deck {
                switch c.kind {
                case .strike: XCTAssertEqual(c.cost, 20); XCTAssertTrue((6...8).contains(c.hits), "strike rush: 6–8 hits per card")
                case .blast: XCTAssertEqual(c.cost, 30); XCTAssertEqual(c.hits, 6)
                case .special: XCTAssertEqual(c.cost, 50)
                case .support: XCTAssertTrue((15...20).contains(c.cost)); XCTAssertNotNil(c.support)
                case .ultimate: XCTFail("ultimates are not in decks")
                }
            }
            XCTAssertEqual(f.ultimate.cost, 20)
        }
        XCTAssertEqual(FighterRoster.kross.gauge, .counter)
        XCTAssertEqual(FighterRoster.sephi.gauge, .autoEvade)
        XCTAssertEqual(FighterRoster.kai.gauge, .attack)
        XCTAssertEqual(FighterRoster.nova.gauge, .release)
        XCTAssertNil(FighterRoster.lan.gauge)
        XCTAssertTrue(FighterRoster.kai.deck.contains { $0.superArmor })
    }
}

final class ComboHitScalingTests: XCTestCase {
    func testHitCountCompensation() {
        XCTAssertEqual(CombatMath.hitScale(comboHit: 1), 1)
        XCTAssertEqual(CombatMath.hitScale(comboHit: 9), 1, "hits 1–9 at full damage")
        XCTAssertEqual(CombatMath.hitScale(comboHit: 10), 0.7, "10+ hits: 70 %")
        XCTAssertEqual(CombatMath.hitScale(comboHit: 19), 0.7)
        XCTAssertEqual(CombatMath.hitScale(comboHit: 20), 0.6, "20+ hits: 60 %")
        XCTAssertEqual(CombatMath.hitScale(comboHit: 30), 0.3, "30+ hits: 30 %")
        XCTAssertEqual(CombatMath.hitScale(comboHit: 999), CombatMath.minHitScale)
        let at99 = CombatMath.comboTotal(cardIndex: 17, comboHit: 99)
        XCTAssertEqual(at99, 0.5 * 0.3, accuracy: 1e-9, "late card table × 30 %")
        for h in 2...200 {
            XCTAssertLessThanOrEqual(CombatMath.hitScale(comboHit: h), CombatMath.hitScale(comboHit: h - 1), "monotonic")
        }
    }

    func testLongComboDamageFallsOff() {
        let first = CombatMath.damage(attack: 200_000, cardMultiplier: 1, defense: 100_000, attacker: .lgt, defender: .lgt,
                                      cardIndex: 1, comboHit: 1)
        let late = CombatMath.damage(attack: 200_000, cardMultiplier: 1, defense: 100_000, attacker: .lgt, defender: .lgt,
                                     cardIndex: 17, comboHit: 99)
        // 17th card (50 %) × 30+ hits (30 %) = 15 %.
        XCTAssertEqual(late / first, 0.15, accuracy: 0.01)
    }
}

final class SpecialComboScalingTests: XCTestCase {
    private let special = ArtsCard(id: "t.sp", en: "SP", zh: "SP", kind: .special, power: 3, hits: 6)

    private func specialDamage(comboCards: Int, comboHits: Int) -> Double {
        var b = BattleEngine(player: [FighterRoster.sera], enemy: [FighterRoster.lan], seed: 4)
        b.sides[0].ki = 100
        if comboCards > 0 {
            // Mid-combo: the defender is locked and the attacker already landed cards / hits.
            b.stun(side: 1, until: b.time + 3)
            b.sides[0].comboCards = comboCards
            b.sides[0].comboHits = comboHits
        }
        b.setHand(side: 0, slot: 0, card: special)
        var ev: [BattleEvent] = []
        XCTAssertTrue(b.apply(.play(0), side: 0, events: &ev))
        var t = 0.0
        while t < 2.5 { ev += b.advance(1.0 / 60); t += 1.0 / 60 }
        return ev.compactMap { if case .hit(let h) = $0, h.attacker == 0, h.kind == .special { return h.damage } else { return nil } }
            .reduce(0, +)
    }

    func testSpecialsTakeComboCompensation() {
        let fresh = specialDamage(comboCards: 0, comboHits: 0)
        let late = specialDamage(comboCards: 6, comboHits: 60)
        XCTAssertGreaterThan(fresh, 0)
        // 7th card (50 %) × hits 61+ (30 %) = 15 % of a fresh special.
        XCTAssertLessThan(late / fresh, 0.2, "late-combo special scaled down (got \(late / fresh))")
        // Card-order table alone (all hits below 10): the 2nd card is at 95 %.
        let second = specialDamage(comboCards: 1, comboHits: 0)
        XCTAssertEqual(second / fresh, 0.95, accuracy: 0.05, "special as the 2nd card ≈ 95 %")
    }
}
