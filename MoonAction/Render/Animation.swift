import SceneKit
import simd

// MARK: - Keyframe clips

/// Easing applied over the segment that ends at a key.
enum Ease {
    case linear, inOut, out, inQuad, snap   // snap: very fast start, long settle (strikes)

    func f(_ x: Float) -> Float {
        let t = max(0, min(1, x))
        switch self {
        case .linear: return t
        case .inOut: return t * t * (3 - 2 * t)
        case .out: return 1 - (1 - t) * (1 - t)
        case .inQuad: return t * t
        case .snap: return 1 - pow(1 - t, 4)
        }
    }
}

/// One keyframe: joint rotations (unlisted joints carry over), plus optional body offset / rotation.
struct Key {
    var t: Double
    var pose: Pose = [:]
    var body: SIMD3<Float>? = nil      // offset from the hover rest position (x right, y up, z forward)
    var rot: SIMD3<Float>? = nil       // body euler (lean / spin / tumble)
    var ease: Ease = .out

    init(_ t: Double, _ pose: Pose = [:], body: SIMD3<Float>? = nil, rot: SIMD3<Float>? = nil, ease: Ease = .out) {
        self.t = t
        self.pose = pose
        self.body = body
        self.rot = rot
        self.ease = ease
    }
}

/// A move: anticipation → strike (impact) → hold → automatic blend back to the guard stance.
struct Clip {
    let name: String
    var keys: [Key]
    var impact: Double = 0          // time of the hit / release frame
    var hold = false                // stay on the last key until another clip plays
    var loop = false
    var blendOut = 0.16             // time to settle back into the stance afterwards
    var duration: Double { keys.last?.t ?? 0 }
}

// MARK: - Animator

/// Plays clips on a fighter's joints + body node. Driven by game time (`tick(dt)`), so hit stop and
/// slow motion freeze / slow animation exactly like the rest of the fight.
@MainActor
final class Animator {
    private let joints: [Joint: SCNNode]
    private let body: SCNNode
    private let rest: SIMD3<Float>

    private struct Track {
        var times: [Double]
        var values: [SIMD3<Float>]
        var eases: [Ease]
    }
    private var tracks: [Joint: Track] = [:]
    private var bodyTrack: Track?
    private var rotTrack: Track?
    private(set) var clip: Clip?
    private var t: Double = 0
    private var idleT: Double = 0
    private(set) var idling = true

    /// Current values (what is on screen).
    private var cur: [Joint: SIMD3<Float>] = [:]
    private var curBody = SIMD3<Float>(repeating: 0)
    private var curRot = SIMD3<Float>(repeating: 0)

    var base: Pose = FighterModel.stancePose

    init(joints: [Joint: SCNNode], body: SCNNode, rest: SIMD3<Float>) {
        self.joints = joints
        self.body = body
        self.rest = rest
        for (j, n) in joints { cur[j] = n.simdEulerAngles }
    }

    var playing: String? { idling ? nil : clip?.name }
    var isHolding: Bool { !idling && (clip?.hold == true || clip?.loop == true) }

    /// Snap every channel to a pose (no blend).
    func set(_ pose: Pose) {
        for (j, v) in pose { cur[j] = v }
        curBody = .zero
        curRot = .zero
        idling = true
        clip = nil
        write()
    }

    /// Called once when a clip passes its impact frame (squash & stretch, sparks, etc.).
    var onImpact: ((Clip) -> Void)?
    private var impactFired = false

    /// Blend timing (game feel). Knockdown / knockback reactions cut in almost hard (0.02 s); inner combo reactions
    /// snap a little softer so a string doesn't twitch; moves settle back into guard over 0.12–0.20 s (shorter read
    /// as stiff in play).
    static let reactionCut = 0.02
    static let innerReactionCut = 0.045
    static let moveBlendOut = 0.12...0.20
    static func isHeavyReaction(_ name: String) -> Bool {
        name == "launched" || name == "blownAway" || name == "trip" || name == "slam"
    }

    /// Follow-through / overlapping action: secondary joints arrive a little after the primary ones (head after the
    /// torso, forearms after the upper arms, shins after the thighs), so poses flow instead of locking all at once.
    static let jointLag: [Joint: Double] = [.spine: 0.008, .chest: 0.018, .head: 0.035, .elbowL: 0.022, .elbowR: 0.022,
                                            .wristL: 0.03, .wristR: 0.03, .kneeL: 0.016, .kneeR: 0.016,
                                            .ankleL: 0.03, .ankleR: 0.03]

    static func isReaction(_ name: String) -> Bool {
        name.hasPrefix("hit") || name == "launched" || name == "blownAway" || name == "trip" || name == "slam"
    }

    func play(_ c: Clip, speed: Double = 1) {
        var c = Animator.juice(c)
        if speed != 1 {
            c.keys = c.keys.map { var k = $0; k.t /= speed; return k }
            c.impact /= speed
            c.blendOut /= speed
        }
        let cut = Self.isHeavyReaction(c.name) ? Self.reactionCut : Self.innerReactionCut
        if Self.isReaction(c.name), let first = c.keys.first?.t, first > cut {
            // Hit: snap into the struck pose fast (a crisp stop), keep the rest of the timing.
            let shift = first - cut
            c.keys = c.keys.enumerated().map { i, k in var k = k; k.t = i == 0 ? cut : k.t - shift; return k }
            c.impact = max(0, c.impact - shift)
        } else if !c.hold && !c.loop {
            c.blendOut = min(Self.moveBlendOut.upperBound, max(Self.moveBlendOut.lowerBound, c.blendOut))
        }
        // Automatic return to the guard stance (unless the clip holds or loops).
        if !c.hold && !c.loop {
            // Settle to the nearest whole turn so spins / flips never unwind on the way back.
            let lastRot = c.keys.last(where: { $0.rot != nil })?.rot ?? .zero
            let turn = 2 * Float.pi
            let rest = SIMD3<Float>((lastRot.x / turn).rounded() * turn, (lastRot.y / turn).rounded() * turn, (lastRot.z / turn).rounded() * turn)
            c.keys.append(Key(c.duration + c.blendOut, base, body: .zero, rot: rest, ease: .inOut))
        }
        clip = c
        t = 0
        impactFired = c.impact <= 0
        idling = false
        build(c)
    }

    private func build(_ c: Clip) {
        tracks = [:]
        // Reactions keep every joint together (the blow hits the whole body at once); everything else overlaps.
        let overlap = !Self.isReaction(c.name)
        for j in Joint.allCases {
            var times: [Double] = [0], values = [cur[j] ?? .zero], eases: [Ease] = [.linear]
            var last = base[j] ?? (cur[j] ?? .zero)
            let lag = overlap ? (Self.jointLag[j] ?? 0) : 0
            for (i, k) in c.keys.enumerated() {
                let v = k.pose[j] ?? (i == 0 ? last : values.last!)
                last = v
                times.append(max(k.t + lag, 1e-3))
                values.append(unwrapNear(v, values.last!))
                eases.append(k.ease)
            }
            tracks[j] = Track(times: times, values: values, eases: eases)
        }
        func channel(_ start: SIMD3<Float>, _ pick: (Key) -> SIMD3<Float>?, angular: Bool) -> Track {
            var times: [Double] = [0], values = [start], eases: [Ease] = [.linear]
            for (i, k) in c.keys.enumerated() {
                let v = pick(k) ?? (i == 0 ? SIMD3<Float>(repeating: 0) : values.last!)
                times.append(max(k.t, 1e-3))
                values.append(v)
                eases.append(k.ease)
            }
            return Track(times: times, values: values, eases: eases)
        }
        bodyTrack = channel(curBody, { $0.body }, angular: false)
        rotTrack = channel(curRot, { $0.rot }, angular: true)
    }

    // MARK: Juice (applied to every clip)

    /// Fighting-game polish applied to every move automatically:
    /// - attacks: deeper anticipation (wind-up pulled further from the guard, weight sinks back), an overshoot on the
    ///   impact frame (pose pushed past its target, body lunges in) that settles into the authored hold, and a
    ///   slightly longer follow-through;
    /// - hit reactions: a bigger first snap and a body shove away from the hit.
    static func juice(_ c: Clip) -> Clip {
        var c = c
        let base = FighterModel.stancePose
        func amp(_ pose: Pose, _ k: Float) -> Pose {
            var o: Pose = [:]
            for (j, v) in pose {
                let b = base[j] ?? .zero
                var a = b + (v - b) * k
                switch j {
                case .elbowL, .elbowR: a.x = min(0, max(-2.6, a.x))
                case .kneeL, .kneeR: a.x = max(0, min(2.6, a.x))
                default: a = simd_clamp(a, SIMD3(repeating: -3.1), SIMD3(repeating: 3.1))
                }
                o[j] = a
            }
            return o
        }
        let reaction = c.name.hasPrefix("hit") || c.name == "launched" || c.name == "trip" || c.name == "slam"
        if c.impact > 0, !c.loop, !c.hold, let iImpact = c.keys.firstIndex(where: { abs($0.t - c.impact) < 1e-6 }) {
            // Anticipation: every key before impact winds up further and sinks / pulls back a touch.
            for i in 0..<iImpact {
                c.keys[i].pose = amp(c.keys[i].pose, 1.3)
                let b = c.keys[i].body ?? .zero
                c.keys[i].body = b + SIMD3(0, -0.035, -0.04)
                // 1. Short wind-up that accelerates into the strike (ease-in).
                c.keys[i].ease = .inQuad
            }
            // Impact overshoot: push past the authored pose and lunge, then let the next key settle back.
            let k = c.keys[iImpact]
            var over = k
            over.pose = amp(k.pose, 1.18)
            over.body = (k.body ?? .zero) + SIMD3(0, -0.02, 0.07)
            // 2. Burst: reach the (overshot) strike pose almost instantly. 3. The next key springs back (ease-out).
            over.ease = .snap
            c.keys[iImpact] = over
            if iImpact + 1 == c.keys.count {
                var settle = k
                settle.t = k.t + 0.07
                settle.ease = .out
                c.keys.append(settle)
            }
            c.blendOut += 0.04
        } else if reaction, !c.keys.isEmpty {
            c.keys[0].pose = amp(c.keys[0].pose, 1.3)
            c.keys[0].body = (c.keys[0].body ?? .zero) + SIMD3(0, -0.02, -0.12)
            c.keys[0].ease = .snap
        }
        return c
    }

    /// Keep joint rotations on the short way round when blending from the current value.
    private func unwrapNear(_ v: SIMD3<Float>, _ ref: SIMD3<Float>) -> SIMD3<Float> {
        var o = v
        for i in 0..<3 {
            while o[i] - ref[i] > .pi { o[i] -= 2 * .pi }
            while o[i] - ref[i] < -.pi { o[i] += 2 * .pi }
        }
        return o
    }

    private func sample(_ tr: Track, _ time: Double) -> SIMD3<Float> {
        guard let lastT = tr.times.last else { return .zero }
        if time >= lastT { return tr.values.last! }
        var i = 1
        while i < tr.times.count && tr.times[i] < time { i += 1 }
        let t0 = tr.times[i - 1], t1 = tr.times[i]
        let x = Float((time - t0) / max(1e-4, t1 - t0))
        let e = tr.eases[i].f(x)
        let v0 = tr.values[i - 1], v1 = tr.values[i]
        // Monotone cubic (Fritsch–Carlson style) through the keys: velocity carries across a key when the joint keeps
        // moving the same way (no robotic stop at every key), stops dead where it turns round (no overshoot past
        // an authored pose). Tangents use the neighbouring segments; the key's ease still shapes the timing.
        let prev = i >= 2 ? v0 - tr.values[i - 2] : SIMD3<Float>(repeating: 0)
        let next = i + 1 < tr.values.count ? tr.values[i + 1] - v1 : SIMD3<Float>(repeating: 0)
        let d = v1 - v0
        let m0 = Self.tangent(prev, d), m1 = Self.tangent(d, next)
        let e2 = e * e, e3 = e2 * e
        let h00 = 2 * e3 - 3 * e2 + 1, h10 = e3 - 2 * e2 + e, h01 = -2 * e3 + 3 * e2, h11 = e3 - e2
        return v0 * h00 + m0 * h10 + v1 * h01 + m1 * h11
    }

    /// Per-channel harmonic-mean tangent: 0 when the two segments move in opposite directions (or one is still).
    private static func tangent(_ a: SIMD3<Float>, _ b: SIMD3<Float>) -> SIMD3<Float> {
        var m = SIMD3<Float>(repeating: 0)
        for k in 0..<3 where a[k] * b[k] > 0 {
            m[k] = 2 * a[k] * b[k] / (a[k] + b[k])
        }
        return m
    }

    func tick(_ dt: Double) {
        guard dt > 0 else { return }
        lastDt = Float(dt)
        if idling {
            idleT += dt
            idle(dt)
        } else if let c = clip {
            t += dt
            let total = c.keys.last?.t ?? 0
            // Loops cycle between their first and last key (the blend-in from the previous pose plays once).
            if c.loop && t > total {
                let first = c.keys.first?.t ?? 0
                t = first + (t - total).truncatingRemainder(dividingBy: max(total - first, 0.01))
            }
            if !impactFired && t >= c.impact {
                impactFired = true
                onImpact?(c)
            }
            for (j, tr) in tracks { cur[j] = sample(tr, t) }
            if let b = bodyTrack { curBody = sample(b, t) }
            if let r = rotTrack { curRot = sample(r, t) }
            if !c.hold && !c.loop && t >= total {
                // Normalise spins (e.g. a 360° kick) so the next blend does not unwind them.
                for i in 0..<3 { curRot[i] = remainder(curRot[i], 2 * .pi) }
                idling = true
                idleT = 0
            }
        }
        write()
    }

    /// Guard stance with breathing and a light bounce (fighting-game idle).
    private func idle(_ dt: Double) {
        let k = Float(min(1, dt * 10))
        let s = Float(sin(idleT * 2.4))
        for j in Joint.allCases {
            var target = base[j] ?? .zero
            switch j {
            case .spine: target.x += 0.03 * s
            case .shoulderL, .shoulderR: target.x += 0.04 * s
            case .kneeL, .kneeR: target.x += 0.05 * (s + 1)
            default: break
            }
            cur[j] = simd_mix(cur[j] ?? target, target, SIMD3(repeating: k))
        }
        curBody = simd_mix(curBody, SIMD3(0, 0.03 * s - 0.02, 0), SIMD3(repeating: k))
        curRot = simd_mix(curRot, .zero, SIMD3(repeating: k))
    }

    // MARK: Secondary motion (procedural, on top of the authored channels)

    private var lastDt: Float = 1.0 / 60
    private var prevElbow: [Float] = [0, 0]
    private var elbowVel: [Float] = [0, 0]
    private var wrist: [SIMD2<Float>] = [.zero, .zero]      // (angle, velocity) spring per wrist
    private var ankle: [Float] = [0, 0]

    /// Adds what animators layer on by hand:
    /// - chest: carries part of the spine's twist / arch higher up, so the torso curves instead of turning as a block;
    /// - wrists: the fist lags the forearm and whips through (a springy follow-through driven by elbow speed);
    /// - ankles: hovering feet hang relaxed (toes slightly down whatever the leg's angle), and point on kicks / in the air.
    private func secondary() -> [Joint: SIMD3<Float>] {
        let dt = max(1.0 / 240, min(1.0 / 20, lastDt))
        var out: [Joint: SIMD3<Float>] = [:]
        let sp = cur[.spine] ?? .zero
        out[.chest] = SIMD3(0.22 * sp.x, 0.3 * sp.y, 0.2 * sp.z)
        // Neck takes a share of the head's turn / nod (the head no longer pivots alone on the shoulders).
        let hd = cur[.head] ?? .zero
        out[.neck] = SIMD3(0.3 * hd.x, 0.3 * hd.y, 0.25 * hd.z)
        // Collarbones: shrug when the arm goes overhead, protract (reach) when it punches straight out.
        for (sh, el, cl, side) in [(Joint.shoulderL, Joint.elbowL, Joint.clavicleL, Float(1)), (.shoulderR, .elbowR, .clavicleR, -1)] {
            let s = cur[sh]?.x ?? 0, e = cur[el]?.x ?? 0
            let raise = min(1, max(0, (-s - 1.9) / 1.2))
            let reach = min(1, max(0, (-s - 1.1) / 0.5)) * (1 - min(1, max(0, -e / 1.2)))
            out[cl] = SIMD3(0, -side * 0.22 * reach, side * 0.2 * raise)
        }
        for (i, (el, wr)) in [(Joint.elbowL, Joint.wristL), (.elbowR, .wristR)].enumerated() {
            let e = cur[el]?.x ?? 0
            let raw = (e - prevElbow[i]) / dt
            prevElbow[i] = e
            // Filtered elbow speed with a dead zone: breathing, blends and frame-time noise never reach the wrist —
            // only a real strike / retraction (several rad/s) whips it.
            elbowVel[i] += (raw - elbowVel[i]) * min(1, dt * 18)
            let v = elbowVel[i]
            let target = abs(v) < 5 ? 0 : max(-0.4, min(0.4, -0.01 * (v - (v > 0 ? 5 : -5))))
            // Under-damped spring (ω 30, ζ 0.6), sub-stepped at ≥ 240 Hz so it stays stable at 30 fps.
            var w = wrist[i]
            let omega: Float = 30, zeta: Float = 0.6
            let n = max(1, Int((dt * 240).rounded(.up)))
            let h = dt / Float(n)
            for _ in 0..<n {
                w.y += (omega * omega * (target - w.x) - 2 * zeta * omega * w.y) * h
                w.x += w.y * h
            }
            w.x = max(-0.5, min(0.5, w.x))
            wrist[i] = w
            out[wr] = SIMD3(w.x, 0, 0)
        }
        let rotX = curRot.x
        let airborne = min(1, max(0, (curBody.y - 0.1) / 0.25))
        for (i, (hp, kn, an)) in [(Joint.hipL, Joint.kneeL, Joint.ankleL), (.hipR, .kneeR, .ankleR)].enumerated() {
            let h = cur[hp]?.x ?? 0, k = cur[kn]?.x ?? 0
            let kick = min(1, max(0, (-h - 0.8) / 0.5))           // leg raised forward past ~45°: kicking
            let point = max(kick, airborne)
            // Hang: the foot's world pitch ~0.3 rad toes-down; point: 0.85.
            let hang = 0.3 - (rotX + h + k)
            let target = max(-0.7, min(1.1, hang * (1 - point) + 0.85 * point))
            ankle[i] += (target - ankle[i]) * min(1, dt * 22)
            out[an] = SIMD3(ankle[i], 0, 0)
        }
        return out
    }

    private func write() {
        let extra = secondary()
        for (j, n) in joints { if let v = cur[j] { n.simdEulerAngles = v + (extra[j] ?? .zero) } else if let x = extra[j] { n.simdEulerAngles = x } }
        body.simdPosition = rest + curBody
        body.simdEulerAngles = curRot
    }
}
