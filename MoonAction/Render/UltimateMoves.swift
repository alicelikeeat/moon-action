import simd

/// Ultimate and special choreography clips. Joint conventions: shoulder −x raises the arm forward / overhead, +x
/// sweeps it back, z spreads it sideways; elbow −x bends; hip −x lifts the leg forward; knee +x bends; spine +x leans
/// forward, y twists. Every clip is built as anticipation → snap into the key pose → a held, readable pose.
extension Moves {
    private static func U(_ e: [(Joint, Float, Float, Float)]) -> Pose {
        var p: Pose = [:]
        for (j, x, y, z) in e { p[j] = SIMD3(x, y, z) }
        return p
    }

    /// Ultimate power-up (≈1 s): drop into a crouch with the arms crossed in front, tremble as the power builds, then
    /// explode open — chest up, arms flung wide and back, head thrown back in a roar, feet planted wide. Held.
    static let ultPowerUp = Clip(name: "ultPowerUp", keys: [
        Key(0.16, U([(.spine, 0.55, 0, 0), (.head, 0.3, 0, 0),
                     (.shoulderL, -1.25, 0, 0.65), (.elbowL, -2.25, 0, 0), (.shoulderR, -1.25, 0, -0.65), (.elbowR, -2.25, 0, 0),
                     (.hipL, -0.9, 0, 0.3), (.kneeL, 1.3, 0, 0), (.hipR, -0.6, 0, -0.3), (.kneeR, 1.2, 0, 0)]),
            body: SIMD3(0, -0.24, -0.05), ease: .out),
        Key(0.42, U([(.spine, 0.62, 0.05, 0), (.head, 0.35, 0, 0),
                     (.shoulderL, -1.3, 0, 0.7), (.elbowL, -2.3, 0, 0), (.shoulderR, -1.3, 0, -0.7), (.elbowR, -2.3, 0, 0),
                     (.hipL, -0.95, 0, 0.32), (.kneeL, 1.4, 0, 0), (.hipR, -0.65, 0, -0.32), (.kneeR, 1.3, 0, 0)]),
            body: SIMD3(0, -0.27, -0.05), ease: .inQuad),
        Key(0.52, U([(.spine, -0.4, 0, 0), (.head, -0.6, 0, 0),
                     (.shoulderL, 0.45, 0, 1.35), (.elbowL, -0.35, 0, 0), (.shoulderR, 0.45, 0, -1.35), (.elbowR, -0.35, 0, 0),
                     (.hipL, -0.3, 0, 0.45), (.kneeL, 0.45, 0, 0), (.hipR, 0.15, 0, -0.45), (.kneeR, 0.4, 0, 0)]),
            body: SIMD3(0, -0.04, -0.04), ease: .snap),
        Key(0.9, U([(.spine, -0.32, 0, 0), (.head, -0.5, 0, 0),
                    (.shoulderL, 0.4, 0, 1.3), (.elbowL, -0.4, 0, 0), (.shoulderR, 0.4, 0, -1.3), (.elbowR, -0.4, 0, 0)]),
            body: SIMD3(0, -0.06, -0.04), ease: .inOut),
    ], hold: true)

    /// Rush blow with full weight (ultimate): a deep hip-driven straight with the body lunging through the target.
    static let ultRushBlow = Clip(name: "ultRushBlow", keys: [
        Key(0.07, U([(.spine, 0.2, 0.55, 0), (.shoulderR, 0.5, 0, -0.3), (.elbowR, -2.2, 0, 0), (.shoulderL, -1.1, 0, 0.4),
                     (.elbowL, -1.9, 0, 0), (.hipL, -0.8, 0, 0.1), (.kneeL, 1.0, 0, 0), (.hipR, 0.3, 0, -0.1), (.kneeR, 0.8, 0, 0)]),
            body: SIMD3(0, -0.1, -0.1)),
        Key(0.12, U([(.spine, 0.35, -0.65, 0), (.shoulderR, -1.65, 0, -0.05), (.elbowR, -0.03, 0, 0), (.shoulderL, 0.3, 0, 0.5),
                     (.elbowL, -1.6, 0, 0), (.hipL, -0.9, 0, 0.1), (.kneeL, 0.6, 0, 0), (.hipR, 0.6, 0, -0.1), (.kneeR, 0.2, 0, 0)]),
            body: SIMD3(0, -0.08, 0.32), ease: .snap),
        Key(0.22, U([(.spine, 0.3, -0.6, 0), (.shoulderR, -1.6, 0, -0.05), (.elbowR, -0.08, 0, 0)]), body: SIMD3(0, -0.08, 0.3)),
    ], impact: 0.12, blendOut: 0.14)

    /// Launching uppercut (ultimate): sink low with the fist chambered at the hip, then explode upward — the whole body
    /// rises behind the punch, arm vertical, toes leaving the ground. Held at the top.
    static let ultLaunch = Clip(name: "ultLaunch", keys: [
        Key(0.08, U([(.spine, 0.65, 0.3, 0), (.head, 0.2, 0, 0), (.shoulderR, 0.65, 0, -0.25), (.elbowR, -2.3, 0, 0),
                     (.shoulderL, -0.9, 0, 0.5), (.elbowL, -1.8, 0, 0), (.hipL, -1.1, 0, 0.15), (.kneeL, 1.7, 0, 0),
                     (.hipR, -0.4, 0, -0.15), (.kneeR, 1.4, 0, 0)]),
            body: SIMD3(0, -0.3, -0.05), ease: .out),
        Key(0.16, U([(.spine, -0.45, -0.3, 0), (.head, -0.55, 0, 0), (.shoulderR, -2.95, 0, -0.1), (.elbowR, -0.15, 0, 0),
                     (.shoulderL, 0.5, 0, 0.6), (.elbowL, -1.4, 0, 0), (.hipL, -0.2, 0, 0.1), (.kneeL, 0.2, 0, 0),
                     (.hipR, 0.35, 0, -0.1), (.kneeR, 0.5, 0, 0)]),
            body: SIMD3(0, 0.4, 0.22), ease: .snap),
        Key(0.36, U([(.spine, -0.35, -0.25, 0), (.shoulderR, -2.9, 0, -0.1), (.elbowR, -0.2, 0, 0), (.kneeR, 0.9, 0, 0)]),
            body: SIMD3(0, 0.45, 0.2)),
    ], impact: 0.16, hold: true)

    /// Overhead hammer (ultimate air slam): fists clasped high behind the head with the back arched, knees tucked, then
    /// a full-body fold driving both fists down through the target.
    static let ultAirSmash = Clip(name: "ultAirSmash", keys: [
        Key(0.1, U([(.spine, -0.45, 0, 0), (.head, -0.3, 0, 0), (.shoulderL, -3.0, 0, 0.12), (.elbowL, -0.7, 0, 0),
                    (.shoulderR, -3.0, 0, -0.12), (.elbowR, -0.7, 0, 0), (.hipL, -1.2, 0, 0.1), (.kneeL, 1.5, 0, 0),
                    (.hipR, -1.0, 0, -0.1), (.kneeR, 1.4, 0, 0)]),
            body: SIMD3(0, 0.12, -0.05), ease: .out),
        Key(0.18, U([(.spine, 0.95, 0, 0), (.head, 0.35, 0, 0), (.shoulderL, -0.85, 0, 0.1), (.elbowL, -0.1, 0, 0),
                     (.shoulderR, -0.85, 0, -0.1), (.elbowR, -0.1, 0, 0), (.hipL, -0.5, 0, 0.1), (.kneeL, 0.6, 0, 0),
                     (.hipR, -0.3, 0, -0.1), (.kneeR, 0.5, 0, 0)]),
            body: SIMD3(0, -0.1, 0.18), rot: SIMD3(0.35, 0, 0), ease: .snap),
        Key(0.34, U([(.spine, 0.85, 0, 0), (.head, 0.25, 0, 0)]), body: SIMD3(0, -0.12, 0.18), rot: SIMD3(0.3, 0, 0)),
    ], impact: 0.18, hold: true)

    /// Final charge: a deep wide stance turned sideways, both hands cupped together at the rear hip around the energy,
    /// eyes locked on the target. Held while the energy builds.
    static let ultFinisherCharge = Clip(name: "ultFinisherCharge", keys: [
        Key(0.18, U([(.spine, 0.2, 1.05, 0), (.head, -0.05, -0.95, 0), (.shoulderL, 0.7, 0, 0.05), (.elbowL, -1.9, 0, 0),
                     (.shoulderR, 0.8, 0, -0.05), (.elbowR, -1.85, 0, 0), (.hipL, -1.0, 0, 0.35), (.kneeL, 1.35, 0, 0),
                     (.hipR, 0.45, 0, -0.3), (.kneeR, 1.05, 0, 0)]),
            body: SIMD3(0, -0.26, -0.15), ease: .out),
        Key(0.4, U([(.spine, 0.25, 1.15, 0.05), (.head, -0.1, -1.0, 0), (.shoulderL, 0.8, 0, 0.05), (.elbowL, -1.95, 0, 0),
                    (.shoulderR, 0.9, 0, -0.05), (.elbowR, -1.9, 0, 0), (.hipL, -1.05, 0, 0.38), (.kneeL, 1.45, 0, 0),
                    (.hipR, 0.5, 0, -0.32), (.kneeR, 1.1, 0, 0)]),
            body: SIMD3(0, -0.3, -0.18), ease: .inOut),
    ], hold: true)

    /// Final release: the torso whips square, both palms thrust out together, front knee driving forward, then the
    /// recoil holds the beam.
    static let ultFinisherFire = Clip(name: "ultFinisherFire", keys: [
        Key(0.06, U([(.spine, -0.1, 0, 0), (.head, 0, 0, 0), (.shoulderL, -1.6, 0, -0.18), (.elbowL, -0.04, 0, 0),
                     (.shoulderR, -1.6, 0, 0.18), (.elbowR, -0.04, 0, 0), (.hipL, -0.75, 0, 0.2), (.kneeL, 0.55, 0, 0),
                     (.hipR, 0.55, 0, -0.2), (.kneeR, 0.35, 0, 0)]),
            body: SIMD3(0, -0.1, 0.22), ease: .snap),
        Key(0.3, U([(.spine, -0.2, 0, 0), (.shoulderL, -1.55, 0, -0.18), (.shoulderR, -1.55, 0, 0.18)]),
            body: SIMD3(0, -0.12, 0.0), ease: .out),
    ], impact: 0.06, hold: true)

    /// Special charge (beam fighters): step back and sink, hands cupped at the rear hip with the energy crackling
    /// between them; the stance deepens as it grows. Held until the release.
    static let kiChargeBig = Clip(name: "kiChargeBig", keys: [
        Key(0.1, U([(.spine, 0.1, 0.5, 0), (.head, 0, -0.45, 0), (.shoulderL, 0.2, 0, 0.3), (.elbowL, -1.4, 0, 0),
                    (.shoulderR, 0.3, 0, -0.3), (.elbowR, -1.3, 0, 0), (.hipL, -0.5, 0, 0.2), (.kneeL, 0.7, 0, 0),
                    (.hipR, 0.3, 0, -0.2), (.kneeR, 0.6, 0, 0)]),
            body: SIMD3(0, -0.12, -0.22), ease: .out),
        Key(0.3, U([(.spine, 0.18, 1.0, 0), (.head, -0.05, -0.9, 0), (.shoulderL, 0.7, 0, 0.05), (.elbowL, -1.85, 0, 0),
                    (.shoulderR, 0.8, 0, -0.05), (.elbowR, -1.8, 0, 0), (.hipL, -0.95, 0, 0.3), (.kneeL, 1.3, 0, 0),
                    (.hipR, 0.45, 0, -0.28), (.kneeR, 1.0, 0, 0)]),
            body: SIMD3(0, -0.25, -0.2), ease: .inOut),
        Key(0.6, U([(.spine, 0.22, 1.08, 0.04), (.head, -0.08, -0.95, 0), (.kneeL, 1.4, 0, 0), (.kneeR, 1.08, 0, 0)]),
            body: SIMD3(0, -0.28, -0.22), ease: .inOut),
    ], hold: true)
}
