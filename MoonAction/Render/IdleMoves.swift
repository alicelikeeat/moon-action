import simd

/// Idle flourishes: played at random while a fighter stands in guard (battle neutral, home screen, viewer).
/// "Cool" set for everyone; a confident / glamorous set for adult female fighters (see `MoveSets.idles`).
/// Every clip blends back into the fighter's own guard stance on its own.
extension Moves {
    private static func I(_ e: [(Joint, Float, Float, Float)]) -> Pose {
        var p: Pose = [:]
        for (j, x, y, z) in e { p[j] = SIMD3(x, y, z) }
        return p
    }

    // MARK: Cool

    /// Neck roll: tilt to one side, then the other, chin up.
    static let idleNeckRoll = Clip(name: "idleNeckRoll", keys: [
        Key(0.3, I([(.head, 0.15, 0, 0.45), (.spine, 0.05, 0.2, 0.05)]), body: SIMD3(0, 0.02, 0), ease: .inOut),
        Key(0.65, I([(.head, 0.15, 0, -0.45), (.spine, 0.05, 0.2, -0.05)]), body: SIMD3(0, 0.02, 0), ease: .inOut),
        Key(0.95, I([(.head, -0.25, 0, 0)]), ease: .inOut),
        Key(1.2, I([(.head, -0.1, -0.2, 0)]), ease: .inOut),
    ], blendOut: 0.35)

    /// Fist into palm, twice, with a nod.
    static let idleFistPound = Clip(name: "idleFistPound", keys: [
        Key(0.22, I([(.shoulderR, -1.2, 0, 0.15), (.elbowR, -1.7, 0, 0), (.shoulderL, -1.15, 0, -0.1), (.elbowL, -1.5, 0, 0),
                     (.spine, 0.12, 0, 0), (.head, 0.1, 0, 0)]), ease: .inOut),
        Key(0.34, I([(.shoulderR, -1.35, 0, 0.1), (.elbowR, -1.45, 0, 0), (.spine, 0.2, 0, 0), (.head, 0.25, 0, 0)]),
            body: SIMD3(0, -0.03, 0), ease: .snap),
        Key(0.5, I([(.shoulderR, -1.15, 0, 0.2), (.elbowR, -1.8, 0, 0), (.head, 0.05, 0, 0)]), ease: .out),
        Key(0.62, I([(.shoulderR, -1.35, 0, 0.1), (.elbowR, -1.45, 0, 0), (.head, 0.25, 0, 0)]), body: SIMD3(0, -0.03, 0), ease: .snap),
        Key(1.05, I([(.spine, 0.05, 0, 0), (.head, -0.1, 0, 0)]), ease: .inOut),
    ], blendOut: 0.3)

    /// Quick shadow-boxing burst: jab, cross, hook, bounce.
    static let idleShadowBox = Clip(name: "idleShadowBox", keys: [
        Key(0.1, I([(.spine, 0.15, -0.35, 0), (.shoulderL, -1.55, 0, 0.05), (.elbowL, -0.1, 0, 0)]), body: SIMD3(0, -0.02, 0.06), ease: .snap),
        Key(0.22, I([(.spine, 0.2, 0.5, 0), (.shoulderL, -1.0, 0, 0.4), (.elbowL, -1.9, 0, 0), (.shoulderR, -1.55, 0, -0.05), (.elbowR, -0.1, 0, 0)]),
            body: SIMD3(0, -0.03, 0.08), ease: .snap),
        Key(0.36, I([(.spine, 0.15, -0.6, 0), (.shoulderR, -0.9, 0, -0.4), (.elbowR, -1.9, 0, 0), (.shoulderL, -1.5, 0, -0.2), (.elbowL, -1.4, 0, 0)]),
            body: SIMD3(0, -0.04, 0.05), ease: .snap),
        Key(0.55, I([(.kneeL, 1.0, 0, 0), (.kneeR, 0.95, 0, 0)]), body: SIMD3(0, -0.06, 0), ease: .inOut),
        Key(0.72, I([(.kneeL, 0.7, 0, 0), (.kneeR, 0.65, 0, 0)]), body: SIMD3(0, 0.04, 0), ease: .inOut),
    ], blendOut: 0.3)

    /// "Come on": lead hand out palm-up, two beckoning curls, chin tilt.
    static let idleBeckon = Clip(name: "idleBeckon", keys: [
        Key(0.3, I([(.shoulderL, -1.45, 0, 0.1), (.elbowL, -0.3, 0, 0), (.head, -0.1, 0, 0.15), (.spine, -0.05, 0, 0)]), ease: .inOut),
        Key(0.5, I([(.elbowL, -1.3, 0, 0)]), ease: .inOut),
        Key(0.7, I([(.elbowL, -0.3, 0, 0)]), ease: .inOut),
        Key(0.9, I([(.elbowL, -1.3, 0, 0)]), ease: .inOut),
        Key(1.3, I([(.elbowL, -0.5, 0, 0), (.head, -0.15, 0, 0.2)]), ease: .inOut),
    ], blendOut: 0.35)

    /// Power flex: crouch, clench both fists at the waist, a short aura-like shudder, rise.
    static let idlePowerFlex = Clip(name: "idlePowerFlex", keys: [
        Key(0.25, I([(.spine, 0.2, 0, 0), (.shoulderL, 0.25, 0, 0.35), (.elbowL, -1.8, 0, 0), (.shoulderR, 0.25, 0, -0.35), (.elbowR, -1.8, 0, 0),
                     (.kneeL, 1.0, 0, 0), (.kneeR, 1.0, 0, 0), (.hipL, -0.6, 0, 0.2), (.hipR, -0.6, 0, -0.2), (.head, 0.2, 0, 0)]),
            body: SIMD3(0, -0.12, 0), ease: .inOut),
        Key(0.33, I([(.spine, 0.24, 0, 0.03)]), body: SIMD3(0.01, -0.13, 0)),
        Key(0.41, I([(.spine, 0.24, 0, -0.03)]), body: SIMD3(-0.01, -0.13, 0)),
        Key(0.49, I([(.spine, 0.24, 0, 0.03)]), body: SIMD3(0.01, -0.13, 0)),
        Key(0.75, I([(.spine, -0.15, 0, 0), (.head, -0.25, 0, 0), (.kneeL, 0.6, 0, 0), (.kneeR, 0.6, 0, 0)]), body: SIMD3(0, 0.02, 0), ease: .snap),
        Key(1.1, I([(.spine, -0.05, 0, 0)]), ease: .inOut),
    ], blendOut: 0.35)

    // MARK: Confident / glamorous (adult female fighters)

    /// Hair flip: hand sweeps up the back of the neck, head tossed back, slight back arch.
    static let idleHairFlip = Clip(name: "idleHairFlip", keys: [
        Key(0.28, I([(.shoulderR, -2.4, 0, -0.6), (.elbowR, -1.9, 0, 0), (.head, 0.2, 0.3, 0.2), (.spine, 0.05, 0.25, 0)]), ease: .inOut),
        Key(0.6, I([(.shoulderR, -2.75, 0, -0.95), (.elbowR, -1.1, 0, 0), (.head, -0.35, -0.3, -0.15), (.spine, -0.15, 0.2, 0)]),
            rot: SIMD3(0, 0.2, 0), ease: .out),
        Key(1.0, I([(.shoulderR, -2.6, 0, -0.9), (.head, -0.25, -0.25, -0.1)]), rot: SIMD3(0, 0.2, 0), ease: .inOut),
    ], blendOut: 0.45)

    /// Hand on hip, weight shifted, an easy hip sway.
    static let idleHandOnHip = Clip(name: "idleHandOnHip", keys: [
        Key(0.3, I([(.shoulderL, 0.2, 0, 0.6), (.elbowL, -1.6, 0, 0), (.spine, 0, -0.2, 0.12), (.head, 0, 0.25, -0.1),
                    (.hipL, -0.15, 0, 0.12), (.kneeL, 0.2, 0, 0), (.hipR, 0.05, 0, -0.05), (.kneeR, 0.45, 0, 0)]),
            body: SIMD3(0.05, 0, 0), rot: SIMD3(0, 0, -0.08), ease: .inOut),
        Key(0.75, I([(.spine, 0, -0.2, 0.06)]), body: SIMD3(-0.03, 0, 0), rot: SIMD3(0, 0, 0.06), ease: .inOut),
        Key(1.2, I([(.spine, 0, -0.2, 0.12)]), body: SIMD3(0.05, 0, 0), rot: SIMD3(0, 0, -0.08), ease: .inOut),
        Key(1.7, I([(.spine, 0, -0.2, 0.1)]), body: SIMD3(0.04, 0, 0), rot: SIMD3(0, 0, -0.06), ease: .inOut),
    ], blendOut: 0.45)

    /// Long stretch: arms overhead, rising on the toes, a lean to the side.
    static let idleStretch = Clip(name: "idleStretch", keys: [
        Key(0.45, I([(.shoulderL, -2.9, 0, 0.2), (.elbowL, -0.4, 0, 0), (.shoulderR, -2.9, 0, -0.2), (.elbowR, -0.4, 0, 0),
                     (.spine, -0.25, 0, 0), (.head, -0.3, 0, 0), (.kneeL, 0.1, 0, 0), (.kneeR, 0.1, 0, 0)]),
            body: SIMD3(0, 0.06, 0), ease: .inOut),
        Key(0.95, I([(.spine, -0.2, 0, 0.18), (.head, -0.2, 0, 0.15)]), body: SIMD3(0, 0.06, 0), ease: .inOut),
        Key(1.35, I([(.spine, -0.2, 0, -0.1)]), body: SIMD3(0, 0.05, 0), ease: .inOut),
    ], blendOut: 0.5)

    /// Twirl into a pose: a full spin with arms out, ending one hand on the hip and the other raised.
    static let idleTwirlPose = Clip(name: "idleTwirlPose", keys: [
        Key(0.15, I([(.kneeL, 0.6, 0, 0), (.kneeR, 0.6, 0, 0)]), body: SIMD3(0, -0.04, 0), ease: .inOut),
        Key(0.55, I([(.shoulderL, -0.4, 0, 1.3), (.elbowL, -0.3, 0, 0), (.shoulderR, -0.4, 0, -1.3), (.elbowR, -0.3, 0, 0),
                     (.kneeL, 0.2, 0, 0), (.kneeR, 0.4, 0, 0)]), body: SIMD3(0, 0.05, 0), rot: SIMD3(0, 2 * .pi, 0), ease: .inOut),
        Key(0.8, I([(.shoulderL, 0.2, 0, 0.6), (.elbowL, -1.6, 0, 0), (.shoulderR, -2.3, 0, -0.5), (.elbowR, -0.6, 0, 0),
                    (.head, 0.1, 0.2, 0.15), (.spine, 0, -0.15, 0.1)]), body: SIMD3(0.04, 0, 0), rot: SIMD3(0, 2 * .pi, -0.06), ease: .snap),
        Key(1.5, I([(.shoulderR, -2.25, 0, -0.5)]), body: SIMD3(0.04, 0, 0), rot: SIMD3(0, 2 * .pi, -0.06), ease: .inOut),
    ], blendOut: 0.45)

    /// Arms crossed, chin up, a slow confident head turn toward the opponent.
    static let idleCrossArms = Clip(name: "idleCrossArms", keys: [
        Key(0.3, I([(.shoulderL, -1.3, 0, -0.5), (.elbowL, -2.0, 0, 0), (.shoulderR, -1.2, 0, 0.5), (.elbowR, -2.0, 0, 0),
                    (.spine, -0.1, 0, 0), (.head, -0.1, 0.35, 0)]), ease: .inOut),
        Key(1.1, I([(.head, -0.15, -0.1, 0.05)]), ease: .inOut),
        Key(1.7, I([(.head, -0.1, 0, 0)]), ease: .inOut),
    ], blendOut: 0.45)
}
