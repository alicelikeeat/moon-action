import XCTest
@testable import BattleCore

final class SkillInfoTests: XCTestCase {
    private let me = FinalStats(hp: 2_000_000, strikeAtk: 250_000, blastAtk: 200_000, defense: 150_000)
    private let target = FinalStats(hp: 2_200_000, strikeAtk: 230_000, blastAtk: 230_000, defense: 160_000)

    func testBreakdownMatchesTheBattleFormula() {
        let card = ArtsCard(id: "t.s", en: "S", zh: "S", kind: .strike, power: 1.1, hits: 6)
        let b = SkillInfo.breakdown(card, attacker: me, target: target)
        XCTAssertEqual(b.attackStat, .strike)
        XCTAssertEqual(b.attack, 250_000)
        let expected = CombatMath.damage(attack: 250_000, cardMultiplier: 1.1, defense: 160_000, attacker: .red, defender: .red)
        XCTAssertEqual(Double(b.neutral), expected)
        XCTAssertEqual(b.raw, 250_000 * 1.1 - 160_000 * 0.55, accuracy: 0.01)
        XCTAssertEqual(Double(b.advantage), (expected * 1.5).rounded(.down), accuracy: 2)
        XCTAssertEqual(Double(b.disadvantage), (expected * 0.7).rounded(.down), accuracy: 2)
        XCTAssertEqual(Double(b.critical), (expected * CombatMath.critFactor).rounded(.down), accuracy: 2)
        XCTAssertEqual(b.perHit, b.neutral / 6)
        XCTAssertTrue(b.notes.contains(.comboScaling))
    }

    func testBlastSpecialUltimateUseTheirStatsAndBonuses() {
        var buffed = me
        buffed.specialDamageUp = 0.2
        buffed.ultimateDamageUp = 0.3
        let blast = SkillInfo.breakdown(ArtsCard(id: "b", en: "B", zh: "B", kind: .blast, power: 1.2, hits: 6), attacker: buffed, target: target)
        XCTAssertEqual(blast.attack, 200_000)
        XCTAssertEqual(blast.damageUp, 0)
        let sp = SkillInfo.breakdown(ArtsCard(id: "s", en: "S", zh: "S", kind: .special, power: 3, hits: 8), attacker: buffed, target: target)
        XCTAssertEqual(sp.attackStat, .higher)
        XCTAssertEqual(sp.attack, 250_000)
        XCTAssertEqual(sp.damageUp, 0.2, accuracy: 1e-9)
        XCTAssertTrue(sp.notes.contains(.cannotKO))
        XCTAssertTrue(sp.notes.contains(.undodgeable))
        let ult = SkillInfo.breakdown(ArtsCard(id: "u", en: "U", zh: "U", kind: .ultimate, power: 5, hits: 10), attacker: buffed, target: target)
        XCTAssertEqual(ult.damageUp, 0.3, accuracy: 1e-9)
        XCTAssertTrue(ult.notes.contains(.ultimateCountScaling))
        XCTAssertGreaterThan(ult.neutral, sp.neutral)
    }

    func testSupportCardsHaveNoDamage() {
        let g = ArtsCard(id: "g", en: "G", zh: "G", kind: .support, cost: 20, power: 0, hits: 0, support: .teamHeal(0.1))
        let b = SkillInfo.breakdown(g, attacker: me, target: target)
        XCTAssertEqual(b.neutral, 0)
        XCTAssertEqual(b.notes, [.support(.teamHeal(0.1))])
    }

    func testEveryRosterSkillIsDescribed() {
        for def in FighterRoster.all {
            let skills = SkillInfo.skills(of: FighterLoadout(def: def))
            XCTAssertTrue(skills.contains { $0.card.kind == .ultimate }, def.id)
            for s in skills where s.card.kind != .support {
                XCTAssertGreaterThan(s.neutral, 0, "\(def.id) \(s.card.id)")
                XCTAssertGreaterThan(s.advantage, s.neutral)
                XCTAssertLessThan(s.disadvantage, s.neutral)
            }
        }
    }
}

final class AIProfileTests: XCTestCase {
    func testTiersGetStrongerInOrder() {
        let tiers: [Difficulty] = [.novice, .standard, .challenge, .expert, .legend]
        let p = tiers.map { $0.profile() }
        for i in 1..<p.count {
            XCTAssertGreaterThan(p[i].vanishChance, p[i - 1].vanishChance)
            XCTAssertLessThan(p[i].reaction, p[i - 1].reaction)
            XCTAssertGreaterThanOrEqual(p[i].chainChance, p[i - 1].chainChance)
            XCTAssertGreaterThanOrEqual(p[i].statMultiplier, p[i - 1].statMultiplier)
            XCTAssertGreaterThanOrEqual(p[i].clashTarget, p[i - 1].clashTarget)
        }
        // Existing tiers keep their numbers.
        XCTAssertEqual(Difficulty.challenge.vanishChance, 0.8)
        XCTAssertEqual(Difficulty.novice.reaction, 0.32)
        XCTAssertTrue(Difficulty.legend.profile().has(.readsPatterns))
        XCTAssertFalse(Difficulty.standard.profile().has(.holdUltimateForKill))
    }

    func testTowerClimbs() {
        let f1 = Difficulty.tower.profile(floor: 1), f10 = Difficulty.tower.profile(floor: 10), f20 = Difficulty.tower.profile(floor: 20)
        XCTAssertEqual(f1.statMultiplier, 1.2, accuracy: 1e-9)
        XCTAssertEqual(f10.statMultiplier, 1.2 * pow(1.1, 9), accuracy: 1e-6)
        XCTAssertGreaterThan(f20.statMultiplier, f10.statMultiplier)
        XCTAssertEqual(f10.vanishChance, Difficulty.legend.vanishChance, accuracy: 1e-9)
        XCTAssertEqual(f20.vanishChance, f10.vanishChance, accuracy: 1e-9, "reflexes cap at Legend")
    }

    func testStatScalingAndCounterPick() {
        let s = FinalStats(hp: 100, strikeAtk: 10, blastAtk: 20, defense: 5)
        let scaled = Difficulty.legend.profile().scaled([s])[0]
        XCTAssertEqual(scaled.hp, 200)
        XCTAssertEqual(scaled.blastAtk, 40)
        XCTAssertEqual(scaled.defense, 10)
        // Player leads with a red fighter: blue beats red, so the AI's blue fighter goes first.
        let red = FighterRoster.all.first { $0.element == .red }!
        let team = FighterRoster.all.filter { $0.element != .blu }.prefix(2) + FighterRoster.all.filter { $0.element == .blu }.prefix(1)
        let ordered = Difficulty.expert.profile().ordered(Array(team), against: red)
        XCTAssertEqual(ordered.first?.element, .blu)
        XCTAssertEqual(Difficulty.standard.profile().ordered(Array(team), against: red), Array(team), "only counter-pick tiers reorder")
    }
}
