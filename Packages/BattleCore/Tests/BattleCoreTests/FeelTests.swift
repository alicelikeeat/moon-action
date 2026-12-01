import XCTest
@testable import BattleCore

/// Game-feel layer: frame data, input buffer, cancel windows, perfect vanish, hit stop, reaction classes and combo
/// compensation (`CombatFeel.swift`).
final class FeelTests: XCTestCase {
    private let strike = ArtsCard(id: "t.s", en: "S", zh: "S", kind: .strike, power: 1, hits: 3)
    private let blast = ArtsCard(id: "t.b", en: "B", zh: "B", kind: .blast, power: 1, hits: 3)
    private let special = ArtsCard(id: "t.sp", en: "SP", zh: "SP", kind: .special, power: 2, hits: 1)

    private func engine() -> BattleEngine {
        var b = BattleEngine(player: [FighterRoster.kai, FighterRoster.sera, FighterRoster.lan],
                             enemy: [FighterRoster.lan, FighterRoster.sephi, FighterRoster.kross])
        b.sides[0].ki = 100
        b.sides[1].ki = 100
        b.rng = SplitMix64(seed: 5)
        b.timerPaused = true
        return b
    }

    @discardableResult
    private func run(_ e: inout BattleEngine, _ seconds: Double) -> [BattleEvent] {
        var out: [BattleEvent] = []
        var t = 0.0
        while t < seconds - 1e-9 { out += e.advance(1.0 / 60); t += 1.0 / 60 }
        return out
    }

    private func hits(_ ev: [BattleEvent], by s: Int) -> [HitInfo] {
        ev.compactMap { if case .hit(let h) = $0, h.attacker == s { return h } else { return nil } }
    }

    // MARK: Frame data

    func testFrameDataDrivesCardTiming() {
        let f = CombatFeelConfig.standard
        XCTAssertEqual(f.profile(.tap).startup, 6)
        XCTAssertEqual(f.profile(.strike).recovery, 12)
        XCTAssertEqual(f.profile(.blast).interval, 5)
        XCTAssertNil(f.profile(.special).cancelFrom, "specials cannot be cancelled into movement")
        var b = engine()
        b.moveGap(to: 1.6, over: 0.01)
        run(&b, 0.05)
        b.setHand(side: 0, slot: 0, card: strike)
        XCTAssertTrue(b.apply(.play(0), side: 0))
        let act = b.sides[0].current.action!
        XCTAssertEqual(act.times[0] - act.start, f.profile(.strike).startupTime, accuracy: 1e-9, "no dash in range")
        XCTAssertEqual(act.times[1] - act.times[0], MoveFrameProfile.seconds(f.strikeRhythm[0]), accuracy: 1e-9)
        // 3 hits: the finisher waits for the extra beat.
        XCTAssertEqual(act.times[2] - act.times[1], MoveFrameProfile.seconds(f.strikeRhythm[1] + f.finisherBeat), accuracy: 1e-9)
        XCTAssertEqual(act.end - act.lastHitTime, f.profile(.strike).recoveryTime, accuracy: 1e-9)
    }

    func testStrikeRhythmIsUnevenWithAFinisherBeat() {
        let f = CombatFeelConfig.standard
        let o = f.strikeOffsets(hits: 6)
        XCTAssertEqual(o.count, 6)
        let gaps = zip(o.dropFirst(), o).map { $0 - $1 }
        XCTAssertGreaterThan(Set(gaps.map { Int(($0 * 60).rounded()) }).count, 2, "not a metronome")
        XCTAssertGreaterThan(gaps.last!, gaps.dropLast().max()!, "the finisher has the longest gap")
        XCTAssertTrue(gaps.allSatisfy { $0 >= MoveFrameProfile.seconds(6) }, "every blow has room to land")
        XCTAssertEqual(f.strikeOffsets(hits: 1), [0])
    }

    // MARK: Input buffer

    func testMovementPressedAtTheEndOfARecoveryFiresOnTheFirstFreeFrame() {
        var b = engine()
        XCTAssertTrue(b.apply(.moveBack, side: 0))
        // Back dash: 0.3 s slide + 0.15 s recovery. Press forward with ~0.1 s of recovery left.
        while b.sides[0].current.phaseUntil - b.time > 0.1 || b.sides[0].current.phase != .acting { b.advance(1.0 / 60) }
        var ev: [BattleEvent] = []
        XCTAssertTrue(b.apply(.moveForward, side: 0, events: &ev), "accepted into the buffer")
        XCTAssertEqual(ev, [.inputQueued(side: 0)])
        let fired = run(&b, 0.2)
        XCTAssertTrue(fired.contains { if case .stepped(0, true, _) = $0 { return true } else { return false } })
        XCTAssertNil(b.sides[0].queuedInput)
    }

    func testInputsDuringHitstunQueueOnlyInTheLastFrames() {
        var b = engine()
        b.stun(side: 0, until: b.time + 0.5, type: .combo)
        XCTAssertFalse(b.apply(.moveForward, side: 0), "0.5 s of lock left: outside the 0.16 s buffer")
        XCTAssertNil(b.sides[0].queuedInput)
        while b.sides[0].current.phaseUntil - b.time > 0.1 { b.advance(1.0 / 60) }
        var ev: [BattleEvent] = []
        XCTAssertTrue(b.apply(.sidestep(1), side: 0, events: &ev))
        XCTAssertEqual(ev, [.inputQueued(side: 0)])
        let fired = run(&b, 0.2)
        XCTAssertTrue(fired.contains(.sidestep(side: 0, dir: 1)), "fires on the first free frame")
    }

    func testNextCardPressedRightAfterTheFirstHitIsQueuedNotDropped() {
        var b = engine()
        b.moveGap(to: 1.6, over: 0.01)
        run(&b, 0.05)
        b.setHand(side: 0, slot: 0, card: strike)
        b.setHand(side: 0, slot: 1, card: strike)
        XCTAssertTrue(b.apply(.play(0), side: 0))
        let first = b.sides[0].current.action!.times[0]
        while b.time < first + 1.0 / 60 { b.advance(1.0 / 60) }
        var ev: [BattleEvent] = []
        XCTAssertTrue(b.apply(.play(1), side: 0, events: &ev), "pressed early in the card: queued")
        XCTAssertEqual(ev, [.inputBuffered(side: 0, slot: 1)])
        let later = run(&b, 1.2)
        XCTAssertTrue(later.contains { if case .cardPlayed(0, _, 2) = $0 { return true } else { return false } },
                      "fires on the chain frame as the 2nd combo card")
    }

    // MARK: Cancels

    func testTapCancelsIntoSidestepFourFramesAfterTheHit() {
        var b = engine()
        b.moveGap(to: 2.2, over: 0.01)
        run(&b, 0.05)
        XCTAssertTrue(b.apply(.tap, side: 0))
        // Run to the first jab landing.
        var landed = false
        for _ in 0..<30 where !landed { landed = !hits(b.advance(1.0 / 60), by: 0).isEmpty }
        XCTAssertTrue(landed)
        XCTAssertEqual(b.sides[0].current.phase, .acting)
        run(&b, 4.0 / 60 + 1e-6)
        var ev: [BattleEvent] = []
        XCTAssertTrue(b.apply(.sidestep(1), side: 0, events: &ev))
        XCTAssertTrue(ev.contains(.sidestep(side: 0, dir: 1)))
        XCTAssertNil(b.sides[0].current.action, "the jab string was cancelled")
    }

    func testComboSideStepLastsTwentyFramesAndRestoresKi() {
        var b = engine()
        b.setHand(side: 0, slot: 0, card: strike)
        XCTAssertTrue(b.apply(.play(0), side: 0))
        while let end = b.sides[0].combo.lastCardEnd, b.time < end + 1.0 / 60 { b.advance(1.0 / 60) }
        XCTAssertTrue(b.apply(.moveForward, side: 0))
        run(&b, 0.05)
        XCTAssertTrue(b.apply(.sidestep(-1), side: 0))
        XCTAssertEqual(b.sides[0].current.phaseUntil - b.time, MoveFrameProfile.seconds(20), accuracy: 1e-9)
        let ki = b.sides[0].ki
        run(&b, 0.2)
        let regen = Tune.kiRegen * (1 + b.sides[0].current.stats.kiRecoveryUp) * 0.2
        XCTAssertGreaterThan(b.sides[0].ki - ki, regen + 1, "side-stepping in a combo trickles Ki back")
    }

    func testChargeStepAcceptsTheLongerWindow() {
        var b = engine()
        b.setHand(side: 0, slot: 0, card: blast)
        XCTAssertTrue(b.apply(.play(0), side: 0))
        while let end = b.sides[0].combo.lastCardEnd, b.time < end + 1.0 / 60 { b.advance(1.0 / 60) }
        b.setHand(side: 0, slot: 1, card: strike)
        XCTAssertTrue(b.apply(.moveForward, side: 0))
        XCTAssertTrue(b.apply(.chargeBegin, side: 0))
        run(&b, 0.40)
        var ev: [BattleEvent] = []
        XCTAssertTrue(b.apply(.play(1), side: 0, events: &ev))
        XCTAssertTrue(ev.contains(.comboRoute(side: 0, route: .chargeStep)), "0.40 s hold: past the old 0.38 s, inside 0.25–0.45 s")
    }

    func testSpecialRecoveryCannotBeCancelledIntoMovementRoutes() {
        var b = engine()
        b.setHand(side: 0, slot: 0, card: special)
        XCTAssertTrue(b.apply(.play(0), side: 0))
        while let end = b.sides[0].combo.lastCardEnd, b.time < end + 1.0 / 60 { b.advance(1.0 / 60) }
        XCTAssertFalse(b.routeOpen(0))
    }

    // MARK: Perfect vanish

    func testPerfectVanishLocksTheAttackersVanishAndCards() {
        var b = engine()
        b.setHand(side: 1, slot: 0, card: strike)
        b.apply(.play(0), side: 1)
        while (b.incomingThreat(on: 0) ?? 1) > 0.1 { b.advance(1.0 / 60) }
        var ev: [BattleEvent] = []
        XCTAssertTrue(b.apply(.sidestep(1), side: 0, events: &ev))
        XCTAssertTrue(ev.contains(.perfectVanish(side: 0)))
        XCTAssertTrue(ev.contains(.whiff(side: 1)))
        XCTAssertEqual(b.sides[0].current.invulnUntil - b.time, 0.42, accuracy: 1e-9)
        let lock = Tune.whiffCardLock + CombatFeelConfig.standard.perfectVanishPunish
        XCTAssertEqual(b.sides[1].current.vanishLockUntil - b.time, lock, accuracy: 1e-9)
        XCTAssertEqual(b.sides[1].current.cardLockUntil - b.time, lock, accuracy: 1e-9)
    }

    func testEarlyVanishIsNotPerfect() {
        var b = engine()
        b.setHand(side: 1, slot: 0, card: strike)
        b.apply(.play(0), side: 1)
        while (b.incomingThreat(on: 0) ?? 1) > 0.3 { b.advance(1.0 / 60) }
        var ev: [BattleEvent] = []
        XCTAssertTrue(b.apply(.sidestep(1), side: 0, events: &ev))
        XCTAssertTrue(ev.contains(.vanished(side: 0)))
        XCTAssertFalse(ev.contains(.perfectVanish(side: 0)))
        XCTAssertEqual(b.sides[1].current.vanishLockUntil, 0)
    }

    // MARK: Hit stop

    func testHitstopControllerTiersAndConsume() {
        var h = HitstopController()
        XCTAssertEqual(h.consume(0.016), 0.016, accuracy: 1e-12, "no stop: all time passes")
        h.trigger(.light, duration: 0.035)
        h.trigger(.heavy, duration: 0.085)
        XCTAssertEqual(h.level, .heavy)
        XCTAssertEqual(h.remaining, 0.085, accuracy: 1e-12)
        h.trigger(.light, duration: 0.035)
        XCTAssertEqual(h.level, .heavy, "a weaker stop never replaces a stronger one")
        XCTAssertEqual(h.consume(0.05), 0, accuracy: 1e-12)
        XCTAssertEqual(h.consume(0.05), 0.015, accuracy: 1e-9, "left-over time flows on once the stop ends")
        XCTAssertFalse(h.active)
    }

    func testEngineHitstopFreezesTheSimulationOnlyWhenEnabled() {
        for enabled in [false, true] {
            var b = engine()
            b.hitstopEnabled = enabled
            b.moveGap(to: 1.6, over: 0.01)
            run(&b, 0.05)
            b.setHand(side: 0, slot: 0, card: strike)
            XCTAssertTrue(b.apply(.play(0), side: 0))
            var ev: [BattleEvent] = []
            while hits(ev, by: 0).isEmpty { ev = b.advance(1.0 / 60) }
            let stops = ev.compactMap { if case .hitstop(let l, let d) = $0 { return (l, d) } else { return nil } }
            if enabled {
                XCTAssertEqual(stops.first?.0, .medium, "a strike-card blow is a medium stop")
                XCTAssertEqual(stops.first?.1 ?? 0, CombatFeelConfig.standard.hitstopMedium, accuracy: 1e-9)
                let t0 = b.time
                b.advance(1.0 / 60)
                XCTAssertEqual(b.time, t0, accuracy: 1e-9, "frozen during the stop")
                run(&b, CombatFeelConfig.standard.hitstopMedium + 0.05)
                XCTAssertGreaterThan(b.time, t0, "time flows again once the stop is over")
            } else {
                XCTAssertTrue(stops.isEmpty)
            }
        }
    }

    func testFinisherIsAHeavyStopAndSpecialsTheLongest() {
        let f = CombatFeelConfig.standard
        XCTAssertLessThan(f.hitstop(.light), f.hitstop(.medium))
        XCTAssertLessThan(f.hitstop(.medium), f.hitstop(.heavy))
        XCTAssertLessThan(f.hitstop(.heavy), f.hitstop(.special))
        XCTAssertTrue((0.13...0.16).contains(f.hitstop(.special)))
    }

    // MARK: Reaction classes and compensation

    func testReactionClasses() {
        var b = engine()
        b.moveGap(to: 1.6, over: 0.01)
        run(&b, 0.05)
        b.setHand(side: 0, slot: 0, card: strike)
        XCTAssertTrue(b.apply(.play(0), side: 0))
        var hs = hits(run(&b, 0.8), by: 0)
        XCTAssertEqual(hs.first?.reaction, .flinchLight)
        XCTAssertEqual(hs.last?.reaction, .knockbackSpin)
        run(&b, 1.5)
        b.setHand(side: 0, slot: 1, card: blast)
        XCTAssertTrue(b.apply(.play(1), side: 0))
        hs = hits(run(&b, 1.2), by: 0)
        XCTAssertEqual(hs.first?.reaction, .blastStagger)
        run(&b, 1.5)
        b.setHand(side: 0, slot: 2, card: special)
        XCTAssertTrue(b.apply(.play(2), side: 0))
        hs = hits(run(&b, 2.0), by: 0)
        XCTAssertEqual(hs.last?.reaction, .groundBounce)
    }

    func testComboStunShrinksAfterTheFreeHits() {
        let f = CombatFeelConfig.standard
        XCTAssertEqual(f.stunScale(comboHits: CombatMath.freeHits), 1)
        XCTAssertLessThan(f.stunScale(comboHits: CombatMath.freeHits + 6), 1)
        XCTAssertEqual(f.stunScale(comboHits: 500), f.comboStunFloor, "never below the floor")
    }
}
