/// Game feel: frame data, input buffer, cancel windows, hit stop, perfect vanish and combo compensation — all the
/// numbers in one place (`CombatFeelConfig`) so they can be tuned on device. Pure Swift, deterministic, 60 Hz frames.

/// Kinds of move with frame data.
public enum MoveKind: String, Sendable, CaseIterable {
    case tap, strike, blast, special, dash, backstep, sidestep, charge, vanish
}

/// What a move's recovery can be cancelled into.
public enum CancelKind: String, Sendable, CaseIterable {
    case dash, sidestep, vanish, card, charge
}

/// Deterministic frame data of one move (60 Hz frames).
public struct MoveFrameProfile: Sendable, Equatable {
    /// Frames before the first active frame (strike cards: after the dash in).
    public var startup: Int
    /// Active frames per hit.
    public var active: Int
    /// Frames between consecutive hits / shots of a multi-hit move (0 = single hit).
    public var interval: Int
    /// Frames of recovery after the last active frame.
    public var recovery: Int
    /// Frames after the last hit lands from which the recovery may be cancelled (nil = not cancelable).
    public var cancelFrom: Int?
    public var cancels: Set<CancelKind>

    public init(startup: Int, active: Int, interval: Int = 0, recovery: Int, cancelFrom: Int?, cancels: Set<CancelKind>) {
        self.startup = startup
        self.active = active
        self.interval = interval
        self.recovery = recovery
        self.cancelFrom = cancelFrom
        self.cancels = cancels
    }

    public static func seconds(_ frames: Int) -> Double { Double(frames) * Tune.step }
    public var startupTime: Double { Self.seconds(startup) }
    public var recoveryTime: Double { Self.seconds(recovery) }
    public var intervalTime: Double { Self.seconds(interval) }
}

/// Hit-stop tier of a landed hit.
public enum HitstopLevel: Int, Sendable, Comparable {
    /// light: taps and single ki shots; medium: strike-card blows; heavy: card finishers; special: specials / KOs.
    case light, medium, heavy, special
    public static func < (a: HitstopLevel, b: HitstopLevel) -> Bool { a.rawValue < b.rawValue }
}

/// Presentation class of a hit reaction (the renderer picks animation / VFX from it).
public enum HitReactionState: Sendable, Equatable {
    /// Light flinch: head / upper body snaps back.
    case flinchLight
    /// Ki blasts: small continuous shudder.
    case blastStagger
    /// Heavy hit: knocked away tumbling.
    case knockbackSpin
    /// Special / ultimate finisher: driven into the ground and bouncing up (dust burst).
    case groundBounce
}

/// Every tunable number of the fight's feel.
public struct CombatFeelConfig: Sendable, Equatable {
    public var profiles: [MoveKind: MoveFrameProfile]

    // Strike rhythm
    /// Frames between consecutive strike-card blows, cycled (uneven on purpose: a metronome reads mechanical).
    /// Tuned after play feedback ("combos too slow"): ~0.8 s per 6-hit card (was ~1.2 s).
    public var strikeRhythm: [Int] = [7, 6, 8, 6, 7, 6, 8]
    /// Extra frames held before the finisher (the "beat" that sells the last blow).
    public var finisherBeat: Int = 4

    /// Ultimate choreography (seconds after the first hit of a 10-hit ultimate): rush blows → launch → air hits ending
    /// in a slam → the finisher. Other hit counts sample the same timeline.
    public var ultimateTimeline: [Double] = [0, 0.14, 0.27, 0.40, 0.58, 0.85, 0.95, 1.05, 1.5, 1.62]

    public func ultimateOffsets(hits n: Int) -> [Double] {
        let p = ultimateTimeline
        guard n > 1, p.count > 1 else { return [0] }
        return (0..<n).map { i in p[Int((Double(i) / Double(n - 1) * Double(p.count - 1)).rounded())] }
    }

    /// Impact times (seconds after the first blow) of an `n`-hit strike card.
    public func strikeOffsets(hits n: Int) -> [Double] {
        var out: [Double] = [0]
        var t = 0
        for i in 1..<max(1, n) {
            t += strikeRhythm[(i - 1) % strikeRhythm.count] + (i == n - 1 && n > 2 ? finisherBeat : 0)
            out.append(MoveFrameProfile.seconds(t))
        }
        return out
    }

    // Input buffer
    /// Movement / card / vanish / switch pressed this close to the end of a lock fires on the first free frame.
    public var inputBuffer: Double = 0.16

    // Side-step combo
    /// Length of a combo side-step (18–22 frames).
    public var sideStepFrames: Int = 20
    /// Ki regained per second while side-stepping inside a combo.
    public var sideStepKiPerSecond: Double = 12
    /// Charge-step combo: hold time that keeps the combo (outside it the route is lost).
    public var chargeStepHold: ClosedRange<Double> = 0.25...0.45

    // Vanish
    /// Invulnerability of a vanish (shared with the classic screen's `Combat.dodgeInvuln`).
    public var vanishInvuln: Double = 0.42
    /// Perfect vanish: within this long before the impact.
    public var perfectVanishWindow: Double = 0.11
    /// Extra whiff lock on the attacker after a perfect vanish (cards and vanish locked).
    public var perfectVanishPunish: Double = 0.35
    /// Presentation: time scale and length of the perfect-vanish slow motion.
    public var perfectVanishTimeScale: Double = 0.30
    public var perfectVanishSlow: Double = 0.12

    // Vanish rewards (risk → reward: a perfect read pays much more than a safe early one)
    public var vanishKi: Double = 8
    public var vanishHeal: Double = 0.02             // fraction of max HP
    public var perfectVanishKi: Double = 15
    public var perfectVanishHeal: Double = 0.04
    public var perfectVanishRefund: Double = 25      // vanish gauge given back
    /// Perfect vanish: the attacker reels (light hitstun) — a free punish window.
    public var perfectVanishStagger: Double = 0.35
    /// Counter gauge: +1 per vanish (+2 perfect); full → the next vanish counter-attacks automatically.
    public var counterMax: Int = 3
    /// Vanish counter: a heavy strike (card multiplier) that knocks the attacker away and starts a combo.
    public var counterPower: Double = 0.9

    // Per-match limits (same for every character)
    /// Ultimate charges: every fighter starts with `startUltCharges`; each teammate KO gives every surviving fighter
    /// one more, up to `maxUltCharges` (the last fighter standing can reach 3).
    public var startUltCharges: Int = 1
    public var maxUltCharges: Int = 3
    /// Ultimate-count scaling (team total this match, button + main-ability ultimates): half damage from the
    /// `ultHalfFrom3`-th ultimate while 3 fighters are alive, from the `ultHalfFrom2`-th while 2 are, none with 1.
    public var ultHalfFrom3: Int = 4
    public var ultHalfFrom2: Int = 7
    /// Unique-gauge triggers (burst / overload / auto-evade / counter) a side gets per match.
    public var maxGaugeTriggers: Int = 3
    /// Dodging a Rising Rush with a vanish works, but the dodger can't vanish again for this long.
    public var rushDodgeVanishLock: Double = 3

    // Knockdown
    /// After a knockback nobody chained into: time on the ground (invulnerable, no actions) before getting up.
    public var getUpTime: Double = 0.55

    // Hit stop
    // Tuned after play feedback ("hits don't feel solid"): strike blows stop long enough to register.
    public var hitstopLight: Double = 0.035      // 2 frames: taps, single ki shots
    public var hitstopMedium: Double = 0.065     // 4 frames: strike-card blows
    public var hitstopHeavy: Double = 0.1        // 6 frames: card finishers, heavy hits
    public var hitstopSpecial: Double = 0.145    // 8–10 frames: specials, ultimates, armor breaks, KOs

    // Combo compensation
    /// Combo-stun scale per hit beyond `CombatMath.freeHits`, and its floor.
    public var comboStunDecay: Double = 0.015
    public var comboStunFloor: Double = 0.8

    public init(profiles: [MoveKind: MoveFrameProfile]) { self.profiles = profiles }

    public func profile(_ k: MoveKind) -> MoveFrameProfile { profiles[k] ?? Self.standard.profiles[k]! }

    public func hitstop(_ level: HitstopLevel) -> Double {
        switch level {
        case .light: return hitstopLight
        case .medium: return hitstopMedium
        case .heavy: return hitstopHeavy
        case .special: return hitstopSpecial
        }
    }

    /// Hitstun scale for the `hits`-th hit of a combo (only beyond `CombatMath.freeHits`).
    public func stunScale(comboHits hits: Int) -> Double {
        let extra = max(0, hits - CombatMath.freeHits)
        return max(comboStunFloor, 1 - comboStunDecay * Double(extra))
    }

    public static let standard = CombatFeelConfig(profiles: [
        // Tuned after play feedback ("too fast, stiff"): a readable wind-up before the first blow and room for each
        // blow's follow-through; strike-card spacing comes from `strikeRhythm`.
        .tap: MoveFrameProfile(startup: 6, active: 2, interval: 11, recovery: 10, cancelFrom: 4, cancels: [.sidestep, .vanish]),
        .strike: MoveFrameProfile(startup: 6, active: 2, interval: 7, recovery: 12, cancelFrom: 0, cancels: [.dash, .card]),
        .blast: MoveFrameProfile(startup: 6, active: 2, interval: 5, recovery: 10, cancelFrom: 0,
                                 cancels: [.dash, .sidestep, .card]),
        // Specials: startup counted after the cinematic freeze; recovery cannot be cancelled by movement.
        .special: MoveFrameProfile(startup: 10, active: 4, interval: 4, recovery: 18, cancelFrom: nil, cancels: [.card]),
        .dash: MoveFrameProfile(startup: 0, active: 17, recovery: 0, cancelFrom: 0, cancels: [.card, .sidestep, .charge]),
        .backstep: MoveFrameProfile(startup: 0, active: 18, recovery: 9, cancelFrom: nil, cancels: []),
        .sidestep: MoveFrameProfile(startup: 0, active: 20, recovery: 0, cancelFrom: 0, cancels: [.card]),
        .charge: MoveFrameProfile(startup: 0, active: 0, recovery: 0, cancelFrom: 0, cancels: [.card]),
        .vanish: MoveFrameProfile(startup: 0, active: 25, recovery: 6, cancelFrom: 0, cancels: [.card]),
    ])
}

/// Hit stop owned by the rules: while it runs the simulation (animation, movement, timers) is frozen; effects and
/// camera keep running in the renderer.
public struct HitstopController: Sendable, Equatable {
    public private(set) var remaining: Double = 0
    public private(set) var level: HitstopLevel = .light

    public init() {}

    /// Start (or extend to) a stop; a stronger tier replaces a weaker one.
    public mutating func trigger(_ l: HitstopLevel, duration: Double) {
        if remaining <= 0 || l >= level {
            level = l
            remaining = max(remaining, duration)
        }
    }

    /// Eat up to `dt` of stop; returns the time left over for the simulation.
    public mutating func consume(_ dt: Double) -> Double {
        guard remaining > 0 else { return dt }
        let used = min(dt, remaining)
        remaining -= used
        if remaining < 1e-9 { remaining = 0 }
        return dt - used
    }

    public var active: Bool { remaining > 0 }
}
