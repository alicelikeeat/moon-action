import simd

/// Clips for the wave-2 special presentations (see `CoreBattleScreen.specialStyle`):
/// Orion's star rain (summon / command), Ivy's bloom sphere (lift / throw), Rook's meteor drop (dive / crater punch).
/// Same joint conventions as `Moves` (shoulder x < 0 raises the arm forward, -3 is straight overhead).
extension Moves {
    private static func S(_ e: [(Joint, Float, Float, Float)]) -> Pose {
        var p: Pose = [:]
        for (j, x, y, z) in e { p[j] = SIMD3(x, y, z) }
        return p
    }

    /// Star rain, part 1: right arm thrust straight up to call the lances, left hand at the hip, chest open.
    static let skySummon = Clip(name: "skySummon", keys: [
        Key(0.14, S([(.spine, -0.25, -0.2, 0), (.head, -0.45, 0, 0), (.shoulderR, -3.05, 0, -0.1), (.elbowR, -0.1, 0, 0),
                     (.shoulderL, 0.35, 0, 0.45), (.elbowL, -1.3, 0, 0), (.hipL, -0.2, 0, 0.12), (.hipR, 0.15, 0, -0.12),
                     (.kneeL, 0.35, 0, 0), (.kneeR, 0.2, 0, 0)]), body: SIMD3(0, 0.12, -0.04), ease: .snap),
        Key(0.5, S([(.spine, -0.3, -0.25, 0), (.head, -0.5, 0, 0), (.shoulderR, -3.1, 0, -0.05), (.elbowR, -0.05, 0, 0)]),
            body: SIMD3(0, 0.16, -0.05), ease: .inOut),
    ], hold: true)

    /// Star rain, part 2: the raised arm sweeps down to point at the opponent (the lances fall on the cue).
    static let skyCommand = Clip(name: "skyCommand", keys: [
        Key(0.06, S([(.spine, -0.2, -0.3, 0), (.shoulderR, -2.7, 0, -0.1), (.elbowR, -0.1, 0, 0)]), body: SIMD3(0, 0.14, -0.04)),
        Key(0.14, S([(.spine, 0.2, 0.25, 0), (.head, 0.05, 0, 0), (.shoulderR, -1.6, 0, 0.05), (.elbowR, 0, 0, 0),
                     (.shoulderL, 0.4, 0, 0.5), (.elbowL, -1.2, 0, 0), (.hipL, -0.6, 0, 0.1), (.kneeL, 0.7, 0, 0),
                     (.hipR, 0.4, 0, -0.1), (.kneeR, 0.3, 0, 0)]), body: SIMD3(0, 0, 0.1), ease: .snap),
        Key(0.7, S([(.spine, 0.15, 0.2, 0), (.shoulderR, -1.55, 0, 0.05)]), body: SIMD3(0, 0, 0.08), ease: .inOut),
    ], impact: 0.14, hold: true)

    /// Bloom sphere, part 1: both arms overhead holding a growing sphere, rising on the toes.
    static let sphereLift = Clip(name: "sphereLift", keys: [
        Key(0.16, S([(.spine, -0.2, 0, 0), (.head, -0.5, 0, 0), (.shoulderL, -2.85, 0, 0.35), (.elbowL, -0.45, 0, 0),
                     (.shoulderR, -2.85, 0, -0.35), (.elbowR, -0.45, 0, 0), (.hipL, -0.1, 0, 0.1), (.hipR, -0.1, 0, -0.1),
                     (.kneeL, 0.15, 0, 0), (.kneeR, 0.15, 0, 0)]), body: SIMD3(0, 0.14, 0), ease: .out),
        Key(0.9, S([(.spine, -0.28, 0, 0), (.head, -0.55, 0, 0), (.shoulderL, -2.95, 0, 0.45), (.shoulderR, -2.95, 0, -0.45),
                    (.elbowL, -0.55, 0, 0), (.elbowR, -0.55, 0, 0)]), body: SIMD3(0, 0.2, -0.04), ease: .inOut),
    ], hold: true)

    /// Bloom sphere, part 2: overhead two-handed throw, stepping into it.
    static let sphereThrow = Clip(name: "sphereThrow", keys: [
        Key(0.08, S([(.spine, -0.45, 0, 0), (.shoulderL, -3.1, 0, 0.3), (.shoulderR, -3.1, 0, -0.3), (.elbowL, -0.9, 0, 0),
                     (.elbowR, -0.9, 0, 0), (.hipR, 0.3, 0, -0.1), (.kneeR, 0.3, 0, 0)]), body: SIMD3(0, 0.16, -0.12)),
        Key(0.18, S([(.spine, 0.55, 0, 0), (.head, 0.2, 0, 0), (.shoulderL, -1.4, 0, 0.15), (.shoulderR, -1.4, 0, -0.15),
                     (.elbowL, -0.05, 0, 0), (.elbowR, -0.05, 0, 0), (.hipL, -0.85, 0, 0.1), (.kneeL, 0.9, 0, 0),
                     (.hipR, 0.45, 0, -0.1), (.kneeR, 0.2, 0, 0)]), body: SIMD3(0, -0.04, 0.22), ease: .snap),
        Key(0.6, S([(.spine, 0.35, 0, 0), (.shoulderL, -1.2, 0, 0.2), (.shoulderR, -1.2, 0, -0.2)]), body: SIMD3(0, -0.02, 0.18), ease: .inOut),
    ], impact: 0.18, hold: true)

    /// Meteor drop, airborne: head-first dive, right fist leading, body pitched toward the ground.
    static let meteorDive = Clip(name: "meteorDive", keys: [
        Key(0.12, S([(.spine, 0.5, 0, 0), (.head, -0.3, 0, 0), (.shoulderR, -2.2, 0, 0.1), (.elbowR, -0.1, 0, 0),
                     (.shoulderL, 0.5, 0, 0.8), (.elbowL, -1.2, 0, 0), (.hipL, -0.3, 0, 0.15), (.kneeL, 1.4, 0, 0),
                     (.hipR, 0.25, 0, -0.1), (.kneeR, 1.1, 0, 0)]), body: SIMD3(0, 0, 0.1), rot: SIMD3(0.9, 0, 0), ease: .snap),
    ], hold: true)

    /// Meteor drop, landing: knee down, fist driven into the ground (crater punch).
    static let craterPunch = Clip(name: "craterPunch", keys: [
        Key(0.06, S([(.spine, 0.7, 0.2, 0), (.head, 0.1, 0, 0), (.shoulderR, -0.6, 0, 0.1), (.elbowR, -0.05, 0, 0),
                     (.shoulderL, 0.3, 0, 0.9), (.elbowL, -1.0, 0, 0), (.hipL, -1.4, 0, 0.2), (.kneeL, 1.6, 0, 0),
                     (.hipR, 0.4, 0, -0.15), (.kneeR, 1.9, 0, 0)]), body: SIMD3(0, -0.42, 0.12), rot: SIMD3(0, 0, 0), ease: .snap),
        Key(0.45, S([(.spine, 0.6, 0.15, 0)]), body: SIMD3(0, -0.38, 0.1), ease: .inOut),
    ], impact: 0.06, blendOut: 0.28)
}
