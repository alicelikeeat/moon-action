/// A card (or basic attack) in progress.
public struct Action: Sendable, Equatable {
    public let card: ArtsCard?          // nil = basic attack
    public let kind: HitKind
    public let start: Double
    /// Strike / special: impact times. Blast: shot release times.
    public let times: [Double]
    public internal(set) var done = 0
    public let end: Double
    public let dashUntil: Double
    public let comboIndex: Int
    public let perHit: Double
    public let armor: Bool
    public let bonus: Double
    public internal(set) var counted = false
    public internal(set) var warned = false
    /// Extra damage multiplier for this card (ultimate-count scaling).
    public internal(set) var damageScale: Double = 1

    public var lastHitTime: Double { times.last ?? start }
    public var isProjectile: Bool { kind == .blast || (kind == .basic && card?.kind == .blast) }
    /// The next card can be chained once the last hit has gone out (recovery is cancelable).
    public func chainable(at t: Double) -> Bool { card != nil && t >= lastHitTime }
}

/// An energy shot in flight.
public struct Shot: Sendable, Equatable {
    public let owner: Int
    public let target: Int
    public let arrive: Double
    public let power: Double
    public let kind: HitKind
    public let heavy: Bool
    public let comboIndex: Int
    public let index: Int
    public let fromCard: Bool
    /// The whole card's multiplier (for the per-card defense subtraction).
    public let cardTotal: Double
    public internal(set) var warned = false
}

extension BattleEngine {
    static let strikeReach = 2.6
    static let strikeStand = 1.6
    static let shotSpeed = 28.0
    static let critChance = 0.08
    static let orbChance = 0.3

    // MARK: Hand

    mutating func drawCard(_ s: Int) -> HandCard {
        if sides[s].deck.isEmpty {
            var d = sides[s].current.def.deck + sides[s].current.def.deck
            for i in stride(from: d.count - 1, to: 0, by: -1) { d.swapAt(i, rng.int(i + 1)) }
            sides[s].deck = d
        }
        let c = sides[s].deck.removeLast()
        defer { nextCardID += 1 }
        return HandCard(id: nextCardID, card: c, orb: rng.chance(Self.orbChance))
    }

    mutating func fillHand(_ s: Int) {
        for i in 0..<4 where sides[s].hand[i] == nil {
            sides[s].hand[i] = drawCard(s)
            sides[s].refillAt[i] = nil
        }
    }

    /// New fighter in: fresh deck and hand.
    mutating func refreshHand(_ s: Int) {
        sides[s].deck = []
        sides[s].hand = [nil, nil, nil, nil]
        fillHand(s)
    }

    mutating func refillHand(_ s: Int, _ events: inout [BattleEvent]) {
        var changed = false
        for i in 0..<4 {
            if let at = sides[s].refillAt[i], time >= at {
                sides[s].hand[i] = drawCard(s)
                sides[s].refillAt[i] = nil
                changed = true
            }
        }
        if changed { events.append(.handChanged(side: s)) }
    }

    func drawDelay(_ s: Int) -> Double {
        sides[s].current.def.drawSpeed * (time < sides[s].fastDrawUntil ? 0.5 : 1)
    }

    /// Ki the card costs this side right now.
    public func cost(of card: ArtsCard, side s: Int) -> Double {
        Double(max(0, card.cost - (card.kind == .blast ? sides[s].current.def.blastDiscount : 0)))
    }

    /// Can the card in `slot` be played right now (Ki, state, chain window)?
    public func canPlay(side s: Int, slot: Int) -> Bool {
        guard !over, slot >= 0, slot < 4, let hc = sides[s].hand[slot] else { return false }
        let f = sides[s].current
        let chaining = f.phase == .acting && (f.action?.chainable(at: time) ?? false)
        return (f.canAct || chaining) && time >= f.cardLockUntil && sides[s].ki >= cost(of: hc.card, side: s)
    }

    /// Test / ability hook: put a specific card in a hand slot.
    public mutating func setHand(side s: Int, slot: Int, card: ArtsCard, orb: Bool = false) {
        sides[s].hand[slot] = HandCard(id: nextCardID, card: card, orb: orb)
        sides[s].refillAt[slot] = nil
        nextCardID += 1
    }

    // MARK: Playing cards

    mutating func playCard(_ s: Int, slot: Int, _ events: inout [BattleEvent]) -> Bool {
        guard canPlay(side: s, slot: slot), let hc = sides[s].hand[slot] else { return false }
        let card = hc.card
        sides[s].ki -= cost(of: card, side: s)
        sides[s].hand[slot] = nil
        sides[s].refillAt[slot] = time + drawDelay(s)
        if hc.orb { sides[s].orbs = min(7, sides[s].orbs + 1) }
        return performCard(s, card, &events)
    }

    /// Ultimate button: the active fighter spends a charge (start 1, +1 per teammate KO) once its ability unlocks.
    public func ultimateReady(side s: Int) -> Bool {
        let f = sides[s].current
        guard !over, clash == nil, rush == nil, f.ultCharges > 0, !f.isKO,
              battleElapsed >= f.def.ability.unlockTime,
              sides[s].ki >= cost(of: f.def.ultimate, side: s), time >= f.cardLockUntil else { return false }
        let chaining = f.phase == .acting && (f.action?.chainable(at: time) ?? false)
        return f.canAct || chaining
    }

    mutating func playUltimate(_ s: Int, _ events: inout [BattleEvent]) -> Bool {
        guard ultimateReady(side: s) else { return false }
        let card = sides[s].current.def.ultimate
        sides[s].current.ultCharges -= 1
        sides[s].ki -= cost(of: card, side: s)
        return performCard(s, card, &events)
    }

    /// Ultimate-count scaling: every ultimate the side uses this match (button or main-ability card) is counted;
    /// with 3 fighters alive the 4th onwards deals half damage, with 2 alive the 7th onwards, with 1 alive none.
    public func ultimateScale(side s: Int, ordinal n: Int) -> Double {
        let alive = sides[s].team.filter { !$0.isKO }.count
        switch alive {
        case 3...: return n >= feel.ultHalfFrom3 ? 0.5 : 1
        case 2: return n >= feel.ultHalfFrom2 ? 0.5 : 1
        default: return 1
        }
    }

    /// Start a card (hand or ultimate button).
    mutating func performCard(_ s: Int, _ card: ArtsCard, _ events: inout [BattleEvent]) -> Bool {
        var ultScale = 1.0
        if card.kind == .ultimate {
            sides[s].ultimatesUsed += 1
            ultScale = ultimateScale(side: s, ordinal: sides[s].ultimatesUsed)
            events.append(.ultimateCount(side: s, ordinal: sides[s].ultimatesUsed, scale: ultScale))
        }
        let d = 1 - s
        let comboIndex = isOpen(d) ? sides[s].comboCards + 1 : 1
        events.append(.cardPlayed(side: s, card: card, comboIndex: comboIndex))
        gaugeOnCardPlayed(s, card, &events)
        events.append(.handChanged(side: s))
        var f = sides[s].current
        f.action = nil
        switch card.kind {
        case .strike:
            let bonus = f.nextStrikeBonus
            f.nextStrikeBonus = 0
            let dash = gap > 1.9 ? min(0.45, max(0.08, (gap - Self.strikeStand) / 30)) : 0
            if dash > 0 {
                moveGap(to: Self.strikeStand, over: dash)
                events.append(.dash(side: s, duration: dash))
            }
            // DBL strike rush: startup after the dash in, then quick hits 6 frames apart (frame data in `feel`).
            let fp = feel.profile(.strike)
            let times = feel.strikeOffsets(hits: card.hits).map { time + dash + fp.startupTime + $0 }
            f.action = Action(card: card, kind: .strike, start: time, times: times, end: times.last! + fp.recoveryTime,
                              dashUntil: time + dash, comboIndex: comboIndex, perHit: card.power / Double(max(1, card.hits)),
                              armor: card.superArmor, bonus: bonus)
        case .blast:
            let fp = feel.profile(.blast)
            let times = (0..<max(1, card.hits)).map { time + fp.startupTime + Double($0) * fp.intervalTime }
            f.action = Action(card: card, kind: .blast, start: time, times: times, end: times.last! + fp.recoveryTime,
                              dashUntil: 0, comboIndex: comboIndex, perHit: card.power / Double(max(1, card.hits)),
                              armor: false, bonus: 0)
        case .special, .ultimate:
            // Cinematic freeze (cut-in) + the special's own startup frames.
            let fp = feel.profile(.special)
            // The cut-in banner plays first, then the move's own animation.
            let startup = card.kind == .ultimate ? 1.15 : 0.8
            cinematicUntil = time + startup
            events.append(.cinematic(side: s, card: card))
            // Ultimates play a staged sequence (rush, launch, air slam, finisher): hits follow its timeline.
            let times = card.kind == .ultimate
                ? feel.ultimateOffsets(hits: max(1, card.hits)).map { time + startup + $0 }
                : (0..<max(1, card.hits)).map { time + startup + Double($0) * fp.intervalTime }
            f.action = Action(card: card, kind: card.kind == .ultimate ? .ultimate : .special, start: time, times: times,
                              end: times.last! + fp.recoveryTime, dashUntil: 0, comboIndex: comboIndex,
                              perHit: card.power / Double(max(1, card.hits)), armor: true, bonus: 0, damageScale: ultScale)
        case .support:
            sides[s].current = f
            applySupport(s, card.support, &events)
            f = sides[s].current
            f.phase = .acting
            f.phaseUntil = time + 0.35
            sides[s].current = f
            return true
        }
        f.phase = .acting
        f.phaseUntil = f.action?.end ?? time
        sides[s].current = f
        resolveRoute(s, card: card, action: f.action, &events)
        // Chaining keeps the defender locked through the new card's startup.
        if isOpen(d), let first = f.action?.times.first {
            let impact = card.kind == .blast ? first + gap / Self.shotSpeed : first
            sides[d].current.phaseUntil = max(sides[d].current.phaseUntil, impact + 0.05)
        }
        return true
    }

    mutating func applySupport(_ s: Int, _ effect: SupportEffect?, _ events: inout [BattleEvent]) {
        guard let effect else { return }
        var f = sides[s].current
        switch effect {
        case .kiCharge(let ki, let bonus):
            sides[s].ki = min(Tune.kiMax, sides[s].ki + ki)
            f.nextStrikeBonus = bonus
        case .shield(let r, let duration):
            f.shieldUntil = time + duration
            f.shieldReduction = r
            if gap < Tune.closeMax { moveGap(to: Tune.zoneGap[.mid] ?? 6.2, over: 0.25) }
        case .vanishRefill(let x):
            f.vanish = min(Tune.vanishMax, f.vanish + Tune.vanishMax * x)
        case .teamHeal(let x):
            sides[s].current = f
            for i in sides[s].team.indices where !sides[s].team[i].isKO {
                let m = sides[s].team[i].maxHP
                sides[s].team[i].hp = min(m, sides[s].team[i].hp + m * x)
            }
            f = sides[s].current
        case .freezeCounter(let window, let stun):
            f.counterUntil = time + window
            f.counterStun = stun
        case .kiCoverNull(let ki, let duration):
            sides[s].ki = min(Tune.kiMax, sides[s].ki + ki)
            sides[s].coverNullUntil = time + duration
        case .gravityBind(let duration):
            moveGap(to: Tune.zoneGap[.close] ?? 2.2, over: 0.25)
            sides[s].current = f
            applyStun(side: 1 - s, duration: duration, &events)
            f = sides[s].current
        case .kiBurst(let ki):
            sides[s].ki = min(Tune.kiMax, sides[s].ki + ki)
            let o = 1 - s
            sides[o].current.nextStrikeBonus = 0
            sides[o].current.shieldUntil = 0
            sides[o].current.damageBonus = 0
            sides[o].current.armorUntil = 0
        }
        sides[s].current = f
        events.append(.support(side: s, effect: effect))
    }

    // MARK: Basic attack (tap)

    mutating func basicAttack(_ s: Int, _ events: inout [BattleEvent]) -> Bool {
        var f = sides[s].current
        guard f.canAct else { return false }
        let fp = feel.profile(.tap)
        if zone == .close {
            let times = (0..<3).map { time + fp.startupTime + Double($0) * fp.intervalTime }
            f.action = Action(card: nil, kind: .basic, start: time, times: times, end: times.last! + fp.recoveryTime,
                              dashUntil: 0, comboIndex: 1, perHit: 0.55 / 3, armor: false, bonus: 0)
        } else {
            let pseudo = ArtsCard(id: "basic.shot", en: "Ki Shot", zh: "试探气弹", kind: .blast, cost: 0, power: 0.5, hits: 1)
            f.action = Action(card: pseudo, kind: .basic, start: time, times: [time + fp.startupTime],
                              end: time + fp.startupTime + fp.recoveryTime + 0.1,
                              dashUntil: 0, comboIndex: 1, perHit: 0.5, armor: false, bonus: 0)
        }
        f.phase = .acting
        f.phaseUntil = f.action!.end
        sides[s].current = f
        return true
    }

    // MARK: Vanish / sidestep

    /// Specials and ultimates can't be vanished / auto-evaded.
    public func undodgeableThreat(on s: Int) -> Bool {
        guard let act = sides[1 - s].current.action, act.done < act.times.count else { return false }
        return act.kind == .special || act.kind == .ultimate
    }

    /// Vanish out of a Rising Rush (before it lands): it misses, but the dodger can't vanish for a while.
    mutating func dodgeRush(_ s: Int, _ events: inout [BattleEvent]) -> Bool {
        guard let r = rush else { return false }
        var f = sides[s].current
        guard f.vanish >= Tune.vanishCost, time >= f.vanishLockUntil, !f.isKO else { return false }
        f.vanish -= Tune.vanishCost
        f.invulnUntil = max(f.invulnUntil, r.impact + 0.1)
        f.vanishLockUntil = time + feel.rushDodgeVanishLock
        sides[s].current = f
        events.append(.vanished(side: s))
        events.append(.rushDodged(side: s, until: f.vanishLockUntil))
        return true
    }

    /// Soonest incoming card impact on side `s` (seconds from now), if any.
    public func incomingThreat(on s: Int) -> Double? {
        var best: Double?
        if let r = rush, r.attacker == 1 - s, !r.landed { best = max(0, r.impact - time) }
        let a = sides[1 - s].current
        if let act = a.action, act.card != nil, !act.isProjectile, act.done < act.times.count {
            best = act.times[act.done] - time
        }
        for sh in shots where sh.target == s && sh.fromCard {
            let lead = sh.arrive - time
            if best == nil || lead < best! { best = lead }
        }
        return best.map { max(0, $0) }
    }

    mutating func sidestep(_ s: Int, dir: Int, _ events: inout [BattleEvent]) -> Bool {
        var f = sides[s].current
        // Tap cancel: from `cancelFrom` frames after a basic hit lands, the recovery cancels into a side-step / vanish.
        let tp = feel.profile(.tap)
        if f.phase == .acting, let act = f.action, act.kind == .basic, act.done > 0, let from = tp.cancelFrom,
           time >= act.times[act.done - 1] + MoveFrameProfile.seconds(from) {
            f.action = nil
            f.phase = .idle
            sides[s].current = f
        }
        if routeOpen(s) {
            // Side-step combo route: arc around the stunned opponent (no vanish needed).
            noteRouteStep(s, .side)
            f.action = nil
            f.phase = .moving
            f.pendingRecovery = 0
            let len = MoveFrameProfile.seconds(feel.sideStepFrames)
            f.phaseUntil = time + len
            f.sideStepUntil = time + len
            sides[s].current = f
            events.append(.sidestep(side: s, dir: dir))
            return true
        }
        guard f.canAct else { return false }
        if let lead = incomingThreat(on: s), lead <= Tune.warningWindow.upperBound, f.vanish >= Tune.vanishCost,
           time >= f.vanishLockUntil, !undodgeableThreat(on: s) {
            let perfect = lead <= feel.perfectVanishWindow
            // Vanishing step: blink behind the attack, the attacker whiffs and is left open.
            f.vanish -= Tune.vanishCost
            f.phase = .vanishing
            f.phaseUntil = time + 0.35
            f.invulnUntil = time + feel.vanishInvuln
            f.action = nil
            if f.def.has(.vanishCrit) { f.guaranteedCrit = true }
            sides[s].current = f
            let a = 1 - s
            if let act = sides[a].current.action, !act.isProjectile, act.card != nil {
                // Whiff: the attacker isn't frozen — for a moment they can't play cards but can still tap or vanish
                // back, so the exchange after a vanish is a read: a tap beats a strike card's startup, a strike card
                // beats a blast's startup, a vanish beats anything.
                var at = sides[a].current
                at.action = nil
                at.phase = .idle
                at.cardLockUntil = time + Tune.whiffCardLock + (perfect ? feel.perfectVanishPunish : 0)
                sides[a].current = at
                events.append(.whiff(side: a))
            }
            if perfect {
                // Perfect vanish: the attacker cannot vanish back during the punish window.
                sides[a].current.vanishLockUntil = time + Tune.whiffCardLock + feel.perfectVanishPunish
                sides[a].current.cardLockUntil = max(sides[a].current.cardLockUntil, time + Tune.whiffCardLock + feel.perfectVanishPunish)
            }
            shots.removeAll { $0.target == s && $0.fromCard }
            events.append(.vanished(side: s))
            if perfect {
                events.append(.perfectVanish(side: s))
                // The attacker reels: a short light hitstun (cover change only) — a free punish window.
                stun(side: a, until: time + feel.perfectVanishStagger, type: .light)
            }
            vanishRewards(s, perfect: perfect, &events)
            return true
        }
        f.phase = .moving
        f.pendingRecovery = 0
        f.phaseUntil = time + 0.25
        sides[s].current = f
        events.append(.sidestep(side: s, dir: dir))
        return true
    }

    /// Ki / HP / gauge rewards of a successful vanish; a full counter gauge turns it into a counter-attack.
    mutating func vanishRewards(_ s: Int, perfect: Bool, _ events: inout [BattleEvent]) {
        let ki = perfect ? feel.perfectVanishKi : feel.vanishKi
        var f = sides[s].current
        let heal = min(f.maxHP - f.hp, f.maxHP * (perfect ? feel.perfectVanishHeal : feel.vanishHeal))
        f.hp += max(0, heal)
        if perfect { f.vanish = min(Tune.vanishMax, f.vanish + feel.perfectVanishRefund) }
        f.counterGauge = min(feel.counterMax, f.counterGauge + (perfect ? 2 : 1))
        let counter = f.counterGauge
        sides[s].current = f
        sides[s].ki = min(Tune.kiMax, sides[s].ki + ki)
        events.append(.vanishReward(side: s, ki: ki, heal: max(0, heal), counter: counter))
        guard counter >= feel.counterMax else { return }
        // Vanish counter: from behind, a heavy strike that knocks the attacker away and opens a combo.
        sides[s].current.counterGauge = 0
        events.append(.vanishCounter(side: s))
        landHit(attacker: s, kind: .strike, power: feel.counterPower, heavy: true, index: 0, comboIndex: 1, bonus: 0,
                cardTotal: feel.counterPower, &events)      // heavy → knocked away to mid range (finisher rule)
    }

    // MARK: Simulation of attacks

    mutating func stepActions(_ events: inout [BattleEvent]) {
        for s in 0..<2 {
            guard var act = sides[s].current.action, sides[s].current.phase == .acting else { continue }
            while act.done < act.times.count && time >= act.times[act.done] {
                let i = act.done
                act.done += 1
                sides[s].current.action = act
                let last = act.done == act.times.count
                if act.isProjectile, act.kind == .blast,
                   let k = shots.firstIndex(where: { $0.owner == 1 - s && $0.fromCard && $0.kind == .blast && $0.arrive > time }) {
                    // Blasts released at the same time cancel each other shot for shot (extra shots fly on).
                    let other = shots.remove(at: k)
                    // The enemy shot has covered `travelled` of the gap from its owner; the two meet halfway between
                    // our hand and it.
                    let travelled = 1 - max(0, other.arrive - time) / max(0.05, gap / Self.shotSpeed)
                    events.append(.shotsCancelled(side: s, meet: max(0.1, min(0.9, (1 - travelled) / 2))))
                } else if act.isProjectile {
                    let travel = max(0.05, gap / Self.shotSpeed)
                    let big = act.card?.hits == 1 && act.kind == .blast
                    shots.append(Shot(owner: s, target: 1 - s, arrive: time + travel, power: act.perHit,
                                      kind: act.kind, heavy: last && act.kind == .blast, comboIndex: act.comboIndex,
                                      index: i, fromCard: act.kind == .blast, cardTotal: act.card?.power ?? act.perHit))
                    events.append(.shotFired(side: s, travel: travel, big: big))
                } else {
                    events.append(.swing(side: s, kind: act.kind, hitIndex: i, heavy: last && act.kind != .basic))
                    strikeLands(s, act, index: i, last: last, &events)
                }
                guard let a2 = sides[s].current.action else { break }   // interrupted (countered / KO)
                act = a2
            }
        }
    }

    mutating func strikeLands(_ s: Int, _ act: Action, index i: Int, last: Bool, _ events: inout [BattleEvent]) {
        let d = 1 - s
        let t = sides[d].current
        // Specials / ultimates can't be dodged: they hit through a vanish (not through a knockdown on the ground).
        let undodgeable = act.kind == .special || act.kind == .ultimate
        guard !t.isKO, (undodgeable && t.hitstun != .down) || (time >= t.invulnUntil && t.phase != .vanishing) else { return }
        // Attack tracking: committed melee hits home in instead of whiffing.
        if act.kind == .strike || act.kind == .basic, gap > Self.strikeReach {
            if gap > Self.strikeReach + 3 { return }
            moveGap(to: Self.strikeStand, over: 0.04)
            gap = Self.strikeStand
        }
        landHit(attacker: s, kind: act.kind, power: act.perHit * (last && act.kind != .basic ? 1.3 : 1),
                heavy: last && act.kind != .basic, index: i, comboIndex: act.comboIndex, bonus: act.bonus,
                cardTotal: act.card?.power ?? act.perHit * Double(act.times.count), scale: act.damageScale, &events)
    }

    mutating func stepShots(_ events: inout [BattleEvent]) {
        guard !shots.isEmpty else { return }
        var remaining: [Shot] = []
        for sh in shots {
            guard time >= sh.arrive else { remaining.append(sh); continue }
            let t = sides[sh.target].current
            if t.isKO || time < t.invulnUntil || t.phase == .vanishing { continue }
            if let act = t.action, t.phase == .acting {
                // Super-armored strikes plow through blasts; any card attack shrugs off basic shots.
                if act.kind == .strike && act.armor && act.done == 0 {
                    events.append(.armorBreak(side: sh.target))
                    triggerHitstop(.special, &events)
                    continue
                }
                if sh.kind == .basic && act.card != nil && act.kind != .basic { continue }
            }
            landHit(attacker: sh.owner, kind: sh.kind, power: sh.power, heavy: sh.heavy, index: sh.index,
                    comboIndex: sh.comboIndex, bonus: 0, cardTotal: sh.cardTotal, &events)
        }
        shots = remaining
    }

    /// Warn the defender 0.35–0.5 s before a card attack lands ("!").
    mutating func stepWarnings(_ events: inout [BattleEvent]) {
        let lead = Tune.warningWindow.upperBound
        for s in 0..<2 {
            let d = 1 - s
            if var act = sides[s].current.action, act.card != nil, act.kind != .basic, !act.isProjectile, !act.warned,
               act.done < act.times.count, act.times[act.done] - time <= lead {
                act.warned = true
                sides[s].current.action = act
                events.append(.warning(side: d, lead: act.times[act.done] - time))
            }
        }
        var warnedTargets = Set<Int>()
        for i in shots.indices where shots[i].fromCard && !shots[i].warned && shots[i].arrive - time <= lead {
            for j in shots.indices where shots[j].owner == shots[i].owner { shots[j].warned = true }
            if !warnedTargets.contains(shots[i].target) {
                warnedTargets.insert(shots[i].target)
                events.append(.warning(side: shots[i].target, lead: shots[i].arrive - time))
            }
        }
    }

    // MARK: Hits

    mutating func landHit(attacker s: Int, kind: HitKind, power: Double, heavy: Bool, index: Int, comboIndex: Int,
                          bonus: Double, cardTotal: Double = 0, scale: Double = 1, _ events: inout [BattleEvent]) {
        let d = 1 - s
        var t = sides[d].current
        var a = sides[s].current
        // Counter stance (green card): negate the hit and freeze the attacker.
        if time < t.counterUntil && kind != .basic {
            t.counterUntil = 0
            sides[d].current = t
            stun(side: s, until: time + t.counterStun, type: .stun)
            shots.removeAll { $0.owner == s }
            events.append(.countered(side: d))
            return
        }
        let crit = a.guaranteedCrit || rng.chance(Self.critChance)
        if a.guaranteedCrit {
            a.guaranteedCrit = false
            sides[s].current = a
        }
        if gaugeDefends(defender: d, kind: kind, &events) { return }
        let reduction = time < t.shieldUntil ? t.shieldReduction : 0
        // Interrupt: a card attack caught before its first hit is cancelled (unless super-armored).
        let interruptedCard = t.action.map { $0.card != nil && $0.done == 0 && $0.kind != .basic } ?? false
        // Light hitstun for an opening basic jab, combo stun inside a string, heavy knockback on the final hit.
        let stunType: Hitstun = time < t.armorUntil ? .none
            : (heavy ? .heavy : (kind == .basic && sides[s].comboHits == 0 ? .light : .combo))
        let melee = kind == .strike || kind == .basic
        // Strikes / basic melee use strike attack, blasts use blast attack, specials and ultimates the higher one.
        let base = kind == .blast ? a.stats.blastAtk : (melee ? a.stats.strikeAtk : max(a.stats.strikeAtk, a.stats.blastAtk))
        let atk = base * (1 + a.statBonus)
        var up = a.stats.damageUp + a.damageBonus + bonus + sides[s].teamDamageBonus(at: time) + gaugeDamageBonus(s)
        if kind == .special { up += a.stats.specialDamageUp + (a.overload ? 0.2 : 0) }
        if kind == .ultimate { up += a.stats.ultimateDamageUp }
        // Per-hit share of the whole card's layered damage (defense is subtracted once per card).
        let cardMultiplier = max(power, cardTotal)
        let whole = CombatMath.damage(attack: atk, cardMultiplier: cardMultiplier, defense: t.stats.defense * (1 + t.statBonus),
                                      damageUp: up, damageCut: t.stats.damageCut + reduction,
                                      attacker: a.def.element, defender: t.def.element, cardIndex: comboIndex,
                                      comboHit: sides[s].comboHits + 1, crit: crit, variance: CombatMath.varianceRange.lowerBound + rng.unit() * 0.06)
        var dmg = max(1, (whole * power / cardMultiplier * scale).rounded())
        // Specials can't KO: at most down to 1 HP.
        if kind == .special { dmg = min(dmg, max(0, t.hp - 1)) }
        if kind != .basic, var act = sides[s].current.action, !act.counted {
            act.counted = true
            sides[s].current.action = act
            sides[s].comboCards += 1
        }
        sides[s].comboHits += 1
        let reaction: HitReactionState = heavy && (kind == .special || kind == .ultimate) ? .groundBounce
            : (heavy ? .knockbackSpin : (kind == .blast ? .blastStagger : .flinchLight))
        events.append(.hit(HitInfo(attacker: s, kind: kind, damage: dmg, crit: crit,
                                   matchup: Element.matchup(attacker: a.def.element, defender: t.def.element),
                                   heavy: heavy, hitIndex: index, comboHits: sides[s].comboHits, stun: stunType,
                                   reaction: reaction)))
        triggerHitstop(kind == .special || kind == .ultimate ? .special : (heavy ? .heavy : (kind == .strike ? .medium : .light)), &events)
        if reduction > 0 { events.append(.shieldBlocked(side: d)) }
        // Hit-lock: the defender cannot act or vanish until the combo ends.
        if stunType != .none {
            if interruptedCard { events.append(.interrupted(side: d, by: kind)) }
            // Combo compensation: long strings lock a little less per hit (never below the floor).
            let scale = stunType == .combo ? feel.stunScale(comboHits: sides[s].comboHits) : 1
            stun(side: d, until: time + stunType.duration * scale, type: stunType)
            shots.removeAll { $0.owner == d }
            if heavy {
                // Finisher knockback: the defender is blown away (fast launch, sliding stop). A strike / blast rush
                // ends with the fighters clearly apart at mid range; specials / ultimates blow them to long range.
                // Chasing it down is the attacker's next card (a dash in).
                let far = kind == .special || kind == .ultimate
                moveGap(to: far ? (Tune.zoneGap[.long] ?? 12) : (Tune.zoneGap[.mid] ?? 6.5), over: 0.4, easeOut: true)
            }
        }
        gaugeOnHitTaken(d, &events)
        events += damage(dmg, to: d)
        if sides[d].current.isKO { triggerHitstop(.special, &events) }
        checkLegendaryFinish(attacker: s, kind: kind, &events)
    }

    /// Start a hit stop of `level` (the strongest wins); reported only when the game runs with hit stop on.
    mutating func triggerHitstop(_ level: HitstopLevel, _ events: inout [BattleEvent]) {
        guard hitstopEnabled else { return }
        let before = hitstop.remaining
        hitstop.trigger(level, duration: feel.hitstop(level))
        if hitstop.remaining > before { events.append(.hitstop(level: level, duration: hitstop.remaining)) }
    }
}
