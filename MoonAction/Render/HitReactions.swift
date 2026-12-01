import simd

/// Hit reactions answering each kind of blow. `dir` is the side the blow came from (−1 / +1, 0 = straight on) and
/// `k` the strength (inner hits of a long string build from ~0.85 to ~1.2). Each reaction is a snap into the
/// struck pose (anime timing: the impact pose reads instantly, the recovery is slower).
extension Moves {
    private static func R(_ e: [(Joint, Float, Float, Float)]) -> Pose {
        var p: Pose = [:]
        for (j, x, y, z) in e { p[j] = SIMD3(x, y, z) }
        return p
    }

    /// Jab / cross: head snaps back and away from the fist, shoulders follow, a half step back.
    static func hitSnap(_ dir: Float, _ k: Float) -> Clip {
        let d = dir == 0 ? 1 : dir
        return Clip(name: "hitSnap", keys: [
            Key(0.035, R([(.spine, -0.4 * k, -d * 0.3 * k, -d * 0.12), (.head, -0.7 * k, -d * 0.5 * k, -d * 0.2),
                          (.shoulderL, -0.4, 0, 0.8), (.shoulderR, -0.4, 0, -0.8), (.elbowL, -1.0, 0, 0), (.elbowR, -1.0, 0, 0),
                          (.kneeL, 0.6, 0, 0), (.kneeR, 0.9, 0, 0)]),
                body: SIMD3(-d * 0.04, 0, -0.12 * k), rot: SIMD3(-0.08 * k, -d * 0.2 * k, 0), ease: .snap),
            Key(0.2, R([(.spine, -0.2, -d * 0.12, 0), (.head, -0.3, -d * 0.15, 0)]), body: SIMD3(0, 0, -0.14 * k),
                rot: SIMD3(0, -d * 0.08, 0)),
        ], blendOut: 0.2)
    }

    /// Body blow / knee: doubled over the fist, arms clutching, knees buckle.
    static func hitFold(_ k: Float) -> Clip {
        Clip(name: "hitFold", keys: [
            Key(0.04, R([(.spine, 0.85 * k, 0, 0), (.head, 0.4 * k, 0, 0), (.shoulderL, -0.8, 0, 0.15), (.shoulderR, -0.8, 0, -0.15),
                         (.elbowL, -1.9, 0, 0), (.elbowR, -1.9, 0, 0), (.hipL, -0.6, 0, 0.05), (.hipR, -0.6, 0, -0.05),
                         (.kneeL, 1.1, 0, 0), (.kneeR, 1.1, 0, 0)]),
                body: SIMD3(0, -0.1 * k, -0.14 * k), rot: SIMD3(0.2 * k, 0, 0), ease: .snap),
            Key(0.24, R([(.spine, 0.55, 0, 0), (.head, 0.2, 0, 0), (.kneeL, 0.8, 0, 0), (.kneeR, 0.8, 0, 0)]),
                body: SIMD3(0, -0.07, -0.16 * k)),
        ], blendOut: 0.22)
    }

    /// Uppercut / rising knee: chin snapped up, lifted onto the toes, arms flung wide.
    static func hitLift(_ k: Float) -> Clip {
        Clip(name: "hitLift", keys: [
            Key(0.04, R([(.spine, -0.65 * k, 0, 0), (.head, -1.0 * k, 0, 0), (.shoulderL, -0.3, 0, 1.25), (.shoulderR, -0.3, 0, -1.25),
                         (.elbowL, -0.4, 0, 0), (.elbowR, -0.4, 0, 0), (.hipL, 0.1, 0, 0.05), (.hipR, 0.25, 0, -0.05),
                         (.kneeL, 0.15, 0, 0), (.kneeR, 0.35, 0, 0)]),
                body: SIMD3(0, 0.28 * k, -0.08), rot: SIMD3(-0.25 * k, 0, 0), ease: .snap),
            Key(0.16, R([(.spine, -0.45, 0, 0), (.head, -0.6, 0, 0)]), body: SIMD3(0, 0.34 * k, -0.12), rot: SIMD3(-0.2, 0, 0)),
            Key(0.34, R([(.spine, 0.2, 0, 0), (.head, 0.1, 0, 0), (.kneeL, 1.0, 0, 0), (.kneeR, 1.0, 0, 0)]),
                body: SIMD3(0, -0.08, -0.12), ease: .inQuad),
        ], blendOut: 0.2)
    }

    /// Hammer fist / axe kick / low kick: struck from above, crumples down, head driven to the chest.
    static func hitCrumple(_ dir: Float, _ k: Float) -> Clip {
        Clip(name: "hitCrumple", keys: [
            Key(0.04, R([(.spine, 0.65 * k, 0, dir * 0.15), (.head, 0.7 * k, 0, 0), (.shoulderL, -0.2, 0, 0.6), (.shoulderR, -0.2, 0, -0.6),
                         (.elbowL, -1.2, 0, 0), (.elbowR, -1.2, 0, 0), (.hipL, -0.9, 0, 0.1), (.hipR, -0.7, 0, -0.1),
                         (.kneeL, 1.6 * k, 0, 0), (.kneeR, 1.3 * k, 0, 0)]),
                body: SIMD3(0, -0.28 * k, -0.04), rot: SIMD3(0.22 * k, 0, dir * 0.15), ease: .snap),
            Key(0.3, R([(.spine, 0.35, 0, 0), (.head, 0.3, 0, 0), (.kneeL, 1.0, 0, 0), (.kneeR, 0.9, 0, 0)]),
                body: SIMD3(0, -0.16, -0.06)),
        ], blendOut: 0.24)
    }

    /// Push kick / palm / tackle: folded around the blow and driven back, two stumbling steps.
    static func hitStagger(_ k: Float) -> Clip {
        Clip(name: "hitStagger", keys: [
            Key(0.045, R([(.spine, 0.55 * k, 0, 0), (.head, 0.25, 0, 0), (.shoulderL, -1.1, 0, 0.3), (.shoulderR, -1.1, 0, -0.3),
                          (.elbowL, -0.5, 0, 0), (.elbowR, -0.5, 0, 0), (.hipL, -0.7, 0, 0.05), (.hipR, -0.3, 0, -0.05),
                          (.kneeL, 0.6, 0, 0), (.kneeR, 0.4, 0, 0)]),
                body: SIMD3(0, -0.04, -0.28 * k), ease: .snap),
            Key(0.17, R([(.spine, 0.3, 0, 0), (.hipL, 0.3, 0, 0.05), (.kneeL, 0.9, 0, 0), (.hipR, -0.5, 0, -0.05), (.kneeR, 0.5, 0, 0)]),
                body: SIMD3(0, 0.02, -0.42 * k)),
            Key(0.3, R([(.spine, 0.2, 0, 0), (.hipL, -0.4, 0, 0.05), (.kneeL, 0.7, 0, 0), (.hipR, 0.3, 0, -0.05), (.kneeR, 0.8, 0, 0)]),
                body: SIMD3(0, -0.03, -0.5 * k), ease: .inOut),
        ], blendOut: 0.22)
    }

    /// Hook / roundhouse with strength.
    static func hitTwist(_ dir: Float, _ k: Float) -> Clip {
        Clip(name: "hitTwist", keys: [
            Key(0.04, R([(.spine, -0.15, dir * 0.85 * k, dir * 0.3), (.head, -0.2, dir * 0.8 * k, 0), (.shoulderL, -0.3, 0, 0.9),
                         (.shoulderR, -0.3, 0, -0.9), (.elbowL, -0.8, 0, 0), (.elbowR, -0.8, 0, 0), (.kneeL, 0.7, 0, 0), (.kneeR, 0.5, 0, 0)]),
                body: SIMD3(dir * 0.1 * k, -0.04, -0.06), rot: SIMD3(0, dir * 0.75 * k, dir * 0.08), ease: .snap),
            Key(0.24, R([(.spine, -0.05, dir * 0.4, 0.1)]), body: SIMD3(dir * 0.07, -0.04, -0.1), rot: SIMD3(0, dir * 0.35, 0)),
        ], blendOut: 0.22)
    }

    /// Finisher from a straight blow: jack-knifed around it and blown away flat, tuck, recover (≈0.75 s).
    static let blownAway = Clip(name: "blownAway", keys: [
        Key(0.05, R([(.spine, 0.95, 0, 0), (.head, 0.5, 0, 0), (.shoulderL, -1.2, 0, 0.4), (.shoulderR, -1.2, 0, -0.4),
                     (.elbowL, -0.3, 0, 0), (.elbowR, -0.3, 0, 0), (.hipL, -1.3, 0, 0.1), (.hipR, -1.1, 0, -0.1),
                     (.kneeL, 0.3, 0, 0), (.kneeR, 0.5, 0, 0)]),
            body: SIMD3(0, 0.18, -0.25), rot: SIMD3(-0.35, 0, 0), ease: .snap),
        Key(0.3, R([(.spine, 0.7, 0, 0), (.head, 0.3, 0, 0)]), body: SIMD3(0, 0.35, -0.35), rot: SIMD3(-0.55, 0, 0), ease: .out),
        Key(0.48, R([(.spine, 0.6, 0, 0), (.hipL, -1.6, 0, 0.1), (.hipR, -1.6, 0, -0.1), (.kneeL, 2.0, 0, 0), (.kneeR, 2.0, 0, 0),
                     (.shoulderL, -1.2, 0, 0.3), (.shoulderR, -1.2, 0, -0.3), (.elbowL, -1.6, 0, 0), (.elbowR, -1.6, 0, 0)]),
            body: SIMD3(0, 0.3, -0.3), rot: SIMD3(-2 * .pi + 0.2, 0, 0), ease: .inOut),
        Key(0.66, R([(.spine, 0.45, 0, 0), (.hipL, -1.0, 0, 0.15), (.hipR, -0.6, 0, -0.15), (.kneeL, 1.5, 0, 0), (.kneeR, 1.4, 0, 0),
                     (.shoulderL, -0.6, 0, 0.7), (.shoulderR, -0.6, 0, -0.7)]),
            body: SIMD3(0, -0.18, -0.2), rot: SIMD3(-2 * .pi, 0, 0), ease: .inQuad),
    ], blendOut: 0.2)

    /// Knockdown: hit the ground on the back, a small bounce, then lie still (held until the get-up).
    static let downLand = Clip(name: "downLand", keys: [
        Key(0.12, R([(.spine, 0.15, 0, 0), (.head, 0.35, 0, 0), (.shoulderL, -0.4, 0, 1.15), (.shoulderR, -0.4, 0, -1.15),
                     (.elbowL, -0.5, 0, 0), (.elbowR, -0.5, 0, 0), (.hipL, -0.35, 0, 0.12), (.hipR, -0.2, 0, -0.12),
                     (.kneeL, 0.5, 0, 0), (.kneeR, 0.3, 0, 0)]),
            body: SIMD3(0, -0.13, -0.2), rot: SIMD3(-1.5, 0, 0), ease: .inQuad),
        Key(0.2, R([(.spine, -0.1, 0, 0), (.head, 0.1, 0, 0)]), body: SIMD3(0, -0.05, -0.22), rot: SIMD3(-1.38, 0, 0), ease: .out),
        Key(0.32, R([(.spine, 0.05, 0, 0), (.head, 0.25, 0, 0), (.kneeL, 0.6, 0, 0)]),
            body: SIMD3(0, -0.14, -0.22), rot: SIMD3(-1.5, 0, 0), ease: .inQuad),
    ], hold: true)

    /// Get up from lying on the back: sit up, plant a knee, rise into the guard stance (~0.55 s).
    static let getUp = Clip(name: "getUp", keys: [
        Key(0.16, R([(.spine, 0.9, 0, 0), (.head, 0.2, 0, 0), (.shoulderL, -0.9, 0, 0.5), (.shoulderR, -0.9, 0, -0.5),
                     (.elbowL, -1.2, 0, 0), (.elbowR, -1.2, 0, 0), (.hipL, -1.6, 0, 0.1), (.hipR, -1.5, 0, -0.1),
                     (.kneeL, 2.0, 0, 0), (.kneeR, 1.9, 0, 0)]),
            body: SIMD3(0, -0.2, -0.12), rot: SIMD3(-0.55, 0, 0), ease: .out),
        Key(0.34, R([(.spine, 0.45, 0, 0), (.head, -0.1, 0, 0), (.shoulderL, -0.7, 0, 0.4), (.shoulderR, -0.6, 0, -0.4),
                     (.elbowL, -1.5, 0, 0), (.elbowR, -1.5, 0, 0), (.hipL, -1.45, 0, 0.1), (.kneeL, 1.9, 0, 0),
                     (.hipR, -0.15, 0, -0.1), (.kneeR, 1.7, 0, 0)]),
            body: SIMD3(0, -0.36, 0), rot: SIMD3(0, 0, 0), ease: .inOut),
        Key(0.5, FighterModel.stancePose, body: SIMD3(0, -0.04, 0), ease: .out),
    ], blendOut: 0.12)
}
