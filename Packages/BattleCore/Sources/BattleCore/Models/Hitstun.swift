/// Hitstun / control types (60 FPS frame counts from the brief).
public enum Hitstun: Sendable, Equatable {
    case none
    /// 18 f (0.30 s): head / upper body snaps back. Only a cover change is possible.
    case light
    /// 28 f (0.47 s): rocking side to side inside a combo. No vanish; only a cover change.
    case combo
    /// 30 f (0.5 s): end-of-card knockback (fighters fly apart). Pressing the next card within this window dashes
    /// back in and keeps the combo going; after it the opponent recovers and the combo ends.
    case heavy
    /// Status stun (2.5 s by default): no actions and no switching.
    case stun
    /// Paralysis jolt: a short action interruption while paralyzed. No switching.
    case jolt
    /// Knocked down: the combo ended with the fighter on the ground — they lie there, invulnerable, then get up
    /// (`CombatFeelConfig.getUpTime`). The combo is over.
    case down

    public var duration: Double {
        switch self {
        case .none: return 0
        case .light: return 18.0 / 60
        case .combo: return 28.0 / 60
        case .heavy: return 30.0 / 60      // = the 0.5 s chain window after a card
        case .stun: return 2.5
        case .jolt: return 0.4
        case .down: return CombatFeelConfig.standard.getUpTime
        }
    }

    /// Ailments lock out switching as well.
    public var isAilment: Bool { self == .stun || self == .jolt }
}
