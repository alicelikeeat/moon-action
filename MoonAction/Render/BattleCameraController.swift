import SceneKit
import simd

/// Data-driven special / ultimate camera: a list of shots, each held until a point in the move (end of the cut-in,
/// last hit, or a time after it). The controller springs between shots, so there are no hard cuts.
struct CameraTrack {
    enum Anchor { case attacker, defender }
    enum Look { case attackerChest, defenderChest, midpoint }
    enum Until { case cinematicEnd, lastHit, afterLastHit(Double) }

    struct Shot {
        let until: Until
        /// Offset from the anchor in its frame: x = side (away from the screen centre), y = up, z = toward the opponent.
        let offset: SIMD3<Float>
        let anchor: Anchor
        let look: Look
        let fov: Float
        /// Time scale while this shot runs (the battle screen multiplies its rate by it).
        let timeScale: Double
    }

    let shots: [Shot]

    /// Low close-up on the cut-in → wide release showing the whole move → finish on the defender (brief slow-mo)
    /// → the rig takes over again (spring, ~0.25 s).
    static let special = CameraTrack(shots: [
        Shot(until: .cinematicEnd, offset: SIMD3(1.35, 0.3, 1.9), anchor: .attacker, look: .attackerChest, fov: 38, timeScale: 1),
        Shot(until: .lastHit, offset: SIMD3(4.3, 1.8, -1.3), anchor: .attacker, look: .midpoint, fov: 55, timeScale: 1),
        Shot(until: .afterLastHit(0.16), offset: SIMD3(2.4, 0.9, 2.2), anchor: .defender, look: .defenderChest, fov: 44, timeScale: 0.6),
        Shot(until: .afterLastHit(0.4), offset: SIMD3(2.6, 1.0, 2.4), anchor: .defender, look: .defenderChest, fov: 46, timeScale: 1),
    ])

    func shot(at now: Double, cinematicEnd: Double, lastHit: Double) -> Shot? {
        for s in shots {
            let end: Double
            switch s.until {
            case .cinematicEnd: end = cinematicEnd
            case .lastHit: end = lastHit
            case .afterLastHit(let d): end = lastHit + d
            }
            if now < end { return s }
        }
        return nil
    }
}

/// Dynamic battle camera (DBL style), portrait over-the-shoulder:
///  - three distance rigs (long: low and pulled back, 58–62°; mid: standard offset shoulder, 52–55°; close: tight
///    with a 5–8° Dutch tilt, 48–52°), all blended with critically damped springs;
///  - side-steps followed with a lag (parallax, not rigidly attached);
///  - directional impulse shake along the attack, FOV punch on dashes (+) and heavy hits (−);
///  - special / ultimate `CameraTrack`; clash orbit, staged-special wide shot, Rising Rush side shot;
///  - camera and look target clamped inside the arena cylinder (radius 12).
@MainActor
final class BattleCameraController {
    struct Context {
        var player: SIMD3<Float>
        var enemy: SIMD3<Float>
        var gap: Float
        /// 0…1: player is comboing / player is being comboed.
        var comboW: Float
        var guardW: Float
        /// Side doing a special / ultimate (camera track), if any.
        var closeUpSide: Int?
        var closeUpChest: SIMD3<Float>
        var now: Double
        /// Player model scale (look height): bigger fighters push the camera back so they never fill the screen.
        var playerScale: Float = 1
        /// Strike clash in progress: point where the fists meet (low side-on orbit).
        var clashCenter: SIMD3<Float>? = nil
        /// Rising Rush in progress (wide side shot of the exchange).
        var rush = false
        /// Staged specials that move fighters around (meteor leap, phantom flurry): high, far side view of both.
        var wide = false
        /// Distance zone (0 close, 1 mid, 2 long) — picks the over-the-shoulder rig.
        var zone = 1
        /// Special track timing (engine time): end of the cut-in and the last hit.
        var trackCinematicEnd: Double = 0
        var trackLastHit: Double = 0
        /// Defender's chest during a special (look target of the finish shot).
        var defenderChest = SIMD3<Float>(repeating: 0)
    }

    /// Feel tuning for the camera (all numbers in one place).
    enum Feel {
        /// Per-zone rig (close, mid, long): FOV (°), distance × and height × of the user's rig, Dutch tilt (°).
        static let zoneFOV: [Float] = [50, 53.5, 60]
        static let zoneBack: [Float] = [0.86, 1.0, 1.08]
        static let zoneHeight: [Float] = [0.92, 1.0, 0.82]
        static let zoneDutch: [Float] = [6.5, 0, 0]
        /// Springs (critically damped): rig position, special track, lagging side-step follow, FOV, Dutch tilt.
        static let rigOmega: Float = 4.5
        static let trackOmega: Float = 8
        static let followOmega: Float = 2.6
        static let fovOmega: Float = 8
        static let dutchOmega: Float = 6
        /// Directional impulse shake: stiff under-damped spring (settles in ~0.12–0.18 s).
        static let shakeOmega: Float = 55
        static let shakeDamping: Float = 0.38
        /// FOV punch: dash +5°, heavy hit −6°, back in ~0.16 s.
        static let dashPunch: Float = 5
        static let heavyPunch: Float = -6
        static let punchOmega: Float = 26
        /// Arena boundary (Combat.arenaRadius); the camera keeps a margin inside the wall.
        static let arenaRadius: Float = 12
        static let cameraMargin: Float = 0.6
    }

    private(set) var pos = SIMD3<Float>(0, 3, -9)
    private(set) var look = SIMD3<Float>(0, 1.2, 0)
    private(set) var fov: Float = 48
    private var velPos = SIMD3<Float>(repeating: 0)
    private var velLook = SIMD3<Float>(repeating: 0)
    private var velFov: Float = 0
    private var dutch: Float = 0
    private var velDutch: Float = 0
    private var follow = SIMD3<Float>(repeating: 0)
    private var velFollow = SIMD3<Float>(repeating: 0)
    private var shakeOffset = SIMD3<Float>(repeating: 0)
    private var shakeVel = SIMD3<Float>(repeating: 0)
    private var lastImpulseDir = SIMD3<Float>(1, 0.35, 0)
    private var punch: Float = 0
    private var velPunch: Float = 0

    /// Legacy shake amount: converted into a directional kick along the last attack direction on the next update.
    var shake: Float = 0
    var kick = SIMD3<Float>(repeating: 0)

    private var dashUntil: Double = 0
    private(set) var trackTimeScale: Double = 1
    let track = CameraTrack.special

    /// FOV presets (kept for callers).
    enum FOV {
        static let neutral: Float = 48
        static let dash: Float = 56
        static let vanish: Float = 50
        static let closeUp: Float = 38
    }

    var isDashing: Bool { lastNow < dashUntil }
    private var lastNow: Double = 0

    /// Forward dash / strike rush: a FOV punch for speed.
    func dashPulse(now: Double, duration: Double) {
        if now >= dashUntil { fovPunch(Feel.dashPunch) }
        dashUntil = max(dashUntil, now + duration + 0.12)
    }

    /// Vanish: the camera stays on its rig (a hard 120° cut was disorienting); afterimages sell the move.
    func vanishCut(_ c: Context, vanisher: SIMD3<Float>) {}

    /// Kick the camera along `dir` (the attack direction), decaying with a stiff spring.
    func impulse(_ dir: SIMD3<Float>, strength: Float) {
        guard CameraSettings.shared.shake, strength > 0 else { return }
        var d = dir
        if simd_length(d) < 1e-4 { d = lastImpulseDir }
        d = simd_normalize(d)
        lastImpulseDir = d
        shakeVel += d * min(strength, 0.4) * Feel.shakeOmega * 0.9
    }

    /// Instant FOV change that springs back (dash: wider, heavy hit: tighter).
    func fovPunch(_ degrees: Float) { punch = max(-10, min(10, punch + degrees)) }

    func snap(_ c: Context) {
        follow = driftTarget(c)
        velFollow = .zero
        let t = target(c)
        pos = t.pos
        look = t.look
        fov = t.fov
        dutch = t.dutch
        velPos = .zero
        velLook = .zero
        velFov = 0
        velDutch = 0
    }

    /// Advance and write to the camera node.
    func update(_ c: Context, dt: Float, node: SCNNode) {
        lastNow = c.now
        Self.spring(&follow, &velFollow, to: driftTarget(c), omega: Feel.followOmega, dt: dt)
        let t = target(c)
        let stiff: Float = c.closeUpSide != nil ? Feel.trackOmega : Feel.rigOmega
        Self.spring(&pos, &velPos, to: t.pos, omega: stiff, dt: dt)
        Self.spring(&look, &velLook, to: t.look, omega: stiff * 1.2, dt: dt)
        Self.spring(&fov, &velFov, to: t.fov, omega: Feel.fovOmega, dt: dt)
        Self.spring(&dutch, &velDutch, to: t.dutch, omega: Feel.dutchOmega, dt: dt)
        Self.spring(&punch, &velPunch, to: 0, omega: Feel.punchOmega, dt: dt)
        var p = pos + kick
        kick *= max(0, 1 - dt * 12)
        shake = CameraSettings.shared.shake ? min(shake, 0.12) : 0
        if shake > 0.001 {
            lastImpulseDir.x = -lastImpulseDir.x       // alternate so repeated kicks don't drift one way
            impulse(lastImpulseDir, strength: shake * 0.9)
            shake = 0
        }
        // Directional impulse: under-damped spring back to rest (sub-stepped for stability).
        if dt > 0 {
            let w = Feel.shakeOmega, z = Feel.shakeDamping
            let steps = max(1, Int((dt / 0.004).rounded(.up)))
            let h = dt / Float(steps)
            for _ in 0..<steps {
                shakeVel += (-w * w * shakeOffset - 2 * z * w * shakeVel) * h
                shakeOffset += shakeVel * h
            }
        }
        p += shakeOffset
        p = Self.clampToArena(p, margin: Feel.cameraMargin)
        let lk = Self.clampToArena(look, margin: 0)
        node.simdPosition = p
        // Dutch tilt: roll the up vector about the view axis.
        var fwd = lk - p
        fwd = simd_length(fwd) > 1e-4 ? simd_normalize(fwd) : SIMD3(0, 0, 1)
        let up = simd_quatf(angle: dutch * .pi / 180, axis: fwd).act(SIMD3<Float>(0, 1, 0))
        node.simdLook(at: lk, up: up, localFront: SIMD3<Float>(0, 0, -1))
        node.camera?.fieldOfView = CGFloat(max(20, fov + punch))
    }

    /// Keep a point inside the arena cylinder (radius 12, `margin` inside the wall).
    static func clampToArena(_ v: SIMD3<Float>, margin: Float) -> SIMD3<Float> {
        let r = Feel.arenaRadius - margin
        let l = simd_length(SIMD2<Float>(v.x, v.z))
        guard l > r, l > 0 else { return v }
        let k = r / l
        return SIMD3(v.x * k, v.y, v.z * k)
    }

    // MARK: Framing

    /// Sideways drift the rig follows (half of the fighters' side-step offset), reached through a lagging spring.
    private func driftTarget(_ c: Context) -> SIMD3<Float> { SIMD3((c.player.x + c.enemy.x) * 0.25, 0, 0) }

    private func target(_ c: Context) -> (pos: SIMD3<Float>, look: SIMD3<Float>, fov: Float, dutch: Float) {
        trackTimeScale = 1
        let p = c.player, e = c.enemy
        // Fixed rig axis: the arena's z axis (player side → enemy side). Side-steps / vanishes shift the fighters
        // on screen but never rotate the camera around them.
        let f = SIMD3<Float>(0, 0, 1)
        let right = SIMD3<Float>(-1, 0, 0)
        // Strike clash: low, side-on, slowly orbiting the collision point.
        if let cc = c.clashCenter {
            let a = Float(c.now * 0.35)
            let dir = SIMD3<Float>(cos(a) * 0.95 + 0.05, 0, sin(a) * 0.3)
            return (cc + simd_normalize(dir) * 5.2 + SIMD3(0, 0.6, 0), cc + SIMD3(0, -0.1, 0), 44, 0)
        }
        // Staged-special wide shot: far enough that both fighters stay whole in portrait while they leap / blink.
        if c.wide {
            let mid = (p + e) / 2
            return (mid + SIMD3(6.5, 3.6, -3.0), mid + SIMD3(0, 0.9, 0), 52, 0)
        }
        // Rising Rush: wide side view of the whole exchange.
        if c.rush {
            let mid = (p + e) / 2
            return (mid + SIMD3(4.6, 2.0, -0.6), mid + SIMD3(0, 1.2, 0), 55, 0)
        }
        // Special / ultimate: camera track (cut-in close-up → wide release → finish on the defender).
        if let s = c.closeUpSide, let shot = track.shot(at: c.now, cinematicEnd: c.trackCinematicEnd, lastHit: c.trackLastHit) {
            let att = s == 0 ? p : e, def = s == 0 ? e : p
            let fw = s == 0 ? f : -f                 // attacker → defender
            let side = s == 0 ? right : -right       // always the same screen side for each attacker
            let anchor = shot.anchor == .attacker ? att : def
            let toward = shot.anchor == .attacker ? fw : -fw
            let camPos = anchor + side * shot.offset.x + SIMD3(0, shot.offset.y, 0) + toward * shot.offset.z
            let lookAt: SIMD3<Float>
            switch shot.look {
            case .attackerChest: lookAt = c.closeUpChest + fw * 0.4 + SIMD3(0, 0.2, 0)
            case .defenderChest: lookAt = c.defenderChest
            case .midpoint: lookAt = (att + def) / 2 + SIMD3(0, 1.0, 0)
            }
            trackTimeScale = shot.timeScale
            return (camPos, lookAt, shot.fov, 0)
        }
        // Rig: pulled back and above, looking down, so the whole player stands at screen centre above the card row
        // and the opponent sits just right of centre, further up. Distance / height / FOV / Dutch follow the zone.
        let z = max(0, min(2, c.zone))
        let user = CameraSettings.shared
        let zoneFov = Feel.zoneFOV[z] + Float(user.fov) - 48
        // Keep the player's on-screen size close to the 48° rig it was framed for: wider FOV → nearer camera.
        let sizeComp = tan(24 * Float.pi / 180) / tan(zoneFov * 0.5 * Float.pi / 180)
        let drift = follow
        let k = max(1, c.playerScale)
        let guardPull = c.guardW * (1 - c.comboW)
        let back = (7.2 - c.comboW * 0.6 + guardPull * 0.6) * k * Float(user.distance) * Feel.zoneBack[z] * sizeComp
        let shift = -right * Float(user.side)
        var pos = SIMD3<Float>(0, 3.2 * k * Float(user.height) * Feel.zoneHeight[z], p.z - back) + drift + right * 0.8 * k + shift
        let look = SIMD3<Float>(0, -0.2, p.z + 1.8) + drift - right * 0.2 + shift
        pos.y += guardPull * 0.2
        return (pos, look, zoneFov, Feel.zoneDutch[z])
    }

    static func spring(_ x: inout SIMD3<Float>, _ v: inout SIMD3<Float>, to target: SIMD3<Float>, omega: Float, dt: Float) {
        let f = 1 + 2 * dt * omega
        let oo = omega * omega
        let hoo = dt * oo
        let det = 1 / (f + dt * hoo)
        let x0 = x
        x = (x0 * f + v * dt + target * (dt * hoo)) * det
        v = (v + (target - x0) * hoo) * det
    }

    static func spring(_ x: inout Float, _ v: inout Float, to target: Float, omega: Float, dt: Float) {
        var xv = SIMD3<Float>(x, 0, 0), vv = SIMD3<Float>(v, 0, 0)
        spring(&xv, &vv, to: SIMD3(target, 0, 0), omega: omega, dt: dt)
        x = xv.x
        v = vv.x
    }
}
