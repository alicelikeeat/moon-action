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

    /// Whole-body tilt while flying / bursting (radians; applied at the model root by the battle screen's lean
    /// controller, pivoting at the hips). The clips only add a little extra curve on top.
    var flightPitch: Float {
        switch self {
        case .boxer: return 0.95
        case .kicker: return 1.05
        case .brawler: return 0.6
        case .artist: return 0.8
        case .dancer: return 1.1
        }
    }

    /// Held flight pose, designed around a single line of action (head → spine → trailing feet), asymmetric limbs
    /// (never twinned), the head counter-rotated against the tilt so the eyes stay on the target, and loose limbs
    /// trailing like drag. Shoulder −x raises the arm forward / overhead, +x sweeps it back; hip +x swings the leg back,
    /// −x lifts it forward; knee +x bends.
    var flightPose: Pose {
        switch self {
        case .boxer:
            // Superman flight: lead fist driven out along the travel line, rear fist chambered at the hip,
            // lead shoulder turned in, one leg straight and one folded behind.
            return Self.P([(.spine, 0.1, 0.18, 0), (.head, -0.85, -0.1, 0),
                           (.shoulderR, -2.75, 0, -0.08), (.elbowR, -0.05, 0, 0),
                           (.shoulderL, 0.35, 0, 0.3), (.elbowL, -1.7, 0, 0),
                           (.hipL, 0.35, 0, 0.04), (.kneeL, 0.2, 0, 0), (.hipR, 0.15, 0, -0.06), (.kneeR, 1.0, 0, 0)])
        case .kicker:
            // Glide: chest proud and leading, both arms swept straight back and a little out, rear knee folded.
            return Self.P([(.spine, -0.12, 0, 0), (.head, -0.9, 0, 0),
                           (.shoulderL, 1.4, 0, 0.38), (.elbowL, -0.1, 0, 0),
                           (.shoulderR, 1.35, 0, -0.32), (.elbowR, -0.15, 0, 0),
                           (.hipL, 0.3, 0, 0.05), (.kneeL, 0.15, 0, 0), (.hipR, 0.05, 0, -0.05), (.kneeR, 1.45, 0, 0)])
        case .brawler:
            // Shoulder charge: chin down behind a high cross guard, lead shoulder turned in, knees tucked under.
            return Self.P([(.spine, 0.45, 0.25, 0), (.head, -0.2, 0, 0),
                           (.shoulderL, -1.7, 0, 0.62), (.elbowL, -2.15, 0, 0),
                           (.shoulderR, -1.55, 0, -0.55), (.elbowR, -2.05, 0, 0),
                           (.hipL, -0.95, 0, 0.1), (.kneeL, 1.6, 0, 0), (.hipR, -0.35, 0, -0.1), (.kneeR, 1.1, 0, 0)])
        case .artist:
            // Ninja lean: arms trailing low behind like a cape, front knee drawn up, rear leg long, eyes level.
            return Self.P([(.spine, 0.3, 0, 0), (.head, -0.7, 0, 0),
                           (.shoulderL, 1.5, 0, 0.12), (.elbowL, -0.2, 0, 0),
                           (.shoulderR, 1.55, 0, -0.18), (.elbowR, -0.3, 0, 0),
                           (.hipL, -0.95, 0, 0.05), (.kneeL, 1.65, 0, 0), (.hipR, 0.55, 0, -0.05), (.kneeR, 0.3, 0, 0)])
        case .dancer:
            // Spear dive: arms together overhead, body long, legs together with the toes pointed.
            return Self.P([(.spine, -0.05, 0, 0), (.head, -0.45, 0, 0),
                           (.shoulderL, -2.9, 0, 0.1), (.elbowL, -0.08, 0, 0),
                           (.shoulderR, -2.9, 0, -0.1), (.elbowR, -0.08, 0, 0),
                           (.hipL, 0.2, 0, 0.03), (.kneeL, 0.05, 0, 0), (.hipR, 0.25, 0, -0.03), (.kneeR, 0.25, 0, 0)])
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
            Key(0.12, flightPose, body: SIMD3(0, 0.08, 0.3), rot: SIMD3(0.2, 0, spin * 0.6), ease: .snap),
            Key(0.34, flightPose, body: SIMD3(0, 0.1, 0.22), rot: SIMD3(0.15, 0, spin), ease: .inOut),
        ], blendOut: 0.1)
    }

    /// Short lunge (前冲) that opens every card: half-coil, snap into a lighter lean of the flight pose, hold, settle.
    var forwardLunge: Clip {
        let lean: Float = 0.15
        return Clip(name: "lunge-\(self)", keys: [
            Key(0.04, Self.coilPose, body: SIMD3(0, -0.1, -0.06), rot: SIMD3(0.05, 0, 0), ease: .out),
            Key(0.09, flightPose, body: SIMD3(0, 0, 0.22), rot: SIMD3(lean, 0, 0), ease: .snap),
            Key(0.22, flightPose, body: SIMD3(0, 0, 0.16), rot: SIMD3(lean * 0.9, 0, 0)),
        ], blendOut: 0.12)
    }

    /// Held flight (knockback recovery drift, long travel).
    var flight: Clip {
        Clip(name: "flight-\(self)", keys: [
            Key(0.1, flightPose, body: SIMD3(0, 0.08, 0.15), rot: SIMD3(0.15, 0, 0), ease: .out),
        ], hold: true)
    }
}
