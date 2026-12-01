import XCTest
@testable import BattleCore

/// Full AI-vs-AI battles as edge-case / soak tests (KO mid-combo, clash, rush, gauges, timer).
final class AIBattleTests: XCTestCase {
    private func simulate(_ d0: Difficulty, _ d1: Difficulty, seed: UInt64) -> (BattleEngine, [BattleEvent]) {
        let p = [FighterLoadout(def: FighterRoster.kross), FighterLoadout(def: FighterRoster.kai), FighterLoadout(def: FighterRoster.lan)]
        let e = [FighterLoadout(def: FighterRoster.sephi), FighterLoadout(def: FighterRoster.nova), FighterLoadout(def: FighterRoster.sera)]
        var b = BattleEngine(player: p, enemy: e, seed: seed)
        var a0 = AIController(side: 0, difficulty: d0), a1 = AIController(side: 1, difficulty: d1)
        var all: [BattleEvent] = []
        var frames = 0
        while !b.over && frames < 60 * 400 {
            var ev = b.advance(1.0 / 60)
            a0.update(&b, &ev)
            a1.update(&b, &ev)
            all += ev
            frames += 1
            // Invariants every frame.
            for s in 0..<2 {
                XCTAssertGreaterThanOrEqual(b.sides[s].ki, 0)
                XCTAssertLessThanOrEqual(b.sides[s].ki, Tune.kiMax + 1e-9)
                XCTAssertTrue((0...7).contains(b.sides[s].orbs))
                for f in b.sides[s].team { XCTAssertGreaterThanOrEqual(f.hp, 0); XCTAssertLessThanOrEqual(f.hp, f.maxHP + 1e-6) }
                if !b.over { XCTAssertFalse(b.sides[s].current.isKO, "active fighter is never KO'd while the battle runs") }
            }
        }
        return (b, all)
    }

    func testBattlesFinishForEveryDifficulty() {
        for (i, d) in Difficulty.allCases.enumerated() {
            let (b, ev) = simulate(d, .standard, seed: UInt64(100 + i))
            XCTAssertTrue(b.over, "\(d) battle ended")
            XCTAssertTrue(ev.contains { if case .battleOver = $0 { return true }; return false })
            XCTAssertTrue(ev.contains { if case .hit = $0 { return true }; return false })
        }
    }

    /// Deterministic: against a passive opponent the challenge AI's combo routes (dash → side-step / charge → card)
    /// must resolve into a `.comboRoute` bonus.
    func testChallengeAIRoutesAgainstAPassiveOpponent() {
        var b = BattleEngine(player: [FighterRoster.kai, FighterRoster.sera, FighterRoster.lan],
                             enemy: [FighterRoster.lan, FighterRoster.sephi, FighterRoster.kross], seed: 3)
        b.timerPaused = true
        var ai = AIController(side: 0, difficulty: .challenge)
        var routes = 0, cards = 0, dashes = 0, sides = 0
        var trace: [String] = []
        var traceUntil = -1.0
        for _ in 0..<(60 * 40) {
            var ev = b.advance(1.0 / 60)
            let openBefore = b.routeOpen(0)
            ai.update(&b, &ev)
            if openBefore && trace.count < 8 {
                let f = b.sides[0].current
                trace.append(String(format: "t=%.2f gap=%.1f %@ ki=%.0f orbs=%d chk=%.2f rs=%d", b.time, b.gap, "\(f.phase)",
                                    b.sides[0].ki, b.sides[0].orbs, ai.lastChainCheck, ai.routeStage))
            }
            for e in ev {
                if case .stepped(0, true, _) = e { traceUntil = b.time + 0.6 }
                if b.time <= traceUntil { trace.append(String(format: "t=%.3f ", b.time) + "\(e)".prefix(40)) }
            }
            for e in ev {
                switch e {
                case .comboRoute(0, _): routes += 1
                case .cardPlayed(0, _, _): cards += 1
                case .stepped(0, true, _): dashes += 1
                case .sidestep(0, _): sides += 1
                default: break
                }
            }
            b.sides[1].current.hp = b.sides[1].current.maxHP     // keep the passive opponent alive
            b.sides[0].orbs = 0                                   // no Rising Rush (a passive defender never guesses)
        }
        XCTAssertGreaterThan(cards, 5, "AI plays cards")
        XCTAssertGreaterThan(dashes, 0, "AI dashes into routes")
        XCTAssertGreaterThan(routes, 0, "routes resolve (cards \(cards), dashes \(dashes), side-steps \(sides)) " + trace.prefix(24).joined(separator: " | "))
    }

    func testChallengeAIUsesAdvancedSystems() {
        var seen = Set<String>()
        for seed in 1...8 {
            let (_, ev) = simulate(.challenge, .challenge, seed: UInt64(seed))
            for e in ev {
                switch e {
                case .comboRoute: seen.insert("route")
                case .vanished: seen.insert("vanish")
                case .tagged: seen.insert("switch")
                case .mainAbility: seen.insert("ability")
                case .gaugeTriggered, .autoEvaded: seen.insert("gauge")
                default: break
                }
            }
        }
        for k in ["route", "vanish", "ability", "gauge"] { XCTAssertTrue(seen.contains(k), "challenge AI used \(k)") }
    }
}
