import simd

/// Kai's move set (animation pilot): every strike is keyed on a 30 fps frame grid with 7–8 poses instead of 3 —
/// anticipation → load → drive → impact → hold → recoil → settle — using the chest, wrist and ankle joints, so
/// the weight visibly travels from the feet through the hips and torso into the fist / foot. Interpolated with
/// monotone cubic curves and layered with the animator's secondary motion (wrist whip, foot hang).
///
/// Conventions: left = lead side. shoulder −x raises the arm forward, +z spreads the left arm out (−z the right);
/// elbow −x bends; hip −x lifts the leg forward; knee +x bends; spine +x leans forward, +y turns the right shoulder
/// forward; head counter-turns to keep the eyes on the target. Body offset: x right, y up, z forward.
extension Moves {
    private static func F(_ frame: Int) -> Double { Double(frame) / 30 }
    private static func K(_ e: [(Joint, Float, Float, Float)]) -> Pose {
        var p: Pose = [:]
        for (j, x, y, z) in e { p[j] = SIMD3(x, y, z) }
        return p
    }

    /// Lead jab: tiny load on the back foot, the hips turn first, the arm shoots out and snaps straight, then
    /// retracts along the same line to the chin.
    static let kaiJab = Clip(name: "jab", keys: [
        Key(F(1), K([(.spine, 0.14, 0.34, 0), (.shoulderL, -0.9, 0, 0.35), (.elbowL, -1.95, 0, 0), (.kneeL, 0.95, 0, 0), (.kneeR, 0.82, 0, 0)]),
            body: SIMD3(0, -0.03, -0.03), ease: .inOut),
        Key(F(2), K([(.spine, 0.17, 0.0, 0), (.shoulderL, -1.3, 0, 0.2), (.elbowL, -1.0, 0, 0), (.hipL, -0.62, 0, 0.06)]),
            body: SIMD3(0, -0.03, 0.06), ease: .inQuad),
        Key(F(3), K([(.spine, 0.2, -0.45, 0), (.head, 0, 0.25, 0), (.shoulderL, -1.62, 0, 0.05), (.elbowL, -0.05, 0, 0),
                     (.shoulderR, -0.9, 0, -0.3), (.elbowR, -2.0, 0, 0), (.hipL, -0.75, 0, 0.06), (.kneeL, 0.6, 0, 0), (.kneeR, 0.75, 0, 0)]),
            body: SIMD3(0, -0.03, 0.15), ease: .snap),
        Key(F(4), K([(.spine, 0.2, -0.45, 0), (.shoulderL, -1.6, 0, 0.05), (.elbowL, -0.08, 0, 0)]), body: SIMD3(0, -0.03, 0.16)),
        Key(F(5), K([(.spine, 0.18, -0.2, 0), (.shoulderL, -1.35, 0, 0.15), (.elbowL, -0.9, 0, 0)]), body: SIMD3(0, -0.02, 0.12), ease: .out),
        Key(F(6), K([(.spine, 0.14, 0.1, 0), (.shoulderL, -1.1, 0, 0.28), (.elbowL, -1.6, 0, 0)]), body: SIMD3(0, -0.02, 0.07)),
        Key(F(7), K([(.spine, 0.1, 0.22, 0), (.head, 0, 0, 0), (.shoulderL, -1.0, 0, 0.3), (.elbowL, -1.75, 0, 0)]), body: SIMD3(0, -0.01, 0.03)),
    ], impact: F(3), blendOut: 0.14)

    /// Rear cross: weight loads onto the back leg, the back heel drives, hips then shoulders turn over, the arm
    /// arrives last and fully straight with the whole body behind it; head stays level on the target.
    static let kaiCross = Clip(name: "cross", keys: [
        Key(F(1), K([(.spine, 0.1, -0.3, 0), (.shoulderR, -0.6, 0, -0.4), (.elbowR, -2.0, 0, 0), (.kneeR, 0.95, 0, 0)]),
            body: SIMD3(0, -0.04, -0.05), ease: .inOut),
        Key(F(2), K([(.spine, 0.15, 0.0, 0), (.hipR, 0.35, 0, -0.06), (.kneeR, 0.55, 0, 0)]), body: SIMD3(0, -0.05, 0.04), ease: .inQuad),
        Key(F(3), K([(.spine, 0.22, 0.35, 0), (.shoulderR, -1.3, 0, -0.2), (.elbowR, -0.9, 0, 0)]), body: SIMD3(0, -0.05, 0.12), ease: .inQuad),
        Key(F(4), K([(.spine, 0.25, 0.6, 0), (.head, 0, -0.35, 0), (.shoulderR, -1.62, 0, -0.05), (.elbowR, -0.04, 0, 0),
                     (.shoulderL, -1.0, 0, 0.45), (.elbowL, -1.9, 0, 0), (.hipR, 0.5, 0, -0.06), (.kneeR, 0.25, 0, 0), (.kneeL, 0.7, 0, 0)]),
            body: SIMD3(0, -0.05, 0.21), ease: .snap),
        Key(F(5), K([(.spine, 0.25, 0.6, 0), (.shoulderR, -1.6, 0, -0.05), (.elbowR, -0.1, 0, 0)]), body: SIMD3(0, -0.05, 0.22)),
        Key(F(6), K([(.spine, 0.2, 0.4, 0), (.shoulderR, -1.2, 0, -0.2), (.elbowR, -1.2, 0, 0)]), body: SIMD3(0, -0.04, 0.16), ease: .out),
        Key(F(7), K([(.spine, 0.14, 0.3, 0), (.head, 0, -0.1, 0), (.shoulderR, -0.85, 0, -0.33), (.elbowR, -1.85, 0, 0)]),
            body: SIMD3(0, -0.02, 0.07)),
        Key(F(9), K([(.spine, 0.1, 0.25, 0), (.head, 0, -0.2, 0)]), body: SIMD3(0, -0.01, 0.02)),
    ], impact: F(4), blendOut: 0.15)

    /// Lead hook: the torso coils away, the elbow comes up level with the fist, the whole upper body whips round
    /// on the pivoting lead foot and follows through past the target.
    static let kaiHook = Clip(name: "hook", keys: [
        Key(F(1), K([(.spine, 0.1, 0.45, 0), (.shoulderL, -1.1, 0, 1.0), (.elbowL, -1.5, 0, 0), (.hipL, -0.45, 0, 0.06), (.kneeL, 0.95, 0, 0)]),
            body: SIMD3(0, -0.05, 0), ease: .inOut),
        Key(F(2), K([(.spine, 0.12, 0.62, 0.05), (.shoulderL, -1.05, 0, 1.3), (.elbowL, -1.55, 0, 0)]), body: SIMD3(0, -0.06, -0.02), ease: .inQuad),
        Key(F(3), K([(.spine, 0.15, 0.0, 0.05), (.shoulderL, -1.4, 0, 0.6), (.elbowL, -1.5, 0, 0)]), body: SIMD3(0, -0.05, 0.05), ease: .inQuad),
        Key(F(4), K([(.spine, 0.2, -0.8, 0.08), (.head, 0.1, 0.3, 0), (.shoulderL, -1.5, 0, -0.15), (.elbowL, -1.45, 0, 0),
                     (.shoulderR, -0.9, 0, -0.35), (.elbowR, -2.0, 0, 0), (.hipL, -0.4, 0, 0.06), (.kneeL, 0.8, 0, 0), (.kneeR, 0.6, 0, 0)]),
            body: SIMD3(0, -0.05, 0.12), rot: SIMD3(0, -0.25, 0), ease: .snap),
        Key(F(5), K([(.spine, 0.2, -0.92, 0.08), (.shoulderL, -1.45, 0, -0.35), (.elbowL, -1.45, 0, 0)]),
            body: SIMD3(0, -0.05, 0.13), rot: SIMD3(0, -0.3, 0)),
        Key(F(6), K([(.spine, 0.15, -0.5, 0), (.shoulderL, -1.3, 0, 0.2), (.elbowL, -1.7, 0, 0)]),
            body: SIMD3(0, -0.04, 0.1), rot: SIMD3(0, -0.15, 0), ease: .out),
        Key(F(8), K([(.spine, 0.1, 0.15, 0), (.head, 0, -0.1, 0), (.shoulderL, -1.05, 0, 0.3), (.elbowL, -1.75, 0, 0)]),
            body: SIMD3(0, -0.02, 0.05), rot: SIMD3(0, 0, 0)),
    ], impact: F(4), blendOut: 0.16)

    /// Rear knee: both hands reach to clinch, the hips thrust forward as the knee drives up, the hands pull the
    /// target down onto it.
    static let kaiKnee = Clip(name: "knee", keys: [
        Key(F(1), K([(.spine, 0.0, 0.1, 0), (.hipR, 0.3, 0, -0.06), (.kneeR, 0.6, 0, 0), (.shoulderL, -1.3, 0, 0.5), (.shoulderR, -1.3, 0, -0.5),
                     (.elbowL, -1.2, 0, 0), (.elbowR, -1.2, 0, 0)]), body: SIMD3(0, -0.04, -0.03), ease: .inOut),
        Key(F(2), K([(.spine, -0.1, 0, 0), (.hipR, -0.4, 0, 0), (.kneeR, 1.8, 0, 0)]), body: SIMD3(0, 0.0, 0.03), ease: .inQuad),
        Key(F(3), K([(.spine, 0.1, 0, 0), (.hipR, -1.1, 0, 0), (.kneeR, 2.2, 0, 0)]), body: SIMD3(0, 0.04, 0.08), ease: .inQuad),
        Key(F(4), K([(.spine, 0.35, 0, 0), (.hipR, -1.7, 0, 0.05), (.kneeR, 2.4, 0, 0), (.kneeL, 0.35, 0, 0),
                     (.shoulderL, -1.0, 0, 0.3), (.shoulderR, -1.0, 0, -0.3), (.elbowL, -2.1, 0, 0), (.elbowR, -2.1, 0, 0)]),
            body: SIMD3(0, 0.08, 0.16), ease: .snap),
        Key(F(5), K([(.hipR, -1.65, 0, 0.05), (.kneeR, 2.4, 0, 0)]), body: SIMD3(0, 0.08, 0.17)),
        Key(F(6), K([(.spine, 0.2, 0, 0), (.hipR, -0.8, 0, 0), (.kneeR, 1.6, 0, 0)]), body: SIMD3(0, 0.02, 0.12), ease: .out),
        Key(F(8), K([(.spine, 0.1, 0.2, 0), (.hipR, 0.1, 0, -0.06), (.kneeR, 0.8, 0, 0)]), body: SIMD3(0, -0.02, 0.06)),
    ], impact: F(4), blendOut: 0.16)

    /// Rear roundhouse: pivot on the lead foot, the knee chambers across the body, the hips turn over and the shin
    /// snaps out horizontally, then re-chambers before landing.
    static let kaiRoundhouse = Clip(name: "roundhouse", keys: [
        Key(F(1), K([(.spine, 0, 0.35, 0), (.hipR, -0.2, 0, -0.2), (.kneeR, 1.2, 0, 0), (.shoulderL, -1.2, 0, 0.6)]),
            body: SIMD3(0, -0.04, 0), rot: SIMD3(0, 0.25, 0), ease: .inOut),
        Key(F(2), K([(.spine, -0.1, 0.0, -0.15), (.hipR, -0.9, 0, -0.8), (.kneeR, 2.0, 0, 0), (.kneeL, 0.4, 0, 0)]),
            body: SIMD3(0, 0.03, 0.04), rot: SIMD3(0, -0.2, 0), ease: .inQuad),
        Key(F(3), K([(.spine, -0.2, -0.3, -0.25), (.hipR, -1.3, 0, -1.0), (.kneeR, 1.6, 0, 0)]),
            body: SIMD3(0, 0.04, 0.07), rot: SIMD3(0, -0.45, 0), ease: .inQuad),
        Key(F(4), K([(.spine, -0.28, -0.5, -0.32), (.hipR, -1.45, 0, -1.05), (.kneeR, 0.9, 0, 0)]),
            body: SIMD3(0, 0.04, 0.1), rot: SIMD3(0, -0.6, 0)),
        Key(F(5), K([(.spine, -0.32, -0.62, -0.36), (.hipR, -1.5, 0, -1.1), (.kneeR, 0.08, 0, 0), (.hipL, 0, 0, 0.1), (.kneeL, 0.25, 0, 0),
                     (.shoulderL, -0.9, 0, 1.1), (.shoulderR, 0.3, 0, -0.8), (.elbowR, -0.6, 0, 0)]),
            body: SIMD3(0, 0.05, 0.13), rot: SIMD3(0, -0.72, 0), ease: .snap),
        Key(F(6), K([(.hipR, -1.5, 0, -1.1), (.kneeR, 0.15, 0, 0)]), body: SIMD3(0, 0.05, 0.14), rot: SIMD3(0, -0.76, 0)),
        Key(F(7), K([(.spine, -0.15, -0.4, -0.2), (.hipR, -1.2, 0, -0.8), (.kneeR, 1.7, 0, 0)]),
            body: SIMD3(0, 0.03, 0.12), rot: SIMD3(0, -0.6, 0), ease: .out),
        Key(F(9), K([(.spine, 0.05, 0.0, 0), (.hipR, -0.2, 0, -0.2), (.kneeR, 0.9, 0, 0)]),
            body: SIMD3(0, 0, 0.08), rot: SIMD3(0, -0.2, 0)),
    ], impact: F(5), blendOut: 0.2)

    /// Lead backfist: the arm folds across the chest, then unrolls like a whip — elbow leads, the back of the fist
    /// cracks out sideways — and rolls straight back.
    static let kaiBackfist = Clip(name: "backfist", keys: [
        Key(F(1), K([(.spine, 0.1, 0.5, 0), (.shoulderL, -1.3, 0, -0.4), (.elbowL, -2.2, 0, 0)]), body: SIMD3(0, -0.03, -0.02), ease: .inOut),
        Key(F(2), K([(.spine, 0.12, 0.2, 0), (.shoulderL, -1.5, 0, 0.2), (.elbowL, -1.6, 0, 0)]), body: SIMD3(0, -0.03, 0.04), ease: .inQuad),
        Key(F(3), K([(.spine, 0.15, -0.55, 0), (.head, 0, 0.3, 0), (.shoulderL, -1.55, 0, 1.0), (.elbowL, -0.15, 0, 0),
                     (.shoulderR, -0.9, 0, -0.3), (.elbowR, -2.0, 0, 0)]), body: SIMD3(0, -0.02, 0.12), ease: .snap),
        Key(F(4), K([(.shoulderL, -1.55, 0, 1.1), (.elbowL, -0.2, 0, 0)]), body: SIMD3(0, -0.02, 0.12)),
        Key(F(5), K([(.spine, 0.12, -0.3, 0), (.shoulderL, -1.3, 0, 0.6), (.elbowL, -1.2, 0, 0)]), body: SIMD3(0, -0.02, 0.09), ease: .out),
        Key(F(7), K([(.spine, 0.1, 0.15, 0), (.head, 0, 0, 0), (.shoulderL, -1.05, 0, 0.35), (.elbowL, -1.7, 0, 0)]), body: SIMD3(0, -0.01, 0.04)),
    ], impact: F(3), blendOut: 0.14)

    /// Lead side kick: turn side-on, the knee chambers to the chest, the heel drives out in a straight line with the
    /// body leaning away as counterweight, re-chamber, step down.
    static let kaiSideKick = Clip(name: "sideKick", keys: [
        Key(F(1), K([(.spine, 0, 0.6, 0), (.kneeR, 1.0, 0, 0)]), body: SIMD3(0, -0.04, -0.05), rot: SIMD3(0, 0.5, 0), ease: .inOut),
        Key(F(2), K([(.spine, -0.2, 0.9, 0.2), (.hipL, -1.2, 0, 0.3), (.kneeL, 2.1, 0, 0)]),
            body: SIMD3(0, 0.02, 0), rot: SIMD3(0, 0.9, 0), ease: .inQuad),
        Key(F(3), K([(.spine, -0.35, 1.0, 0.35), (.hipL, -1.4, 0, 0.6), (.kneeL, 1.6, 0, 0)]),
            body: SIMD3(0, 0.03, 0.06), rot: SIMD3(0, 1.1, 0), ease: .inQuad),
        Key(F(4), K([(.hipL, -1.5, 0, 0.8), (.kneeL, 0.7, 0, 0)]), body: SIMD3(0, 0.04, 0.11), rot: SIMD3(0, 1.15, 0)),
        Key(F(5), K([(.spine, -0.45, 1.1, 0.45), (.hipL, -1.55, 0, 0.9), (.kneeL, 0.03, 0, 0), (.kneeR, 0.35, 0, 0),
                     (.shoulderL, -0.6, 0, 1.2), (.shoulderR, -1.2, 0, -0.3), (.elbowR, -1.9, 0, 0)]),
            body: SIMD3(0, 0.04, 0.16), rot: SIMD3(0, 1.2, 0), ease: .snap),
        Key(F(6), K([(.hipL, -1.55, 0, 0.9), (.kneeL, 0.08, 0, 0)]), body: SIMD3(0, 0.04, 0.17), rot: SIMD3(0, 1.2, 0)),
        Key(F(7), K([(.spine, -0.25, 0.9, 0.25), (.hipL, -1.3, 0, 0.5), (.kneeL, 1.9, 0, 0)]),
            body: SIMD3(0, 0.03, 0.14), rot: SIMD3(0, 1.0, 0), ease: .out),
        Key(F(9), K([(.spine, 0.05, 0.5, 0), (.hipL, -0.5, 0, 0.06), (.kneeL, 0.9, 0, 0)]),
            body: SIMD3(0, 0, 0.08), rot: SIMD3(0, 0.4, 0)),
    ], impact: F(5), blendOut: 0.2)

    /// Rear body blow: drop the level by bending the knees (not the back), turn the hips over and dig the fist up
    /// under the ribs.
    static let kaiBodyBlow = Clip(name: "bodyBlow", keys: [
        Key(F(1), K([(.spine, 0.1, -0.2, 0), (.shoulderR, -0.5, 0, -0.4), (.elbowR, -2.0, 0, 0), (.kneeL, 1.1, 0, 0), (.kneeR, 1.1, 0, 0)]),
            body: SIMD3(0, -0.08, -0.03), ease: .inOut),
        Key(F(2), K([(.spine, 0.3, 0.0, 0.1), (.kneeL, 1.3, 0, 0), (.kneeR, 1.2, 0, 0)]), body: SIMD3(0, -0.14, 0.02), ease: .inQuad),
        Key(F(3), K([(.spine, 0.4, 0.3, 0.15), (.shoulderR, -1.0, 0, -0.15), (.elbowR, -1.0, 0, 0)]), body: SIMD3(0, -0.15, 0.1), ease: .inQuad),
        Key(F(4), K([(.spine, 0.45, 0.55, 0.18), (.head, -0.15, -0.3, 0), (.shoulderR, -1.2, 0, 0.0), (.elbowR, -0.3, 0, 0),
                     (.shoulderL, -1.1, 0, 0.45), (.elbowL, -1.9, 0, 0), (.hipR, 0.4, 0, -0.06), (.kneeR, 0.6, 0, 0)]),
            body: SIMD3(0, -0.15, 0.18), ease: .snap),
        Key(F(5), K([(.shoulderR, -1.2, 0, 0.0), (.elbowR, -0.35, 0, 0)]), body: SIMD3(0, -0.15, 0.19)),
        Key(F(6), K([(.spine, 0.3, 0.3, 0.1), (.shoulderR, -0.8, 0, -0.3), (.elbowR, -1.6, 0, 0)]), body: SIMD3(0, -0.1, 0.13), ease: .out),
        Key(F(8), K([(.spine, 0.12, 0.25, 0), (.head, 0, -0.2, 0), (.kneeL, 0.9, 0, 0), (.kneeR, 0.75, 0, 0)]), body: SIMD3(0, -0.03, 0.05)),
    ], impact: F(4), blendOut: 0.16)

    /// Finisher — rising flame uppercut: sink deep with the fist chambered low, then the legs drive the whole body up
    /// behind a vertical arm, leaving the ground; hang at the top, drift down.
    static let kaiUppercut = Clip(name: "uppercut", keys: [
        Key(F(1), K([(.spine, 0.35, 0.3, 0.1), (.shoulderR, 0.4, 0, -0.3), (.elbowR, -2.2, 0, 0), (.hipL, -0.8, 0, 0.1),
                     (.kneeL, 1.4, 0, 0), (.kneeR, 1.4, 0, 0)]), body: SIMD3(0, -0.22, -0.02), ease: .inOut),
        Key(F(2), K([(.spine, 0.45, 0.45, 0.15), (.kneeL, 1.6, 0, 0), (.kneeR, 1.5, 0, 0)]), body: SIMD3(0, -0.28, 0), ease: .inQuad),
        Key(F(3), K([(.spine, 0.2, 0.2, 0.05), (.shoulderR, -1.2, 0, -0.2), (.elbowR, -1.6, 0, 0), (.kneeL, 1.0, 0, 0), (.kneeR, 0.8, 0, 0)]),
            body: SIMD3(0, -0.12, 0.08), ease: .inQuad),
        Key(F(4), K([(.spine, -0.1, -0.1, 0), (.shoulderR, -2.2, 0, -0.15), (.elbowR, -0.9, 0, 0), (.kneeL, 0.5, 0, 0), (.kneeR, 0.3, 0, 0)]),
            body: SIMD3(0, 0.05, 0.14)),
        Key(F(5), K([(.spine, -0.4, -0.3, 0), (.head, -0.4, 0, 0), (.shoulderR, -2.95, 0, -0.1), (.elbowR, -0.15, 0, 0),
                     (.shoulderL, 0.4, 0, 0.6), (.elbowL, -1.4, 0, 0), (.hipL, -0.2, 0, 0.1), (.kneeL, 0.3, 0, 0),
                     (.hipR, 0.35, 0, -0.1), (.kneeR, 0.6, 0, 0)]), body: SIMD3(0, 0.38, 0.22), ease: .snap),
        Key(F(7), K([(.spine, -0.35, -0.28, 0), (.shoulderR, -2.9, 0, -0.1)]), body: SIMD3(0, 0.45, 0.22)),
        Key(F(9), K([(.spine, -0.3, -0.25, 0)]), body: SIMD3(0, 0.42, 0.2)),
        Key(F(12), K([(.spine, -0.1, 0, 0), (.shoulderR, -2.4, 0, -0.1), (.elbowR, -0.6, 0, 0)]), body: SIMD3(0, 0.2, 0.12), ease: .inOut),
    ], impact: F(5), blendOut: 0.2)

    /// Finisher — spinning hook kick: a full turn on the lead foot, the rear leg swings out straight and the heel
    /// hooks in at the target, the turn completes and the leg lands.
    static let kaiSpinHook = Clip(name: "spinHookKick", keys: [
        Key(F(1), K([(.spine, 0.1, 0, 0), (.kneeL, 1.0, 0, 0), (.kneeR, 1.0, 0, 0)]), body: SIMD3(0, -0.07, 0), rot: SIMD3(0, 0.3, 0), ease: .inOut),
        Key(F(2), K([(.spine, 0, 0, 0)]), body: SIMD3(0, -0.03, 0.02), rot: SIMD3(0, 1.4, 0), ease: .inQuad),
        Key(F(3), K([(.spine, -0.2, 0, -0.2), (.hipR, -0.6, 0, -0.5), (.kneeR, 1.6, 0, 0)]), body: SIMD3(0, 0.05, 0.06), rot: SIMD3(0, 2.4, 0), ease: .linear),
        Key(F(4), K([(.spine, -0.35, 0, -0.35), (.hipR, -1.3, 0, -0.9), (.kneeR, 1.0, 0, 0)]), body: SIMD3(0, 0.07, 0.1), rot: SIMD3(0, 3.2, 0), ease: .linear),
        Key(F(5), K([(.hipR, -1.55, 0, -1.1), (.kneeR, 0.3, 0, 0), (.shoulderL, 0.2, 0, 1.2), (.shoulderR, 0.2, 0, -1.1),
                     (.elbowL, -0.4, 0, 0), (.elbowR, -0.4, 0, 0)]), body: SIMD3(0, 0.08, 0.12), rot: SIMD3(0, 3.9, 0), ease: .linear),
        Key(F(6), K([(.hipR, -1.6, 0, -1.15), (.kneeR, 1.4, 0, 0)]), body: SIMD3(0, 0.08, 0.14), rot: SIMD3(0, 4.5, 0), ease: .snap),
        Key(F(7), K([(.hipR, -1.2, 0, -0.8), (.kneeR, 1.6, 0, 0)]), body: SIMD3(0, 0.06, 0.14), rot: SIMD3(0, 5.4, 0)),
        Key(F(10), K([(.spine, 0.05, 0, 0), (.hipR, -0.3, 0, -0.2), (.kneeR, 0.9, 0, 0)]), body: SIMD3(0, 0, 0.12),
            rot: SIMD3(0, 2 * .pi, 0), ease: .inOut),
    ], impact: F(6), blendOut: 0.2)

    static let kaiStrikes: [Clip] = [kaiJab, kaiCross, kaiHook, kaiBodyBlow, kaiRoundhouse, kaiBackfist, kaiKnee, kaiSideKick]
    static let kaiFinishers: [Clip] = [kaiUppercut, kaiSpinHook]
}
