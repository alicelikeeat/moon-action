import simd

/// Extra strikes so every move set has 8+ distinct blows: a 6–8 hit strike card never repeats a move.
extension Moves {
    private static func R2(_ e: [(Joint, Float, Float, Float)]) -> Pose {
        var p: Pose = [:]
        for (j, x, y, z) in e { p[j] = SIMD3(x, y, z) }
        return p
    }

    /// Hammer fist: fist raised high, then driven down across the guard.
    static let hammerFist = Clip(name: "hammerFist", keys: [
        Key(0.07, R2([(.spine, -0.2, 0.3, 0), (.shoulderR, -2.8, 0, -0.3), (.elbowR, -1.2, 0, 0), (.shoulderL, -1.0, 0, 0.4), (.elbowL, -1.8, 0, 0)]),
            body: SIMD3(0, 0.04, -0.02)),
        Key(0.12, R2([(.spine, 0.45, -0.2, 0), (.shoulderR, -1.2, 0, -0.1), (.elbowR, -0.3, 0, 0), (.kneeL, 0.9, 0, 0), (.kneeR, 0.9, 0, 0),
                      (.head, 0.2, 0, 0)]), body: SIMD3(0, -0.12, 0.14), ease: .snap),
        Key(0.2, R2([(.spine, 0.42, -0.2, 0), (.shoulderR, -1.15, 0, -0.1)]), body: SIMD3(0, -0.12, 0.14)),
    ], impact: 0.12, blendOut: 0.18)

    /// Spinning elbow: a fast turn that ends with the lead elbow cracking across.
    static let spinElbow = Clip(name: "spinElbow", keys: [
        Key(0.06, R2([(.spine, 0.1, 0.5, 0), (.shoulderL, -1.2, 0, 1.0), (.elbowL, -2.3, 0, 0)]), rot: SIMD3(0, 0.6, 0)),
        Key(0.1, R2([(.spine, 0.15, 0, 0), (.shoulderL, -1.3, 0, 0.6)]), body: SIMD3(0, -0.02, 0.06), rot: SIMD3(0, 2.4, 0), ease: .linear),
        Key(0.14, R2([(.spine, 0.2, -0.6, 0), (.shoulderL, -1.45, 0, -0.3), (.elbowL, -2.4, 0, 0), (.head, 0, 0.3, 0)]),
            body: SIMD3(0, -0.04, 0.14), rot: SIMD3(0, 2 * .pi - 0.25, 0), ease: .snap),
        Key(0.22, R2([(.spine, 0.2, -0.55, 0)]), body: SIMD3(0, -0.04, 0.14), rot: SIMD3(0, 2 * .pi - 0.25, 0)),
    ], impact: 0.14, blendOut: 0.18)

    /// Jumping knee: spring up, drive the knee in while pulling the arms down.
    static let jumpKnee = Clip(name: "jumpKnee", keys: [
        Key(0.06, R2([(.spine, 0.2, 0, 0), (.kneeL, 1.1, 0, 0), (.kneeR, 1.1, 0, 0), (.hipL, -0.6, 0, 0.1), (.hipR, -0.6, 0, -0.1)]),
            body: SIMD3(0, -0.12, 0)),
        Key(0.13, R2([(.spine, 0.35, 0, 0), (.hipR, -1.9, 0, 0), (.kneeR, 2.2, 0, 0), (.hipL, 0.2, 0, 0.05), (.kneeL, 0.3, 0, 0),
                      (.shoulderL, -1.6, 0, 0.3), (.elbowL, -1.4, 0, 0), (.shoulderR, -1.6, 0, -0.3), (.elbowR, -1.4, 0, 0)]),
            body: SIMD3(0, 0.35, 0.18), ease: .snap),
        Key(0.24, R2([(.hipR, -1.2, 0, 0), (.kneeR, 1.4, 0, 0)]), body: SIMD3(0, 0.05, 0.18), ease: .inQuad),
    ], impact: 0.13, blendOut: 0.2)

    /// Spinning back kick: turn away, then thrust the heel straight back into the opponent.
    static let backKick = Clip(name: "backKick", keys: [
        Key(0.07, R2([(.spine, 0.1, 0, 0), (.kneeR, 1.2, 0, 0), (.hipR, -0.4, 0, 0), (.head, 0, -0.9, 0)]), rot: SIMD3(0, 1.6, 0)),
        Key(0.14, R2([(.spine, 0.45, 0, 0), (.hipR, 1.25, 0, 0), (.kneeR, 0.05, 0, 0), (.hipL, -0.2, 0, 0.05), (.kneeL, 0.4, 0, 0),
                      (.head, 0.1, -1.0, 0), (.shoulderL, -0.6, 0, 0.6), (.shoulderR, -0.6, 0, -0.6)]),
            body: SIMD3(0, 0.02, 0.1), rot: SIMD3(0, .pi, 0), ease: .snap),
        Key(0.24, R2([(.hipR, 1.1, 0, 0), (.kneeR, 0.2, 0, 0)]), body: SIMD3(0, 0.02, 0.1), rot: SIMD3(0, .pi, 0)),
    ], impact: 0.14, blendOut: 0.22)

    /// Low kick: the lead leg whips into the thigh, hips turning over.
    static let lowKick = Clip(name: "lowKick", keys: [
        Key(0.06, R2([(.spine, 0, -0.3, 0), (.hipL, -0.4, 0, 0.4), (.kneeL, 1.2, 0, 0)])),
        Key(0.12, R2([(.spine, -0.1, 0.4, 0.1), (.hipL, -0.9, 0, -0.6), (.kneeL, 0.15, 0, 0), (.shoulderL, -0.5, 0, 0.8), (.shoulderR, -1.1, 0, -0.3)]),
            body: SIMD3(0, -0.03, 0.1), rot: SIMD3(0, 0.4, 0), ease: .snap),
        Key(0.2, R2([(.hipL, -0.7, 0, -0.5), (.kneeL, 0.3, 0, 0)]), body: SIMD3(0, -0.03, 0.1), rot: SIMD3(0, 0.4, 0)),
    ], impact: 0.12, blendOut: 0.18)
}
