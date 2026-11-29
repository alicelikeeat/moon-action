import Foundation

/// A player-created fighter. Everything the battle needs (stats, deck, ultimate, ability, gauge, cover, Z ability)
/// is generated from these few choices, balanced against the built-in roster of the same rarity.
public struct CustomFighterSpec: Codable, Sendable, Equatable, Identifiable {
    public enum Role: String, Codable, Sendable, CaseIterable {
        case balanced, striker, shooter, tank, support
        public var nameZH: String {
            switch self {
            case .balanced: return "均衡"
            case .striker: return "近战打击"
            case .shooter: return "远程射击"
            case .tank: return "坚韧防御"
            case .support: return "辅助"
            }
        }
    }

    public var id: String
    public var nameZH: String
    public var nameEN: String
    public var title: String
    public var element: Element
    public var rarity: Rarity
    public var role: Role
    /// Move style key used by the app (boxer / kicker / brawler / artist / dancer).
    public var moveStyle: String
    /// Built-in look to use when no 3D model is imported for this fighter (app model id).
    public var lookTemplate: String
    public var tags: [Tag]
    /// Victory animation key chosen in the app (nil = picked automatically).
    public var victory: String?

    public init(id: String, nameZH: String, nameEN: String = "", title: String = "", element: Element = .red,
                rarity: Rarity = .sp, role: Role = .balanced, moveStyle: String = "boxer", lookTemplate: String = "kai",
                tags: [Tag] = [.starWarrior]) {
        self.id = id
        self.nameZH = nameZH
        self.nameEN = nameEN.isEmpty ? nameZH : nameEN
        self.title = title
        self.element = element
        self.rarity = rarity
        self.role = role
        self.moveStyle = moveStyle
        self.lookTemplate = lookTemplate
        self.tags = tags
    }

    /// Ids of player-created fighters always start with this prefix.
    public static let prefix = "custom."
    public static func newID() -> String { prefix + UUID().uuidString.prefix(8).lowercased() }
}

extension FighterRoster {
    /// Built-in plus player-created fighters.
    public static var everyone: [FighterDef] { all + CustomRegistry.shared.defs }

    /// Replace the registered player-created fighters (call at launch and after edits).
    public static func registerCustom(_ specs: [CustomFighterSpec]) {
        CustomRegistry.shared.set(specs.map(make))
    }

    public static func isCustom(_ id: String) -> Bool { id.hasPrefix(CustomFighterSpec.prefix) }

    /// Generate a complete, balanced fighter from a spec.
    public static func make(_ s: CustomFighterSpec) -> FighterDef {
        // Benchmark stats by rarity, then shifted by role (same totals as the built-in fighters of that rarity).
        let base: StatBlock
        switch s.rarity {
        case .ul: base = StatBlock(hp: 2_600_000, strikeAtk: 258_000, blastAtk: 258_000, defense: 173_000)
        case .ll: base = StatBlock(hp: 2_460_000, strikeAtk: 250_000, blastAtk: 256_000, defense: 167_000)
        case .sp: base = StatBlock(hp: 2_450_000, strikeAtk: 240_000, blastAtk: 239_000, defense: 166_000)
        }
        var b = base
        switch s.role {
        case .balanced: break
        case .striker: b = StatBlock(hp: base.hp * 0.97, strikeAtk: base.strikeAtk * 1.1, blastAtk: base.blastAtk * 0.92, defense: base.defense)
        case .shooter: b = StatBlock(hp: base.hp * 0.97, strikeAtk: base.strikeAtk * 0.92, blastAtk: base.blastAtk * 1.1, defense: base.defense)
        case .tank: b = StatBlock(hp: base.hp * 1.15, strikeAtk: base.strikeAtk * 0.93, blastAtk: base.blastAtk * 0.93, defense: base.defense * 1.12)
        case .support: b = StatBlock(hp: base.hp * 1.05, strikeAtk: base.strikeAtk * 0.95, blastAtk: base.blastAtk * 0.95, defense: base.defense * 1.05)
        }
        let id = s.id
        func card(_ k: String, _ kind: CardKind, _ en: String, _ zh: String, power: Double, hits: Int, armor: Bool = false,
                  support: SupportEffect? = nil, cost: Int? = nil) -> ArtsCard {
            ArtsCard(id: "\(id).\(k)", en: en, zh: zh, kind: kind, cost: cost, power: power, hits: hits, support: support, superArmor: armor)
        }
        let strikeHeavy = s.role == .striker || s.role == .tank
        let blastHeavy = s.role == .shooter
        var deck: [ArtsCard] = [
            card("s1", .strike, "Rush Combo", "疾风连打", power: 1.1, hits: strikeHeavy ? 8 : 6, armor: s.role == .tank),
            blastHeavy ? card("b2", .blast, "Spread Volley", "散射连弹", power: 1.25, hits: 6)
                       : card("s2", .strike, "Breaker Kick", "破势踢", power: 1.2, hits: 7),
            card("b1", .blast, "Ki Volley", "气弹连射", power: 1.2, hits: 6),
            card("sp", .special, "Signature Strike", "\(s.nameZH)·必杀", power: s.rarity == .sp ? 2.9 : 3.1, hits: 8),
        ]
        let green: SupportEffect
        switch s.role {
        case .balanced: green = .kiBurst(ki: 30)
        case .striker: green = .kiCharge(ki: 35, nextStrikeBonus: 0.3)
        case .shooter: green = .vanishRefill(100)
        case .tank: green = .shield(reduction: 0.4, duration: 8)
        case .support: green = .teamHeal(0.15)
        }
        deck.append(card("g", .support, "Power Up", "气力爆发", power: 0, hits: 0, support: green, cost: 20))
        let ult = card("ult", .ultimate, "Final Burst", "\(s.nameZH)·究极", power: s.rarity == .sp ? 5.0 : 5.4, hits: 10)

        var ability = MainAbility(unlockTime: s.rarity == .sp ? 15 : (s.rarity == .ll ? 20 : 25))
        ability.drawUltimate = true
        switch s.role {
        case .balanced: ability.heal = 0.2; ability.ki = 30
        case .striker: ability.fasterDraw = true; ability.heal = 0.15
        case .shooter: ability.blastHand = true; ability.ki = 40
        case .tank: ability.heal = 0.35
        case .support: ability.teamDamageUp = 0.2; ability.teamDamageDuration = 20
        }
        let gauge: UniqueGaugeType? = s.rarity == .sp ? nil : {
            switch s.role {
            case .striker, .balanced: return .attack
            case .shooter: return .release
            case .tank: return .counter
            case .support: return .autoEvade
            }
        }()
        let cover: CoverTag = s.role == .shooter ? .blast : (s.role == .support ? .none : .strike)
        var passives: [Passive] = []
        if s.role == .tank { passives.append(.tenacity(heal: 0.2)) }
        if s.role == .support { passives += [.switchOutKi(25), .coverDamageCut(0.3)] }
        let zTag = s.tags.first ?? .starWarrior
        let tiers: [Double] = s.rarity == .sp ? [0.14, 0.17, 0.20, 0.22] : [0.18, 0.22, 0.25, 0.28]
        return FighterDef(id: id, nameEN: s.nameEN, nameZH: s.nameZH, roleZH: s.title.isEmpty ? s.role.nameZH : s.title,
                          rarity: s.rarity, element: s.element, tags: s.tags.isEmpty ? [.starWarrior] : s.tags,
                          benchmark: b, drawSpeed: 0.85, deck: deck, ultimate: ult, ability: ability, cover: cover,
                          gauge: gauge, zAbility: ZAbility(tag: zTag, tiers: tiers), passives: passives)
    }
}

/// Thread-safe registry of the generated player-created fighters.
final class CustomRegistry: @unchecked Sendable {
    static let shared = CustomRegistry()
    private let lock = NSLock()
    private var _defs: [FighterDef] = []

    var defs: [FighterDef] {
        lock.lock(); defer { lock.unlock() }
        return _defs
    }

    func set(_ d: [FighterDef]) {
        lock.lock(); defer { lock.unlock() }
        _defs = d
    }
}
