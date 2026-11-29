import simd

/// Victory animations: each fighter wins its own way (assigned in `MoveSets.victory`). All end on a held pose.
extension Moves {
    private static func V(_ e: [(Joint, Float, Float, Float)]) -> Pose {
        var p: Pose = [:]
        for (j, x, y, z) in e { p[j] = SIMD3(x, y, z) }
        return p
    }

    /// Fist to the sky (the classic).
    static var victoryFist: Clip { Moves.victory }

    /// Ki burst: crouch and clench, then explode upright with arms flung wide.
    static let victoryBurst = Clip(name: "victoryBurst", keys: [
        Key(0.25, V([(.spine, 0.35, 0, 0), (.shoulderL, 0.2, 0, 0.3), (.elbowL, -2.0, 0, 0), (.shoulderR, 0.2, 0, -0.3), (.elbowR, -2.0, 0, 0),
                     (.kneeL, 1.2, 0, 0), (.kneeR, 1.2, 0, 0), (.hipL, -0.7, 0, 0.2), (.hipR, -0.7, 0, -0.2), (.head, 0.3, 0, 0)]),
            body: SIMD3(0, -0.2, 0), ease: .inOut),
        Key(0.45, V([(.spine, -0.3, 0, 0), (.head, -0.4, 0, 0), (.shoulderL, -0.6, 0, 1.5), (.elbowL, -0.3, 0, 0),
                     (.shoulderR, -0.6, 0, -1.5), (.elbowR, -0.3, 0, 0), (.kneeL, 0.2, 0, 0), (.kneeR, 0.2, 0, 0),
                     (.hipL, -0.1, 0, 0.3), (.hipR, -0.1, 0, -0.3)]), body: SIMD3(0, 0.12, 0), ease: .snap),
        Key(0.9, V([(.spine, -0.25, 0, 0), (.head, -0.3, 0, 0)]), body: SIMD3(0, 0.08, 0), ease: .inOut),
    ], hold: true)

    /// Arms crossed, chin up, a slow look at the camera.
    static let victoryCrossArms = Clip(name: "victoryCrossArms", keys: [
        Key(0.3, V([(.shoulderL, -1.3, 0, -0.5), (.elbowL, -2.0, 0, 0), (.shoulderR, -1.2, 0, 0.5), (.elbowR, -2.0, 0, 0),
                    (.spine, -0.12, 0.2, 0), (.head, -0.15, -0.3, 0.1), (.hipL, -0.1, 0, 0.15), (.hipR, 0.05, 0, -0.15)]), ease: .inOut),
        Key(0.9, V([(.head, -0.2, 0.15, 0.05), (.spine, -0.12, 0, 0)]), ease: .inOut),
    ], hold: true)

    /// Point straight at the camera, other hand on the hip.
    static let victoryPoint = Clip(name: "victoryPoint", keys: [
        Key(0.15, V([(.spine, 0.1, -0.3, 0), (.shoulderR, -0.6, 0, -0.5), (.elbowR, -1.8, 0, 0)]), ease: .inOut),
        Key(0.32, V([(.spine, -0.05, 0.25, 0), (.shoulderR, -1.6, 0, -0.1), (.elbowR, -0.05, 0, 0), (.shoulderL, 0.2, 0, 0.6),
                     (.elbowL, -1.6, 0, 0), (.head, -0.1, -0.15, 0), (.hipL, -0.2, 0, 0.12), (.kneeL, 0.3, 0, 0)]),
            body: SIMD3(0, 0, 0.06), ease: .snap),
        Key(0.8, V([(.shoulderR, -1.58, 0, -0.1)]), body: SIMD3(0, 0, 0.05), ease: .inOut),
    ], hold: true)

    /// Spin and turn away, looking back over the shoulder.
    static let victoryTurnAway = Clip(name: "victoryTurnAway", keys: [
        Key(0.35, V([(.shoulderL, -0.3, 0, 1.0), (.shoulderR, -0.3, 0, -1.0), (.kneeL, 0.4, 0, 0), (.kneeR, 0.4, 0, 0)]),
            body: SIMD3(0, 0.04, 0), rot: SIMD3(0, .pi * 0.9, 0), ease: .inOut),
        Key(0.6, V([(.spine, -0.05, -0.7, 0), (.head, -0.05, -0.9, 0), (.shoulderL, 0.1, 0, 0.2), (.elbowL, -0.4, 0, 0),
                    (.shoulderR, 0.1, 0, -0.15), (.elbowR, -0.3, 0, 0)]), rot: SIMD3(0, .pi, 0), ease: .out),
        Key(1.0, V([(.head, -0.1, -0.95, 0)]), rot: SIMD3(0, .pi, 0), ease: .inOut),
    ], hold: true)

    /// Martial-arts salute: fist into palm in front of the chest, a short bow.
    static let victorySalute = Clip(name: "victorySalute", keys: [
        Key(0.3, V([(.shoulderR, -1.2, 0, 0.2), (.elbowR, -1.6, 0, 0), (.shoulderL, -1.15, 0, -0.15), (.elbowL, -1.5, 0, 0),
                    (.hipL, 0, 0, 0.05), (.hipR, 0, 0, -0.05), (.kneeL, 0.05, 0, 0), (.kneeR, 0.05, 0, 0), (.spine, 0, 0, 0)]), ease: .inOut),
        Key(0.65, V([(.spine, 0.35, 0, 0), (.head, 0.25, 0, 0)]), ease: .inOut),
        Key(1.05, V([(.spine, 0.02, 0, 0), (.head, -0.05, 0, 0)]), ease: .inOut),
    ], hold: true)

    /// Leap with an uppercut to the sky, land with the fist still raised.
    static let victorySkyPunch = Clip(name: "victorySkyPunch", keys: [
        Key(0.18, V([(.spine, 0.4, 0, 0), (.kneeL, 1.3, 0, 0), (.kneeR, 1.3, 0, 0), (.hipL, -0.8, 0, 0.1), (.hipR, -0.8, 0, -0.1),
                     (.shoulderR, 0.2, 0, -0.3), (.elbowR, -1.9, 0, 0)]), body: SIMD3(0, -0.2, 0), ease: .inOut),
        Key(0.4, V([(.spine, -0.25, 0, 0), (.shoulderR, -3.0, 0, -0.1), (.elbowR, -0.1, 0, 0), (.shoulderL, 0.2, 0, 0.5), (.elbowL, -1.4, 0, 0),
                    (.kneeL, 1.2, 0, 0), (.kneeR, 0.2, 0, 0), (.hipL, -0.9, 0, 0.1), (.hipR, 0.1, 0, -0.1), (.head, -0.4, 0, 0)]),
            body: SIMD3(0, 0.6, 0), ease: .snap),
        Key(0.7, V([(.kneeL, 0.9, 0, 0), (.kneeR, 0.9, 0, 0), (.hipL, -0.5, 0, 0.1), (.hipR, -0.5, 0, -0.1)]), body: SIMD3(0, -0.12, 0), ease: .inQuad),
        Key(1.0, V([(.kneeL, 0.4, 0, 0), (.kneeR, 0.3, 0, 0), (.hipL, -0.2, 0, 0.1), (.hipR, 0, 0, -0.1), (.spine, -0.15, 0, 0)]),
            body: SIMD3(0, 0, 0), ease: .out),
    ], hold: true)

    /// Float cross-legged in calm meditation, hands together.
    static let victoryMeditate = Clip(name: "victoryMeditate", keys: [
        Key(0.5, V([(.hipL, -1.5, 0.4, 0.5), (.kneeL, 2.4, 0, 0), (.hipR, -1.5, -0.4, -0.5), (.kneeR, 2.4, 0, 0),
                    (.shoulderL, -0.9, 0, -0.35), (.elbowL, -1.6, 0, 0), (.shoulderR, -0.9, 0, 0.35), (.elbowR, -1.6, 0, 0),
                    (.spine, 0, 0, 0), (.head, 0.1, 0, 0)]), body: SIMD3(0, 0.35, 0), ease: .inOut),
        Key(1.3, V([(.head, 0.15, 0, 0)]), body: SIMD3(0, 0.42, 0), ease: .inOut),
    ], hold: true)

    /// Hair flip into a hand-on-hip pose.
    static let victoryHairFlip = Clip(name: "victoryHairFlip", keys: [
        Key(0.3, V([(.shoulderR, -2.4, 0, -0.6), (.elbowR, -1.9, 0, 0), (.head, 0.2, 0.3, 0.2), (.spine, 0.05, 0.25, 0)]), ease: .inOut),
        Key(0.6, V([(.shoulderR, -2.75, 0, -0.95), (.elbowR, -1.1, 0, 0), (.head, -0.3, -0.3, -0.15), (.spine, -0.15, 0.2, 0)]), ease: .out),
        Key(1.0, V([(.shoulderR, 0.2, 0, -0.6), (.elbowR, -1.6, 0, 0), (.shoulderL, -0.4, 0, 0.3), (.elbowL, -0.6, 0, 0),
                    (.head, -0.1, -0.2, -0.12), (.spine, 0, 0.15, -0.1), (.hipR, -0.15, 0, -0.12), (.kneeR, 0.2, 0, 0)]),
            body: SIMD3(-0.04, 0, 0), rot: SIMD3(0, 0, 0.06), ease: .inOut),
    ], hold: true)

    /// Twirl and finish with one arm high, the other on the hip.
    static let victoryTwirl = Clip(name: "victoryTwirl", keys: [
        Key(0.15, V([(.kneeL, 0.6, 0, 0), (.kneeR, 0.6, 0, 0)]), body: SIMD3(0, -0.04, 0), ease: .inOut),
        Key(0.6, V([(.shoulderL, -0.4, 0, 1.3), (.elbowL, -0.3, 0, 0), (.shoulderR, -0.4, 0, -1.3), (.elbowR, -0.3, 0, 0)]),
            body: SIMD3(0, 0.06, 0), rot: SIMD3(0, 2 * .pi, 0), ease: .inOut),
        Key(0.85, V([(.shoulderL, 0.2, 0, 0.6), (.elbowL, -1.6, 0, 0), (.shoulderR, -2.6, 0, -0.4), (.elbowR, -0.3, 0, 0),
                     (.head, -0.1, 0.2, 0.15), (.spine, -0.05, -0.15, 0.1), (.hipL, -0.3, 0, 0.1), (.kneeL, 0.5, 0, 0)]),
            body: SIMD3(0.04, 0, 0), rot: SIMD3(0, 2 * .pi, -0.05), ease: .snap),
        Key(1.3, V([(.shoulderR, -2.55, 0, -0.4)]), body: SIMD3(0.04, 0, 0), rot: SIMD3(0, 2 * .pi, -0.05), ease: .inOut),
    ], hold: true)

    /// Taekwondo finish: high kick held, then set the leg down into a guard with the arm extended.
    static let victoryKick = Clip(name: "victoryKick", keys: [
        Key(0.25, V([(.spine, -0.3, 0.6, 0.3), (.hipR, -2.2, 0, -0.5), (.kneeR, 0.1, 0, 0), (.shoulderL, -0.4, 0, 0.9),
                     (.shoulderR, -0.3, 0, -1.0)]), body: SIMD3(0, 0.06, 0), rot: SIMD3(0, -0.6, 0), ease: .snap),
        Key(0.7, V([(.spine, -0.3, 0.6, 0.3), (.hipR, -2.15, 0, -0.5)]), body: SIMD3(0, 0.06, 0), rot: SIMD3(0, -0.6, 0)),
        Key(1.1, V([(.spine, 0.05, 0.5, 0), (.hipR, 0.25, 0, -0.1), (.kneeR, 0.6, 0, 0), (.hipL, -0.35, 0, 0.05), (.kneeL, 0.45, 0, 0),
                    (.shoulderL, -1.5, 0, 0.1), (.elbowL, -0.2, 0, 0), (.shoulderR, -0.6, 0, -0.3), (.elbowR, -1.9, 0, 0)]),
            body: SIMD3(0, -0.04, 0), rot: SIMD3(0, 0, 0), ease: .inOut),
    ], hold: true)

    /// All victory animations (viewer + custom fighter editor).
    static var victories: [(id: String, zh: String, en: String, clip: Clip)] {
        [("fist", "举拳", "Fist raise", victoryFist), ("burst", "气爆", "Ki burst", victoryBurst),
         ("crossArms", "抱臂", "Arms crossed", victoryCrossArms), ("point", "指向镜头", "Point", victoryPoint),
         ("turnAway", "转身回眸", "Turn away", victoryTurnAway), ("salute", "抱拳行礼", "Salute", victorySalute),
         ("skyPunch", "升空上勾拳", "Sky punch", victorySkyPunch), ("meditate", "悬浮冥想", "Meditate", victoryMeditate),
         ("hairFlip", "撩发叉腰", "Hair flip", victoryHairFlip), ("twirl", "旋转摆姿势", "Twirl", victoryTwirl),
         ("kick", "高踢收势", "Kick finish", victoryKick)]
    }
}
