/// Damage descriptions for every skill, computed from the same layered formula the battle uses
/// (`CombatMath.damage`, attack stat choice and damage-up stacking as in `BattleEngine.landHit`), so the numbers on a
/// card can never drift from what it actually does.
public enum SkillInfo {
    /// Which attack stat a card uses.
    public enum AttackStat: String, Sendable { case strike, blast, higher }

    /// Rules that change how a card's damage works, shown under its numbers.
    public enum Note: Sendable, Equatable {
        case superArmor                 // breaks through blasts during its dash
        case cannotKO                   // specials leave at least 1 HP
        case undodgeable                // specials / ultimates can't be vanished
        case ultimateCountScaling       // later ultimates in a match can be halved while teammates live
        case comboScaling               // later cards / hits in a combo deal less
        case support(SupportEffect)     // green card effect (no damage)
    }

    public struct Breakdown: Sendable, Equatable {
        public let card: ArtsCard
        public let attackStat: AttackStat
        /// Attack value used (after the card's stat choice).
        public let attack: Double
        /// Whole-card multiplier and its split over the hits.
        public let multiplier: Double
        public let hits: Int
        public var perHitMultiplier: Double { hits > 0 ? multiplier / Double(hits) : 0 }
        /// Total damage-up applied (team / gear / special or ultimate bonus).
        public let damageUp: Double
        /// Defense of the reference target and the raw value ATK × multiplier − DEF × 0.55.
        public let targetDefense: Double
        public let raw: Double
        /// Whole-card damage as the first card of a combo, no crit, no variance:
        public let neutral: Int          // same / neutral element
        public let advantage: Int        // into the element it beats (×1.5)
        public let disadvantage: Int     // into the element that beats it (×0.7)
        public let critical: Int         // neutral, critical (×1.25)
        /// Damage per hit (neutral) and as a fraction of the target's HP.
        public var perHit: Int { hits > 0 ? neutral / hits : 0 }
        public let targetHP: Double
        public var hpShare: Double { targetHP > 0 ? Double(neutral) / targetHP : 0 }
        public let notes: [Note]
    }

    /// Chance for any hit to be critical.
    public static var critChance: Double { BattleEngine.critChance }

    /// Describe `card` for a fighter with `attacker` stats hitting a target with `target` stats.
    public static func breakdown(_ card: ArtsCard, attacker: FinalStats, target: FinalStats) -> Breakdown {
        let stat: AttackStat = card.kind == .blast ? .blast : (card.kind == .strike ? .strike : .higher)
        let atk: Double
        switch stat {
        case .strike: atk = attacker.strikeAtk
        case .blast: atk = attacker.blastAtk
        case .higher: atk = max(attacker.strikeAtk, attacker.blastAtk)
        }
        var up = attacker.damageUp
        if card.kind == .special { up += attacker.specialDamageUp }
        if card.kind == .ultimate { up += attacker.ultimateDamageUp }
        let mult = card.power
        func dmg(_ a: Element, _ d: Element, crit: Bool = false) -> Int {
            guard mult > 0 else { return 0 }
            return Int(CombatMath.damage(attack: atk, cardMultiplier: mult, defense: target.defense, damageUp: up,
                                         damageCut: target.damageCut, attacker: a, defender: d, crit: crit))
        }
        var notes: [Note] = []
        if let s = card.support { notes.append(.support(s)) }
        if card.superArmor { notes.append(.superArmor) }
        if card.kind == .special { notes += [.cannotKO, .undodgeable] }
        if card.kind == .ultimate { notes += [.undodgeable, .ultimateCountScaling] }
        if mult > 0 { notes.append(.comboScaling) }
        return Breakdown(
            card: card, attackStat: stat, attack: atk, multiplier: mult, hits: card.hits, damageUp: up,
            targetDefense: target.defense, raw: mult > 0 ? max(1, atk * mult - target.defense * 0.55) : 0,
            neutral: dmg(.red, .red), advantage: dmg(.red, .yel), disadvantage: dmg(.yel, .red),
            critical: dmg(.red, .red, crit: true), targetHP: target.hp, notes: notes)
    }

    /// Reference target for descriptions: the roster's average fighter at the same level / stars, no gear.
    public static func referenceTarget(level: Int, stars: Int) -> FinalStats {
        let all = FighterRoster.all.map { Progression.baseStats($0, level: level, stars: stars) }
        let n = Double(max(1, all.count))
        return FinalStats(hp: all.map(\.hp).reduce(0, +) / n, strikeAtk: all.map(\.strikeAtk).reduce(0, +) / n,
                          blastAtk: all.map(\.blastAtk).reduce(0, +) / n, defense: all.map(\.defense).reduce(0, +) / n)
    }

    /// Every skill of a fighter (deck cards, ultimate) with its breakdown, for a loadout against the reference target.
    public static func skills(of loadout: FighterLoadout) -> [Breakdown] {
        let me = TeamBuild.finalStats(team: [loadout])[0]
        let target = referenceTarget(level: loadout.level, stars: loadout.stars)
        var seen = Set<String>()
        let cards = (loadout.def.deck + [loadout.def.ultimate]).filter { seen.insert($0.id).inserted }
        return cards.map { breakdown($0, attacker: me, target: target) }
    }
}
