import simd

/// Movement in the Dragon Ball style, per fighting style. Built on the anime "limited animation" rules: a strong
/// anticipation pose (centre of gravity dropped, limbs pulled in), an explosive snap into the key pose, then the key
/// pose is *held* while the body travels (the aura and speed lines carry the motion), and a braking flare at the end.
///
///  - `flight`: the held travel pose (Superman fist, glide, cross-guard charge, ninja lean, corkscrew dive);
///  - `burst` (爆冲): long chase — coil → launch → hold the flight pose;
///  - `forwardLunge` (前冲): the short lunge every card starts with — a snap into a lean, held, then back to guard.
extension FightStyle {
    private static func P(_ e: [(Joint, Float, Float, Float)]) -> Pose {
        var p: Pose = [:]
        for (j, x, y, z) in e { p[j] = SIMD3(x, y, z) }
        return p
    }

    /// Body pitch of the flight pose (0 upright, ~1.2 almost horizontal).
    var flightPitch: Float {
        switch self {
        case .boxer: return 1.0
        case .kicker: return 1.15
        case .brawler: return 0.6
        case .artist: return 0.8
        case .dancer: return 1.25
        }
    }

    /// Held flight pose. Shoulder −x raises the arm forward, +x sweeps it back; hip −x lifts the leg forward.
    var flightPose: Pose {
        switch self {
        case .boxer:
            // Superman flight: lead fist punched out along the travel line, other fist chambered, legs trailing.
            return Self.P([(.spine, 0.15, 0.1, 0), (.head, -0.7, 0, 0),
                           (.shoulderR, -2.5, 0, -0.1), (.elbowR, -0.05, 0, 0),
                           (.shoulderL, 0.5, 0, 0.35), (.elbowL, -1.9, 0, 0),
                           (.hipL, 0.25, 0, 0.05), (.kneeL, 0.35, 0, 0), (.hipR, 0.4, 0, -0.05), (.kneeR, 0.15, 0, 0)])
        case .kicker:
            // Glide: chest leading, arms swept straight back, one knee folded.
            return Self.P([(.spine, 0.2, 0, 0), (.head, -0.8, 0, 0),
                           (.shoulderL, 1.25, 0, 0.3), (.elbowL, -0.15, 0, 0),
                           (.shoulderR, 1.25, 0, -0.3), (.elbowR, -0.15, 0, 0),
                           (.hipL, 0.2, 0, 0.05), (.kneeL, 0.2, 0, 0), (.hipR, 0.5, 0, -0.05), (.kneeR, 1.3, 0, 0)])
        case .brawler:
            // Shoulder charge behind a cross guard, knees tucked.
            return Self.P([(.spine, 0.5, 0.15, 0), (.head, -0.25, 0, 0),
                           (.shoulderL, -1.65, 0, 0.6), (.elbowL, -2.1, 0, 0),
                           (.shoulderR, -1.65, 0, -0.6), (.elbowR, -2.1, 0, 0),
                           (.hipL, -0.9, 0, 0.1), (.kneeL, 1.5, 0, 0), (.hipR, -0.5, 0, -0.1), (.kneeR, 1.2, 0, 0)])
        case .artist:
            // Ninja lean: arms trailing low behind, one leg drawn up, eyes on the target.
            return Self.P([(.spine, 0.45, 0, 0), (.head, -0.5, 0, 0),
                           (.shoulderL, 1.45, 0, 0.15), (.elbowL, -0.25, 0, 0),
                           (.shoulderR, 1.45, 0, -0.15), (.elbowR, -0.25, 0, 0),
                           (.hipL, -0.8, 0, 0.05), (.kneeL, 1.5, 0, 0), (.hipR, 0.45, 0, -0.05), (.kneeR, 0.4, 0, 0)])
        case .dancer:
            // Corkscrew dive: arms together overhead like a spear, legs together, toes pointed.
            return Self.P([(.spine, 0.1, 0, 0), (.head, -0.6, 0, 0),
                           (.shoulderL, -2.85, 0, 0.12), (.elbowL, -0.1, 0, 0),
                           (.shoulderR, -2.85, 0, -0.12), (.elbowR, -0.1, 0, 0),
                           (.hipL, 0.15, 0, 0.03), (.kneeL, 0.05, 0, 0), (.hipR, 0.15, 0, -0.03), (.kneeR, 0.05, 0, 0)])
        }
    }

    /// Anticipation: crouched, fists pulled to the chest, leaning back a touch (the coil before the burst).
    private static let coilPose: Pose = P([(.spine, 0.45, 0, 0), (.head, -0.35, 0, 0),
                                           (.shoulderL, 0.35, 0, 0.55), (.elbowL, -2.3, 0, 0),
                                           (.shoulderR, 0.35, 0, -0.55), (.elbowR, -2.3, 0, 0),
                                           (.hipL, -1.3, 0, 0.12), (.kneeL, 1.8, 0, 0), (.hipR, -1.0, 0, -0.12), (.kneeR, 1.6, 0, 0)])

    /// Long chase (爆冲): coil 0.07 s → explosive snap into the flight pose → held while travelling.
    var burst: Clip {
        let spin: Float = self == .dancer ? 2 * .pi : 0
        return Clip(name: "burst-\(self)", keys: [
            Key(0.07, Self.coilPose, body: SIMD3(0, -0.2, -0.14), rot: SIMD3(-0.15, 0, 0), ease: .out),
            Key(0.12, flightPose, body: SIMD3(0, 0.08, 0.3), rot: SIMD3(flightPitch, 0, spin * 0.6), ease: .snap),
            Key(0.34, flightPose, body: SIMD3(0, 0.1, 0.22), rot: SIMD3(flightPitch * 0.95, 0, spin), ease: .inOut),
        ], blendOut: 0.1)
    }

    /// Short lunge (前冲) that opens every card: half-coil, snap into a lighter lean of the flight pose, hold, settle.
    var forwardLunge: Clip {
        let lean = flightPitch * 0.6
        return Clip(name: "lunge-\(self)", keys: [
            Key(0.04, Self.coilPose, body: SIMD3(0, -0.1, -0.06), rot: SIMD3(0.05, 0, 0), ease: .out),
            Key(0.09, flightPose, body: SIMD3(0, 0, 0.22), rot: SIMD3(lean, 0, 0), ease: .snap),
            Key(0.22, flightPose, body: SIMD3(0, 0, 0.16), rot: SIMD3(lean * 0.9, 0, 0)),
        ], blendOut: 0.12)
    }

    /// Held flight (knockback recovery drift, long travel).
    var flight: Clip {
        Clip(name: "flight-\(self)", keys: [
            Key(0.1, flightPose, body: SIMD3(0, 0.08, 0.15), rot: SIMD3(flightPitch, 0, 0), ease: .out),
        ], hold: true)
    }
}
