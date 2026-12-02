import Foundation

public enum Difficulty: String, CaseIterable, Sendable {
    case novice, standard, challenge, expert, legend, tower

    /// Full parameter sheet for this tier (`floor` only matters for the Tower).
    public func profile(floor: Int = 1) -> AIProfile { AIProfile(self, floor: floor) }

    // Shorthands kept for existing callers (floor 1).
    public var vanishChance: Double { profile().vanishChance }
    public var clashTarget: Int { profile().clashTarget }
    public var reaction: Double { profile().reaction }
    public var think: ClosedRange<Double> { profile().think }
    public var chainChance: Double { profile().chainChance }

    public var nameZH: String {
        switch self {
        case .novice: return "新手"
        case .standard: return "标准"
        case .challenge: return "挑战"
        case .expert: return "高手"
        case .legend: return "传说"
        case .tower: return "无尽塔"
        }
    }

    public var nameEN: String {
        switch self {
        case .novice: return "Novice"
        case .standard: return "Standard"
        case .challenge: return "Challenge"
        case .expert: return "Expert"
        case .legend: return "Legend"
        case .tower: return "Tower"
        }
    }
}

/// What a tier's AI does beyond its numbers.
public enum AIBehaviour: String, CaseIterable, Sendable {
    /// Plays a random playable card when it decides to attack.
    case randomCards
    /// Chains cards off a connecting card.
    case chains
    /// Starts dash-in combo routes as a card ends; tags out of element disadvantages.
    case comboRoutes
    /// Mind game after its own vanish (wait / tap / card / back-dash instead of an instant card).
    case vanishMindGame
    /// Leads with the fighter that beats your lead's element.
    case counterPick
    /// Saves ultimates to finish you (low HP, time running out, or charges piling up).
    case holdUltimateForKill
    /// Learns which card type you use most and vanishes it more often.
    case readsPatterns
    /// Brings custom decks (skill customisation) and full gear.
    case customLoadout

    public var nameZH: String {
        switch self {
        case .randomCards: return "随机出牌"
        case .chains: return "命中后追击连段"
        case .comboRoutes: return "连击路线 · 属性劣势时换人"
        case .vanishMindGame: return "瞬身后博弈（不立刻接卡）"
        case .counterPick: return "按属性克制安排先手"
        case .holdUltimateForKill: return "保留究极用于收割"
        case .readsPatterns: return "学习你的出招习惯，针对性瞬身"
        case .customLoadout: return "使用自定义卡组和满配装备"
        }
    }

    public var nameEN: String {
        switch self {
        case .randomCards: return "Plays cards at random"
        case .chains: return "Chains off connecting cards"
        case .comboRoutes: return "Combo routes; tags out of element disadvantages"
        case .vanishMindGame: return "Mind games after its vanish"
        case .counterPick: return "Leads with an element counter-pick"
        case .holdUltimateForKill: return "Saves ultimates to finish you"
        case .readsPatterns: return "Learns your habits and vanishes them"
        case .customLoadout: return "Custom decks and full gear"
        }
    }
}

/// A tier's full parameter sheet: reflexes, aggression and stat / gear scaling. Shown to the player as-is.
public struct AIProfile: Sendable, Equatable {
    public let difficulty: Difficulty
    public let floor: Int
    /// Chance to vanish an incoming card attack.
    public let vanishChance: Double
    /// Reaction delay before acting on a warning (seconds).
    public let reaction: Double
    /// Pause between decisions while neutral (seconds).
    public let think: ClosedRange<Double>
    /// Chance to chain another card when a card connects.
    public let chainChance: Double
    /// Clash bar value the AI aims to lock at (0…999).
    public let clashTarget: Int
    /// Multiplier on the AI team's HP, attack and defense (level / gear equivalent).
    public let statMultiplier: Double
    /// Gear the stat multiplier stands for (grade + enhancement), for display.
    public let gearZH: String
    public let gearEN: String
    public let behaviours: [AIBehaviour]

    public func has(_ b: AIBehaviour) -> Bool { behaviours.contains(b) }

    public init(_ d: Difficulty, floor: Int = 1) {
        difficulty = d
        self.floor = max(1, floor)
        func mix(_ a: Double, _ b: Double, _ t: Double) -> Double { a + (b - a) * t }
        switch d {
        case .novice:
            vanishChance = 0.25; reaction = 0.32; think = 0.9...1.6; chainChance = 0.3; clashTarget = 550
            statMultiplier = 1.0; gearZH = "无"; gearEN = "None"
            behaviours = [.randomCards]
        case .standard:
            vanishChance = 0.55; reaction = 0.20; think = 0.55...1.1; chainChance = 0.6; clashTarget = 780
            statMultiplier = 1.0; gearZH = "S 级"; gearEN = "S grade"
            behaviours = [.chains]
        case .challenge:
            vanishChance = 0.8; reaction = 0.12; think = 0.3...0.7; chainChance = 0.85; clashTarget = 920
            statMultiplier = 1.2; gearZH = "Z 级 +5"; gearEN = "Z grade +5"
            behaviours = [.chains, .comboRoutes, .vanishMindGame]
        case .expert:
            vanishChance = 0.88; reaction = 0.09; think = 0.25...0.5; chainChance = 0.92; clashTarget = 950
            statMultiplier = 1.5; gearZH = "Z+ 级 +10"; gearEN = "Z+ grade +10"
            behaviours = [.chains, .comboRoutes, .vanishMindGame, .counterPick, .holdUltimateForKill]
        case .legend:
            vanishChance = 0.93; reaction = 0.07; think = 0.2...0.4; chainChance = 0.95; clashTarget = 975
            statMultiplier = 2.0; gearZH = "神级 +15"; gearEN = "Godly +15"
            behaviours = [.chains, .comboRoutes, .vanishMindGame, .counterPick, .holdUltimateForKill, .readsPatterns, .customLoadout]
        case .tower:
            // Floor 1 plays like Expert; reflexes reach Legend by floor 10; stats +10 % per floor (compounding).
            let t = min(1, Double(self.floor - 1) / 9)
            vanishChance = mix(0.88, 0.93, t); reaction = mix(0.09, 0.07, t)
            think = mix(0.25, 0.2, t)...mix(0.5, 0.4, t); chainChance = mix(0.92, 0.95, t)
            clashTarget = Int(mix(950, 975, t))
            statMultiplier = 1.2 * pow(1.1, Double(self.floor - 1))
            gearZH = "随层数提升"; gearEN = "Rises with the floor"
            behaviours = self.floor >= 5
                ? [.chains, .comboRoutes, .vanishMindGame, .counterPick, .holdUltimateForKill, .readsPatterns, .customLoadout]
                : [.chains, .comboRoutes, .vanishMindGame, .counterPick, .holdUltimateForKill]
        }
    }

    /// The AI team's battle stats under this tier.
    public func scaled(_ stats: [FinalStats]) -> [FinalStats] {
        stats.map { s in
            var o = s
            o.hp *= statMultiplier
            o.strikeAtk *= statMultiplier
            o.blastAtk *= statMultiplier
            o.defense *= statMultiplier
            return o
        }
    }

    /// Counter-pick: put the AI fighter whose element beats the player's lead first (order otherwise kept).
    public func ordered(_ team: [FighterDef], against playerLead: FighterDef?) -> [FighterDef] {
        guard has(.counterPick), let lead = playerLead,
              let i = team.firstIndex(where: { $0.element.beats == lead.element }), i > 0 else { return team }
        var t = team
        t.insert(t.remove(at: i), at: 0)
        return t
    }
}

/// Utility-scored decision maker driving one side through the same inputs as a player.
public struct AIController: Sendable {
    public let side: Int
    public var difficulty: Difficulty { didSet { profile = difficulty.profile(floor: floor) } }
    /// Tower floor (only used by `.tower`).
    public var floor: Int { didSet { profile = difficulty.profile(floor: floor) } }
    public private(set) var profile: AIProfile
    /// Pattern reading: how many cards of each kind the opponent has played this battle.
    var seenKinds: [CardKind: Int] = [:]
    var lastSeenAction: Double = -1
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

    public init(side: Int, difficulty: Difficulty, floor: Int = 1) {
        self.side = side
        self.difficulty = difficulty
        self.floor = floor
        profile = difficulty.profile(floor: floor)
    }

    /// Call once per rendered frame after `engine.advance`.
    public mutating func update(_ e: inout BattleEngine, _ events: inout [BattleEvent]) {
        guard !e.over else { return }
        if e.rush == nil { rushDodgeDecided = false }
        observe(e)
        // Clash: lock the bar near the top (better AI waits for a higher value).
        if let c = e.clash {
            if c.scores[side] == nil {
                let v = c.bar(at: e.time)
                let need = profile.clashTarget
                if (v >= need && e.rng.chance(0.35)) || e.time > c.end - 0.3 { e.apply(.clashTap, side: side, events: &events) }
            }
            return
        }
        // Rising Rush: defender guesses after a short "thinking" delay; attacker's pick is random.
        if let r = e.rush {
            // Defender: try to vanish out of the rush before it lands (then no vanish for 3 s).
            if !r.landed, r.attacker != side, !rushDodgeDecided {
                rushDodgeDecided = true
                if e.sides[side].current.vanish >= Tune.vanishCost, e.rng.chance(profile.vanishChance) {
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
                if me.vanish >= Tune.vanishCost && e.rng.chance(vanishChance(e)) {
                    vanishAt = e.time + min(profile.reaction, max(0, lead - 0.05))
                }
            }
        } else {
            decidedThreat = false
        }
        // Tag out when low on HP (or, on Challenge, at an element disadvantage): cover change while being
        // comboed, or a normal switch in neutral.
        let disadvantaged = profile.has(.comboRoutes)
            && Element.matchup(attacker: me.def.element, defender: e.sides[1 - side].current.def.element) == .disadvantage
        if me.hp < me.maxHP * 0.35 || disadvantaged, let mate = bestTeammate(e) {
            let comboed = me.phase == .stunned
            if (comboed && e.rng.chance(profile.has(.comboRoutes) ? 0.04 : 0.015)) || (me.canAct && e.time >= nextThink && e.rng.chance(0.5)) {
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
        if profile.has(.comboRoutes), e.routeOpen(side), freshEnd, e.time > lastChainCheck, e.rng.chance(0.5),
           e.sides[side].ki >= 25, e.apply(.moveForward, side: side, events: &events) {
            routeStart = e.time
            routeStage = 1
            lastChainCheck = e.time + 1
            return
        }
        // Offense: chain off a connecting card.
        if me.phase == .acting, let act = me.action, act.chainable(at: e.time), e.time > lastChainCheck {
            lastChainCheck = act.lastHitTime + 1
            if e.isOpen(1 - side), e.rng.chance(profile.chainChance),
               let slot = bestSlot(&e, chaining: true) {
                e.apply(.play(slot), side: side, events: &events)
            }
            return
        }
        // Ultimate: a charge ready → sometimes open with it (more likely when the opponent is open).
        if e.ultimateReady(side: side), e.time >= nextThink, wantsUltimate(e), e.rng.chance(e.isOpen(1 - side) ? 0.5 : 0.15) {
            if e.apply(.ultimate, side: side, events: &events) {
                nextThink = e.time + 1
                return
            }
        }
        guard me.canAct, e.time >= nextThink else { return }
        nextThink = e.time + profile.think.lowerBound + e.rng.unit() * (profile.think.upperBound - profile.think.lowerBound)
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
        // Lower tiers just hit back straight away.
        guard profile.has(.vanishMindGame) else {
            postVanishPlan = .card
            postVanishUntil = e.time + 0.05
            return
        }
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
    /// Vanish chance against the incoming card: pattern readers add up to +7 % on the card type you play most.
    func vanishChance(_ e: BattleEngine) -> Double {
        var p = profile.vanishChance
        if profile.has(.readsPatterns), let kind = e.sides[1 - side].current.action?.card?.kind,
           let top = seenKinds.max(by: { $0.value < $1.value }), top.key == kind, top.value >= 3 {
            p = min(0.97, p + 0.07)
        }
        return p
    }

    /// Ultimate timing. Tiers that hold it for the kill fire when it can finish (target low), when charges pile up,
    /// or when time is running out; others use it whenever it's ready.
    func wantsUltimate(_ e: BattleEngine) -> Bool {
        guard profile.has(.holdUltimateForKill) else { return true }
        let t = e.sides[1 - side].current
        let lastFighter = e.sides[1 - side].team.filter { !$0.isKO }.count == 1
        return t.hp <= t.maxHP * (lastFighter ? 0.5 : 0.4) || e.ultimatesLeft(side: side) >= 2 || e.time > Tune.battleTime - 25
    }

    /// Pattern reading: count the opponent's cards by type (each action once).
    mutating func observe(_ e: BattleEngine) {
        guard profile.has(.readsPatterns), let act = e.sides[1 - side].current.action, act.start != lastSeenAction,
              let kind = act.card?.kind else { return }
        lastSeenAction = act.start
        seenKinds[kind, default: 0] += 1
    }

    func bestSlot(_ e: inout BattleEngine, chaining: Bool) -> Int? {
        // Novice: any playable card at random half the time.
        if profile.has(.randomCards), e.rng.chance(0.5) {
            let playable = (0..<4).filter { e.canPlay(side: side, slot: $0) }
            if !playable.isEmpty { return playable[e.rng.int(playable.count)] }
        }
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
