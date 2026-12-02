import simd

/// Roll-out of the 30 fps animation pass to every fighter.
///
/// - Moves that have a hand-keyed 30 fps version (Kai's pilot set: jab, cross, hook, body blow, roundhouse, backfist,
///   knee, side kick, uppercut, spinning hook kick) use it for EVERY style that throws that move.
/// - Every other strike / finisher is densified from its authored key poses with the same animation rules the
///   hand-keyed set follows, so it plays as 7–8 poses on the 30 fps grid instead of 3–4:
///   anticipation (a small counter-move before the wind-up) → wind-up → drive (most of the way, accelerating) →
///   impact (the authored strike, unchanged and on the same frame, so hits stay in sync) → hold → recoil part-way
///   back → settle; the animator then blends into guard.
@MainActor
enum ThirtyFrame {
    static let frame = 1.0 / 30

    static let handKeyed: [String: Clip] = [
        "jab": Moves.kaiJab, "cross": Moves.kaiCross, "hook": Moves.kaiHook, "bodyBlow": Moves.kaiBodyBlow,
        "roundhouse": Moves.kaiRoundhouse, "backfist": Moves.kaiBackfist, "knee": Moves.kaiKnee, "sideKick": Moves.kaiSideKick,
        "uppercut": Moves.kaiUppercut, "spinHookKick": Moves.kaiSpinHook,
    ]

    private static var cache: [String: Clip] = [:]

    /// The 30 fps version of a strike / finisher (hand-keyed when there is one, else densified). Cached by name.
    static func of(_ c: Clip) -> Clip {
        if let h = handKeyed[c.name] { return h }
        if let d = cache[c.name] { return d }
        let d = densify(c)
        cache[c.name] = d
        return d
    }

    private static func mix(_ a: Pose, _ b: Pose, _ t: Float) -> Pose {
        var o = a
        for (j, v) in b { o[j] = (a[j] ?? v) + (v - (a[j] ?? v)) * t }
        return o
    }

    /// Fill every joint any key touches, so the inserted poses are complete (missing joints read from the previous
    /// key, then the guard stance).
    private static func filled(_ keys: [Key], base: Pose) -> [Pose] {
        var running = base
        return keys.map { k in
            for (j, v) in k.pose { running[j] = v }
            return running
        }
    }

    static func densify(_ c: Clip) -> Clip {
        guard c.impact > 0, !c.hold, !c.loop,
              let iImpact = c.keys.firstIndex(where: { abs($0.t - c.impact) < 1e-6 }) else { return c }
        let base = FighterModel.stancePose
        let poses = filled(c.keys, base: base)
        let impact = c.keys[iImpact]
        let impactPose = poses[iImpact]
        var out: [Key] = []

        // 1. Anticipation + wind-up.
        if iImpact > 0 {
            let wind = c.keys[iImpact - 1]
            let windPose = poses[iImpact - 1]
            if c.keys[0].t >= 2 * frame - 1e-6 {
                // A small counter-move first: start toward the wind-up, sink and draw back.
                var a = Key(frame, mix(base, windPose, 0.45), body: (c.keys[0].body ?? .zero) * 0.5 + SIMD3(0, -0.02, -0.03),
                            rot: c.keys[0].rot.map { $0 * 0.4 }, ease: .inOut)
                a.t = min(frame, c.keys[0].t * 0.5)
                out.append(a)
            }
            for i in 0..<iImpact {
                var k = c.keys[i]
                k.pose = poses[i]
                out.append(k)
            }
            // 2. Drive: most of the way to the strike one frame before it lands, accelerating.
            if impact.t - wind.t >= 1.5 * frame {
                let dt = max(frame * 0.5, min(frame, (impact.t - wind.t) * 0.5))
                let body = (wind.body ?? .zero) + ((impact.body ?? .zero) - (wind.body ?? .zero)) * 0.6
                let rot: SIMD3<Float>? = (wind.rot != nil || impact.rot != nil)
                    ? (wind.rot ?? .zero) + ((impact.rot ?? .zero) - (wind.rot ?? .zero)) * 0.6 : nil
                out.append(Key(impact.t - dt, mix(windPose, impactPose, 0.6), body: body, rot: rot, ease: .inQuad))
            }
        }
        // 3. Impact (authored pose and time — the hit stays in sync with the engine).
        var imp = impact
        imp.pose = impactPose
        out.append(imp)
        // 4. Authored follow-through keys, or a one-frame hold.
        if iImpact + 1 < c.keys.count {
            for i in (iImpact + 1)..<c.keys.count {
                var k = c.keys[i]
                k.pose = poses[i]
                out.append(k)
            }
        } else {
            var hold = imp
            hold.t = imp.t + frame
            hold.ease = .out
            out.append(hold)
        }
        // 5. Recoil part-way back, then settle near guard (the animator blends the rest).
        let last = out[out.count - 1]
        let lastPose = poses[poses.count - 1]
        let lb = last.body ?? .zero
        let lr = last.rot
        out.append(Key(last.t + 2 * frame, mix(lastPose, base, 0.45), body: lb * 0.6, rot: lr, ease: .out))
        out.append(Key(last.t + 4 * frame, mix(lastPose, base, 0.8), body: lb * 0.25, rot: lr, ease: .inOut))

        var d = c
        d.keys = out
        d.blendOut = max(0.12, c.blendOut - 0.04)
        return d
    }
}
