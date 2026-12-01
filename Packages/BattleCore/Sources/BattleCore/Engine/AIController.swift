public enum Difficulty: String, CaseIterable, Sendable {
    case novice, standard, challenge

    /// Chance to vanish an incoming card attack.
    public var vanishChance: Double {
        switch self {
        case .novice: return 0.25
        case .standard: return 0.55
        case .challenge: return 0.8
        }
    }

    /// Clash bar value the AI aims to lock at (0…999).
    public var clashTarget: Int {
        switch self {
        case .novice: return 550
        case .standard: return 780
        case .challenge: return 920
        }
    }

    /// Reaction delay before acting on a warning.
    public var reaction: Double {
        switch self {
        case .novice: return 0.32
        case .standard: return 0.20
        case .challenge: return 0.12
        }
    }

    /// Pause between decisions while neutral.
    public var think: ClosedRange<Double> {
        switch self {
        case .novice: return 0.9...1.6
        case .standard: return 0.55...1.1
        case .challenge: return 0.3...0.7
        }
    }

    /// Chance to chain another card when a card connects.
    public var chainChance: Double {
        switch self {
        case .novice: return 0.3
        case .standard: return 0.6
        case .challenge: return 0.85
        }
    }

    public var nameZH: String {
        switch self {
        case .novice: return "新手"
        case .standard: return "标准"
        case .challenge: return "挑战"
        }
    }
}

/// Utility-scored decision maker driving one side through the same inputs as a player.
public struct AIController: Sendable {
    public let side: Int
    public var difficulty: Difficulty
    var nextThink: Double = 1.2
    var vanishAt: Double?
    var decidedThreat = false
    var chargeUntilKi: Double?
    var lastChainCheck: Double = -1
    var routeStart: Double?
    var routeStage = 0
    /// Mind-game after its own vanish: hold for a moment, then a chosen follow-up (not an instant card).
    var postVanishUntil: Double?
    var postVanishPlan = PostVanish.wait
    /// After whiffing into the opponent's vanish: a short read before acting.
    var whiffReadUntil: Double?
    var rushDodgeDecided = false

    enum PostVanish { case tap, wait, card, backDash }

    public init(side: Int, difficulty: Difficulty) {
        self.side = side
        self.difficulty = difficulty
    }

    /// Call once per rendered frame after `engine.advance`.
    public mutating func update(_ e: inout BattleEngine, _ events: inout [BattleEvent]) {
        guard !e.over else { return }
        if e.rush == nil { rushDodgeDecided = false }
        // Clash: lock the bar near the top (better AI waits for a higher value).
        if let c = e.clash {
            if c.scores[side] == nil {
                let v = c.bar(at: e.time)
                let need = difficulty.clashTarget
                if (v >= need && e.rng.chance(0.35)) || e.time > c.end - 0.3 { e.apply(.clashTap, side: side, events: &events) }
            }
            return
        }
        // Rising Rush: defender guesses after a short "thinking" delay; attacker's pick is random.
        if let r = e.rush {
            // Defender: try to vanish out of the rush before it lands (then no vanish for 3 s).
            if !r.landed, r.attacker != side, !rushDodgeDecided {
                rushDodgeDecided = true
                if e.sides[side].current.vanish >= Tune.vanishCost, e.rng.chance(difficulty.vanishChance) {
                    e.apply(.sidestep(e.rng.chance(0.5) ? 1 : -1), side: side, events: &events)
                }
            }
            if r.landed, r.attacker != side, r.guess == nil, e.time > r.guessUntil - Tune.rushGuessTime + 1.2 {
                e.apply(.rushGuess(e.rng.int(4)), side: side, events: &events)
            }
            return
        }
        let me = e.sides[side].current
        if e.abilityReady(side: side), me.canAct, e.rng.chance(0.02) {
            e.apply(.mainAbility, side: side, events: &events)
            return
        }
        // Unleash the Rising Rush on an opening.
        if e.canRush(side: side), e.isOpen(1 - side) || e.rng.chance(0.002) {
            e.apply(.risingRush, side: side, events: &events)
            return
        }
        // Defense: decide once per threat whether to vanish, then react after a human-like delay.
        if let lead = e.incomingThreat(on: side), lead <= Tune.warningWindow.upperBound {
            if !decidedThreat {
                decidedThreat = true
                if me.vanish >= Tune.vanishCost && e.rng.chance(difficulty.vanishChance) {
                    vanishAt = e.time + min(difficulty.reaction, max(0, lead - 0.05))
                }
            }
        } else {
            decidedThreat = false
        }
        // Tag out when low on HP (or, on Challenge, at an element disadvantage): cover change while being
        // comboed, or a normal switch in neutral.
        let disadvantaged = difficulty == .challenge
            && Element.matchup(attacker: me.def.element, defender: e.sides[1 - side].current.def.element) == .disadvantage
        if me.hp < me.maxHP * 0.35 || disadvantaged, let mate = bestTeammate(e) {
            let comboed = me.phase == .stunned
            if (comboed && e.rng.chance(difficulty == .challenge ? 0.04 : 0.015)) || (me.canAct && e.time >= nextThink && e.rng.chance(0.5)) {
                if e.apply(.switchTo(mate), side: side, events: &events) {
                    nextThink = e.time + 0.6
                    return
                }
            }
        }
        if let at = vanishAt, e.time >= at {
            vanishAt = nil
            e.apply(.sidestep(e.rng.chance(0.5) ? 1 : -1), side: side, events: &events)
            if e.sides[side].current.phase == .vanishing { planAfterVanish(&e) }
            return
        }
        // Whiffed into the opponent's vanish: no instant card (they're locked anyway) — read first.
        if events.contains(.whiff(side: side)) {
            whiffReadUntil = e.time + 0.2 + e.rng.unit() * 0.3
        }
        if let until = whiffReadUntil {
            if e.time < until { return }
            whiffReadUntil = nil
            // Tap to stuff a slow follow-up, or hold (keeps options open; defense above still reacts).
            if e.rng.chance(0.5) { e.apply(.tap, side: side, events: &events) }
            nextThink = e.time + 0.25
            return
        }
        // After its own vanish: hold the mind-game, then the chosen follow-up.
        if let until = postVanishUntil {
            if e.time < until { return }
            postVanishUntil = nil
            switch postVanishPlan {
            case .tap: e.apply(.tap, side: side, events: &events)
            case .card: if let slot = bestSlot(&e, chaining: false) { e.apply(.play(slot), side: side, events: &events) }
            case .backDash: e.apply(.moveBack, side: side, events: &events)
            case .wait: break
            }
            nextThink = e.time + 0.3 + e.rng.unit() * 0.3
            return
        }
        // Charging until the Ki target, unless threatened.
        if me.phase == .charging {
            if let target = chargeUntilKi, e.sides[side].ki < target, e.incomingThreat(on: side) == nil { return }
            chargeUntilKi = nil
            e.apply(.chargeEnd, side: side, events: &events)
        }
        // Challenge AI: side-step combo route (dash → side-step → card within 0.42 s).
        if let t0 = routeStart {
            let dt = e.time - t0
            if routeStage == 1, dt >= 0.07 {
                routeStage = 2
                e.apply(.sidestep(e.rng.chance(0.5) ? 1 : -1), side: side, events: &events)
            } else if routeStage == 2, dt >= 0.2 {
                routeStart = nil
                routeStage = 0
                if let slot = bestSlot(&e, chaining: true) { e.apply(.play(slot), side: side, events: &events) }
            } else if dt > 0.4 {
                routeStart = nil
                routeStage = 0
            }
            return
        }
        // Rising Rush on a stunned opponent.
        if e.canRush(side: side), e.isOpen(1 - side), e.routeOpen(side) {
            e.apply(.risingRush, side: side, events: &events)
            return
        }
        // Start a route right as the card ends (later, the 0.42 s side-step window / drop timer can't be met).
        let freshEnd = e.sides[side].combo.lastCardEnd.map { e.time - $0 < 0.15 } ?? false
        if difficulty == .challenge, e.routeOpen(side), freshEnd, e.time > lastChainCheck, e.rng.chance(0.5),
           e.sides[side].ki >= 25, e.apply(.moveForward, side: side, events: &events) {
            routeStart = e.time
            routeStage = 1
            lastChainCheck = e.time + 1
            return
        }
        // Offense: chain off a connecting card.
        if me.phase == .acting, let act = me.action, act.chainable(at: e.time), e.time > lastChainCheck {
            lastChainCheck = act.lastHitTime + 1
            if e.isOpen(1 - side), e.rng.chance(difficulty.chainChance),
               let slot = bestSlot(&e, chaining: true) {
                e.apply(.play(slot), side: side, events: &events)
            }
            return
        }
        // Ultimate: a charge ready → sometimes open with it (more likely when the opponent is open).
        if e.ultimateReady(side: side), e.time >= nextThink, e.rng.chance(e.isOpen(1 - side) ? 0.5 : 0.15) {
            if e.apply(.ultimate, side: side, events: &events) {
                nextThink = e.time + 1
                return
            }
        }
        guard me.canAct, e.time >= nextThink else { return }
        nextThink = e.time + difficulty.think.lowerBound + e.rng.unit() * (difficulty.think.upperBound - difficulty.think.lowerBound)
        if let slot = bestSlot(&e, chaining: false) {
            e.apply(.play(slot), side: side, events: &events)
        } else if e.sides[side].ki < 40 && e.zone != .close {
            chargeUntilKi = 60 + e.rng.unit() * 30
            e.apply(.chargeBegin, side: side, events: &events)
        } else if e.zone == .long || (e.zone == .mid && e.rng.chance(0.4)) {
            e.apply(.moveForward, side: side, events: &events)
        } else {
            e.apply(.tap, side: side, events: &events)
        }
    }

    /// Choose what to do after a successful vanish. A counter / perfect-vanish stagger is a real opening: punish it
    /// quickly (tap or card after a beat). Otherwise it's a read: mostly tap or wait, sometimes a delayed card or a
    /// back-dash — never an instant card the opponent can see coming.
    mutating func planAfterVanish(_ e: inout BattleEngine) {
        let opening = e.isOpen(1 - side)
        let r = e.rng.unit()
        if opening {
            postVanishPlan = r < 0.5 ? .tap : .card
            postVanishUntil = e.time + 0.1 + e.rng.unit() * 0.1
        } else {
            postVanishPlan = r < 0.4 ? .tap : (r < 0.65 ? .wait : (r < 0.9 ? .card : .backDash))
            postVanishUntil = e.time + 0.3 + e.rng.unit() * 0.4
        }
    }

    /// Healthiest teammate that can be tagged in right now (prefers element advantage).
    func bestTeammate(_ e: BattleEngine) -> Int? {
        let foe = e.sides[1 - side].current.def.element
        var best: (Int, Double)?
        for i in e.sides[side].team.indices where e.canSwitch(side: side, to: i) {
            let f = e.sides[side].team[i]
            var score = f.hp / f.maxHP
            if Element.matchup(attacker: f.def.element, defender: foe) == .advantage { score += 0.3 }
            if best == nil || score > best!.1 { best = (i, score) }
        }
        return best?.0
    }

    /// Utility score of each playable card for the current situation.
    func bestSlot(_ e: inout BattleEngine, chaining: Bool) -> Int? {
        var best: (Int, Double)?
        for slot in 0..<4 where e.canPlay(side: side, slot: slot) {
            guard let c = e.sides[side].hand[slot]?.card else { continue }
            var score = 1.0
            switch c.kind {
            case .strike: score = e.zone == .long ? 1.2 : 2.0
            case .blast: score = e.zone == .close ? 1.0 : 1.8
            case .special: score = e.sides[side].ki >= 70 ? 2.4 : 0.6
            case .ultimate: score = 3.0
            case .support:
                let me = e.sides[side].current
                if case .teamHeal? = c.support { score = me.hp < me.maxHP * 0.6 ? 2.2 : 0.3 } else { score = chaining ? 0.1 : 1.0 }
            }
            if chaining && c.kind == .support { score *= 0.1 }
            score += e.rng.unit() * 0.4
            if best == nil || score > best!.1 { best = (slot, score) }
        }
        return best?.0
    }
}
