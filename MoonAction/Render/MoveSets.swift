import simd

/// Dedicated move configuration: which fighting style (move set) each fighter uses, and each style's guard stance.
///
/// To give a fighter another move set, add or change an entry in `assignments` (keyed by the model id the
/// fighter is drawn with). Fighters not listed get the automatic style from their build and speed.
///
/// Styles:
/// - `.boxer`    拳击流 — punches, tight guard
/// - `.kicker`   腿技流 — kicks and spins
/// - `.brawler`  蛮力流 — heavy, body-driven blows
/// - `.artist`   武术流 — palms and acrobatic kicks
/// - `.dancer`   灵舞系 — agile and graceful: side-on stance, palm flicks, crescent / spinning / scissor kicks,
///               flip-kick and heel-drop finishers, one-hand flick and twirl blasts, slide dash and side flip.
///               Inspired by taekwondo, wushu and capoeira — athletic, never posed.
enum MoveSets {
    static let assignments: [String: FightStyle] = [
        "aria": .dancer,   // 星辉·塞拉 Sera
        "luna": .dancer,   // 疾风·岚 Lan
        "mira": .dancer,   // 极光·瑟菲 Sephi
        "nyx": .dancer,    // 虚空·尼克斯 Nyx — acrobatic, never still
        "rook": .brawler,  // 风暴·洛克 Rook — heavy, body-driven blows
        "orion": .artist,  // 星枪·奥利安 Orion — lance-like thrusts and kicks
        "ivy": .dancer,    // 翠林·艾薇 Ivy
    ]

    static func style(for modelID: String) -> FightStyle? { customStyles[modelID] ?? assignments[modelID] }

    /// Hand-keyed move sets (animation pilot: 30 fps grid, 7–8 key poses per move). Model id → strikes / finishers.
    @MainActor static func strikes(for modelID: String) -> [Clip]? { modelID == "kai" ? Moves.kaiStrikes : nil }
    @MainActor static func finishers(for modelID: String) -> [Clip]? { modelID == "kai" ? Moves.kaiFinishers : nil }

    /// Move sets chosen for player-created fighters (set by CustomFighterStore).
    static var customStyles: [String: FightStyle] = [:]

    /// Victory animation per fighter (model id). Anyone not listed gets one picked from their id, so every
    /// fighter still wins differently from its neighbours.
    static let victoryAssignments: [String: String] = [
        "drake": "burst",      // 星神·克洛斯 Kross
        "mira": "meditate",    // 极光·瑟菲 Sephi
        "kai": "skyPunch",     // 炎刃·凯 Kai
        "nova": "point",       // 雷霆·诺瓦 Nova
        "luna": "twirl",       // 疾风·岚 Lan
        "aria": "hairFlip",    // 星辉·塞拉 Sera
        "nyx": "turnAway",     // 虚空·尼克斯 Nyx
        "rook": "crossArms",   // 风暴·洛克 Rook
        "orion": "salute",     // 星枪·奥利安 Orion
        "ivy": "kick",         // 翠林·艾薇 Ivy
    ]

    /// Victory choices of player-created fighters (set by CustomFighterStore).
    static var customVictories: [String: String] = [:]

    @MainActor
    static func victory(for modelID: String) -> Clip {
        let all = Moves.victories
        let key = customVictories[modelID] ?? victoryAssignments[modelID]
        if let key, let v = all.first(where: { $0.id == key }) { return v.clip }
        let h = Int(Signatures.hash(modelID) % UInt64(all.count))
        return all[h].clip
    }

    /// Adult female fighters that also get the confident / glamorous idle set.
    /// (Lan's chibi model is intentionally not listed — it keeps the cool set only.)
    static let glamorousIdles: Set<String> = ["aria", "mira"]

    /// Idle flourishes for a fighter: played at random every few seconds while it stands in guard.
    @MainActor
    static func idles(for modelID: String) -> [Clip] {
        let cool = [Moves.idleNeckRoll, Moves.idleFistPound, Moves.idleShadowBox, Moves.idleBeckon, Moves.idlePowerFlex]
        guard glamorousIdles.contains(modelID) else { return cool }
        return [Moves.idleHairFlip, Moves.idleHandOnHip, Moves.idleStretch, Moves.idleTwirlPose, Moves.idleCrossArms,
                Moves.idleBeckon, Moves.idleShadowBox]
    }

    @MainActor
    static func stance(for style: FightStyle) -> Pose {
        style == .dancer ? dancerStance : FighterModel.stancePose
    }

    /// Side-on and light: lead hand open and extended, rear hand by the chin, weight on the back foot.
    static let dancerStance: Pose = [
        .spine: SIMD3(0.05, 0.6, -0.05), .head: SIMD3(0.05, -0.5, 0),
        .shoulderL: SIMD3(-1.25, 0, 0.15), .elbowL: SIMD3(-0.9, 0, 0),
        .shoulderR: SIMD3(-0.55, 0, -0.25), .elbowR: SIMD3(-2.0, 0, 0),
        .hipL: SIMD3(-0.35, 0, 0.05), .kneeL: SIMD3(0.4, 0, 0),
        .hipR: SIMD3(0.25, 0, -0.1), .kneeR: SIMD3(0.75, 0, 0),
    ]
}

extension Moves {
    private static func D(_ e: [(Joint, Float, Float, Float)]) -> Pose {
        var p: Pose = [:]
        for (j, x, y, z) in e { p[j] = SIMD3(x, y, z) }
        return p
    }

    // MARK: Dancer strikes

    /// Lead-hand palm flick from the side stance.
    static let dancerPalm = Clip(name: "dancerPalm", keys: [
        Key(0.05, D([(.spine, 0.05, 0.8, 0), (.shoulderL, -0.9, 0, 0.4), (.elbowL, -1.9, 0, 0)]), body: SIMD3(0, -0.02, -0.03)),
        Key(0.1, D([(.spine, 0.15, 0.35, 0), (.shoulderL, -1.6, 0, 0.05), (.elbowL, -0.05, 0, 0), (.hipL, -0.6, 0, 0.06), (.kneeL, 0.5, 0, 0)]),
            body: SIMD3(0, -0.03, 0.16), ease: .snap),
        Key(0.18, D([(.shoulderL, -1.55, 0, 0.05), (.elbowL, -0.15, 0, 0)]), body: SIMD3(0, -0.03, 0.16)),
    ], impact: 0.1, blendOut: 0.16)

    /// Crescent kick: the leg sweeps outside-in in a wide arc, arms balancing.
    static let crescentKick = Clip(name: "crescentKick", keys: [
        Key(0.07, D([(.spine, -0.05, 0.2, 0), (.hipR, -0.6, 0, -0.5), (.kneeR, 1.4, 0, 0), (.shoulderL, -0.6, 0, 0.9), (.shoulderR, -0.4, 0, -0.9)]),
            body: SIMD3(0, 0.02, -0.03), rot: SIMD3(0, 0.4, 0)),
        Key(0.13, D([(.spine, -0.25, -0.3, -0.2), (.hipR, -1.9, 0, 0.3), (.kneeR, 0.1, 0, 0), (.hipL, 0, 0, 0.1), (.kneeL, 0.3, 0, 0),
                     (.shoulderL, -0.3, 0, 1.2), (.shoulderR, -0.2, 0, -1.2)]),
            body: SIMD3(0, 0.05, 0.12), rot: SIMD3(0, -0.5, 0), ease: .snap),
        Key(0.22, D([(.spine, -0.2, -0.35, -0.15), (.hipR, -1.4, 0, 0.6), (.kneeR, 0.3, 0, 0)]), body: SIMD3(0, 0.03, 0.12), rot: SIMD3(0, -0.6, 0)),
    ], impact: 0.13, blendOut: 0.2)

    /// Spinning hook kick: full turn, the heel whips through at the end of the spin.
    static let spinHookKick = Clip(name: "spinHookKick", keys: [
        Key(0.06, D([(.spine, 0.15, 0, 0), (.kneeL, 0.8, 0, 0), (.kneeR, 0.8, 0, 0)]), body: SIMD3(0, -0.06, 0), rot: SIMD3(0, 0.5, 0)),
        Key(0.12, D([(.spine, -0.2, 0, 0.3), (.hipL, -1.4, 0, 0.9), (.kneeL, 1.2, 0, 0), (.shoulderL, 0.2, 0, 1.0), (.shoulderR, 0.2, 0, -1.0)]),
            body: SIMD3(0, 0.06, 0.08), rot: SIMD3(0, 2.6, 0), ease: .linear),
        Key(0.17, D([(.spine, -0.35, 0, 0.4), (.hipL, -1.6, 0, 1.1), (.kneeL, 0.15, 0, 0)]), body: SIMD3(0, 0.08, 0.14), rot: SIMD3(0, 3.9, 0), ease: .snap),
        Key(0.28, D([(.hipL, -0.8, 0, 0.4), (.kneeL, 0.6, 0, 0)]), body: SIMD3(0, 0, 0.12), rot: SIMD3(0, 2 * .pi, 0), ease: .inOut),
    ], impact: 0.17, blendOut: 0.2)

    /// Jumping scissor kick: spring up, legs split front / back in the air.
    static let scissorKick = Clip(name: "scissorKick", keys: [
        Key(0.07, D([(.spine, 0.3, 0, 0), (.kneeL, 1.3, 0, 0), (.kneeR, 1.3, 0, 0), (.hipL, -0.7, 0, 0.1), (.hipR, -0.7, 0, -0.1)]),
            body: SIMD3(0, -0.15, 0)),
        Key(0.14, D([(.spine, -0.25, 0, 0), (.hipL, -1.7, 0, 0.15), (.kneeL, 0.05, 0, 0), (.hipR, 0.8, 0, -0.15), (.kneeR, 0.2, 0, 0),
                     (.shoulderL, -0.2, 0, 1.1), (.shoulderR, -0.2, 0, -1.1)]),
            body: SIMD3(0, 0.32, 0.18), rot: SIMD3(-0.2, 0, 0), ease: .snap),
        Key(0.26, D([(.hipL, -1.0, 0, 0.1), (.kneeL, 0.6, 0, 0), (.hipR, 0.2, 0, -0.1), (.kneeR, 0.6, 0, 0)]), body: SIMD3(0, 0.05, 0.18)),
    ], impact: 0.14, blendOut: 0.2)

    // MARK: Dancer finishers

    /// Flip kick: crouch, back-flip with the leg snapping up through the opponent (launcher).
    static let flipKick = Clip(name: "flipKick", keys: [
        Key(0.08, D([(.spine, 0.35, 0, 0), (.kneeL, 1.3, 0, 0), (.kneeR, 1.3, 0, 0), (.hipL, -0.8, 0, 0.1), (.hipR, -0.8, 0, -0.1),
                     (.shoulderL, 0.4, 0, 0.4), (.shoulderR, 0.4, 0, -0.4)]), body: SIMD3(0, -0.18, 0)),
        Key(0.16, D([(.spine, -0.4, 0, 0), (.hipR, -2.4, 0, -0.1), (.kneeR, 0.05, 0, 0), (.hipL, -0.3, 0, 0.1), (.kneeL, 1.4, 0, 0),
                     (.shoulderL, -0.3, 0, 1.1), (.shoulderR, -0.3, 0, -1.1)]),
            body: SIMD3(0, 0.55, 0.1), rot: SIMD3(-1.4, 0, 0), ease: .snap),
        Key(0.32, D([(.kneeL, 1.2, 0, 0), (.kneeR, 1.2, 0, 0), (.hipL, -1.0, 0, 0.1), (.hipR, -1.0, 0, -0.1)]),
            body: SIMD3(0, 0.35, -0.1), rot: SIMD3(-2 * .pi + 0.2, 0, 0), ease: .out),
        Key(0.44, D([(.kneeL, 0.9, 0, 0), (.kneeR, 0.9, 0, 0), (.hipL, -0.7, 0, 0.1), (.hipR, -0.5, 0, -0.1)]),
            body: SIMD3(0, -0.1, -0.12), rot: SIMD3(-2 * .pi, 0, 0), ease: .inOut),
    ], impact: 0.16, blendOut: 0.2)

    /// Spinning heel drop: turn with the leg raised high, then drive the heel down.
    static let heelDrop = Clip(name: "heelDrop", keys: [
        Key(0.08, D([(.spine, -0.3, 0, 0), (.hipR, -2.7, 0, -0.15), (.kneeR, 0.1, 0, 0), (.shoulderL, -0.5, 0, 0.9), (.shoulderR, -0.5, 0, -0.9)]),
            body: SIMD3(0, 0.15, -0.02), rot: SIMD3(0, 1.4, 0)),
        Key(0.16, D([(.spine, 0.5, 0, 0), (.hipR, -0.9, 0, 0), (.kneeR, 0.1, 0, 0), (.kneeL, 0.6, 0, 0)]),
            body: SIMD3(0, -0.05, 0.2), rot: SIMD3(0, 2 * .pi, 0), ease: .snap),
        Key(0.28, D([(.spine, 0.45, 0, 0), (.hipR, -0.7, 0, 0), (.kneeR, 0.5, 0, 0)]), body: SIMD3(0, -0.08, 0.2), rot: SIMD3(0, 2 * .pi, 0)),
    ], impact: 0.16, blendOut: 0.22)

    // MARK: Dancer blasts

    /// One-hand wrist flick (rapid volleys).
    static let shotFlick = Clip(name: "shotFlick", keys: [
        Key(0.05, D([(.spine, 0, 0.8, 0), (.shoulderL, -0.8, 0, 0.6), (.elbowL, -1.6, 0, 0)])),
        Key(0.09, D([(.spine, 0, 0.2, 0), (.shoulderL, -1.6, 0, 0.1), (.elbowL, 0, 0, 0), (.head, 0, 0.2, 0)]), body: SIMD3(0, 0, 0.05), ease: .snap),
        Key(0.18, D([(.shoulderL, -1.7, 0, 0.15), (.elbowL, -0.2, 0, 0)]), body: SIMD3(0, 0, -0.05)),
    ], impact: 0.09, blendOut: 0.14)

    /// Twirl and release: a full pirouette, the shot flung out of the turn.
    static let shotTwirl = Clip(name: "shotTwirl", keys: [
        Key(0.08, D([(.spine, 0.1, 0, 0), (.shoulderR, -0.4, 0, -1.2), (.elbowR, -0.4, 0, 0), (.kneeL, 0.6, 0, 0), (.kneeR, 0.6, 0, 0)]),
            body: SIMD3(0, -0.05, 0), rot: SIMD3(0, .pi, 0), ease: .linear),
        Key(0.14, D([(.shoulderR, -1.6, 0, -0.1), (.elbowR, 0, 0, 0), (.spine, 0, 0.5, 0)]), body: SIMD3(0, 0, 0.08), rot: SIMD3(0, 2 * .pi, 0), ease: .snap),
        Key(0.24, D([(.shoulderR, -1.65, 0, -0.1)]), body: SIMD3(0, 0, 0.02), rot: SIMD3(0, 2 * .pi, 0)),
    ], impact: 0.14, blendOut: 0.18)

    // MARK: Dancer movement

    /// Low sliding dash: lead leg bent, rear leg extended, lead hand out.
    static let slideDash = Clip(name: "slideDash", keys: [
        Key(0.06, D([(.spine, 0.3, 0.5, 0), (.hipL, -0.9, 0, 0.2), (.kneeL, 1.3, 0, 0), (.hipR, 0.5, 0, -0.2), (.kneeR, 0.1, 0, 0),
                     (.shoulderL, -1.0, 0, 0.5), (.elbowL, -0.8, 0, 0), (.shoulderR, 0.6, 0, -0.6)]),
            body: SIMD3(0, -0.25, 0.1), rot: SIMD3(0.2, 0, 0), ease: .snap),
        Key(0.24, D([(.spine, 0.25, 0.5, 0), (.kneeL, 1.1, 0, 0), (.kneeR, 0.2, 0, 0)]), body: SIMD3(0, -0.2, 0.06), rot: SIMD3(0.15, 0, 0)),
    ], blendOut: 0.12)

    /// Side flip (cartwheel) used for side-steps.
    static func sideFlip(_ dir: Float) -> Clip {
        Clip(name: "sideFlip", keys: [
            Key(0.06, D([(.kneeL, 0.8, 0, 0), (.kneeR, 0.8, 0, 0)]), body: SIMD3(0, -0.1, 0)),
            Key(0.18, D([(.shoulderL, 0, 0, 2.6), (.shoulderR, 0, 0, -2.6), (.hipL, 0, 0, 0.8), (.hipR, 0, 0, -0.8), (.kneeL, 0.1, 0, 0), (.kneeR, 0.1, 0, 0)]),
                body: SIMD3(dir * 0.2, 0.45, 0), rot: SIMD3(0, 0, -dir * .pi), ease: .linear),
            Key(0.32, D([(.kneeL, 0.7, 0, 0), (.kneeR, 0.7, 0, 0)]), body: SIMD3(dir * 0.3, -0.05, 0), rot: SIMD3(0, 0, -dir * 2 * .pi), ease: .out),
        ], blendOut: 0.14)
    }
}
