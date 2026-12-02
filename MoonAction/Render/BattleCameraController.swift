import SceneKit
import simd

/// Data-driven special / ultimate camera. One steady side-on shot holds the whole move (cut-in, release, hits)
/// and only dollies: it starts nearer the attacker and slowly widens to take in the target. Cutting between several
/// shots inside a 1–2 s move read as the view "jumping around", so a track is now a single shot with a dolly.
struct CameraTrack {
    struct Shot {
        /// Offset from the attacker: x = side (same screen side all move long), y = up, z = toward the opponent.
        let start: SIMD3<Float>
        let end: SIMD3<Float>
        /// Look target blend: 0 = attacker's chest, 1 = midpoint of the fighters.
        let lookStart: Float
        let lookEnd: Float
        let fovStart: Float
        let fovEnd: Float
    }

    let shot: Shot

    static let special = CameraTrack(shot: Shot(start: SIMD3(2.3, 1.0, 0.6), end: SIMD3(3.6, 1.5, -1.2),
                                                lookStart: 0.25, lookEnd: 0.6, fovStart: 44, fovEnd: 52))

    /// Dolly progress 0…1 from the start of the move to its last hit (smoothstep).
    static func progress(now: Double, start: Double, lastHit: Double) -> Float {
        let u = Float(max(0, min(1, (now - start) / max(0.3, lastHit - start))))
        return u * u * (3 - 2 * u)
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
        /// Special track timing (engine time): start of the move and its last hit.
        var trackStart: Double = 0
        var trackLastHit: Double = 0
        /// Defender's chest during a special (look target of the finish shot).
        var defenderChest = SIMD3<Float>(repeating: 0)
        /// Storyboard: side casting a special / ultimate, its hit times and kind (hero-lock camera shot list).
        var boardSide: Int? = nil
        var boardTimes: [Double] = []
        var boardUltimate = false
        /// Staged special (caster blinks round / leaps over the target): wide shot on the target.
        var boardStaged = false
        var attackerChest = SIMD3<Float>(repeating: 0)
        /// Where the two models actually stand on screen (render offsets included: lunges, dashes, knockback).
        var attackerRoot: SIMD3<Float>? = nil
        var defenderRoot: SIMD3<Float>? = nil
        /// Your fighter's model position as drawn (hero lock centres on what's on screen, not the engine slot).
        var heroRoot: SIMD3<Float>? = nil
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
        static let trackOmega: Float = 3.2       // gentle in / out of the special shot (no whip)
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
        /// Minimum horizontal distance from the camera to a fighter's body axis.
        static let bodyClearance: Float = 1.9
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
    /// Hero lock: the slowly-turning horizontal direction from your fighter towards the opponent.
    private var lockDir = SIMD3<Float>(0, 0, 1)
    private var lockLookY: Float = 1
    private var lockLookYVel: Float = 0
    private var heroLock: Bool { CameraSettings.shared.lockHero }
    /// Storyboard state: current shot (a change is a hard cut) and the blend back to the hero lock afterwards.
    private var boardShot = -1
    private var returnFrom: (pos: SIMD3<Float>, look: SIMD3<Float>, fov: Float)?
    private var returnStart: Double = 0
    /// Kept for the battle screen's rate (tracks no longer change time scale).
    let trackTimeScale: Double = 1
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
        shakeVel += d * min(strength, 0.4) * Feel.shakeOmega * (heroLock ? 0.45 : 0.9)
    }

    /// Instant FOV change that springs back (dash: wider, heavy hit: tighter).
    func fovPunch(_ degrees: Float) { punch = max(-10, min(10, punch + degrees * (heroLock ? 0.4 : 1))) }

    func snap(_ c: Context) {
        lockDir = Self.heroDir(c, previous: SIMD3(0, 0, 1))
        lockLookY = c.player.y + Self.heroChest(c)
        lockLookYVel = 0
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
        if heroLock {
            if let shot = Storyboard.shot(c) {
                updateBoard(c, shot, dt: dt, node: node)
            } else {
                updateHeroLock(c, dt: dt, node: node)
            }
            return
        }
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
        p = Self.keepClear(p, of: [c.player, c.enemy])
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

    // MARK: Hero lock

    private static func heroChest(_ c: Context) -> Float { 1.0 * max(1, c.playerScale) }

    /// Horizontal direction from your fighter to the opponent; keeps the previous one when they overlap.
    private static func heroDir(_ c: Context, previous: SIMD3<Float>) -> SIMD3<Float> {
        var d = c.enemy - c.player
        d.y = 0
        return simd_length(d) > 0.6 ? simd_normalize(d) : previous
    }

    /// Your fighter is pinned to the screen centre every frame (the look point IS her chest, no lag), with the camera
    /// behind her on a slowly turning line towards the opponent — so vanishes, blinks and knockbacks never swing the
    /// view, and specials / clashes / Rising Rush play out in the same shot instead of cutting away.
    private func updateHeroLock(_ c: Context, dt: Float, node: SCNNode) {
        let user = CameraSettings.shared
        // Turn towards the opponent at a capped rate (≈ 70°/s), easing in for small corrections.
        let want = Self.heroDir(c, previous: lockDir)
        let cosA = max(-1, min(1, simd_dot(lockDir, want)))
        let angle = acos(cosA)
        if angle > 1e-4 {
            let maxStep = min(angle, max(angle * min(1, dt * 2.5), min(angle, 1.2 * dt)))
            let sign: Float = simd_cross(lockDir, want).y >= 0 ? 1 : -1
            lockDir = simd_normalize(simd_quatf(angle: maxStep * sign, axis: SIMD3(0, 1, 0)).act(lockDir))
        }
        // Vertical: follow jumps / launches softly so the horizon doesn't bob with every hop.
        Self.spring(&lockLookY, &lockLookYVel, to: c.player.y + Self.heroChest(c), omega: 7, dt: dt)
        Self.spring(&punch, &velPunch, to: 0, omega: Feel.punchOmega, dt: dt)
        let k = max(1, c.playerScale)
        let side = SIMD3<Float>(lockDir.z, 0, -lockDir.x)
        let back = 5.4 * k * Float(user.distance)
        let h0 = c.heroRoot ?? c.player
        let hero = SIMD3<Float>(h0.x, lockLookY, h0.z)
        var p = hero - lockDir * back + SIMD3(0, 1.5 * k * Float(user.height), 0) + side * Float(user.side)
        // Shake: gentle (half strength), never moving the look point.
        shake = user.shake ? min(shake, 0.08) : 0
        if shake > 0.001 {
            lastImpulseDir.x = -lastImpulseDir.x
            impulse(lastImpulseDir, strength: shake * 0.9)
            shake = 0
        }
        if dt > 0 {
            let w = Feel.shakeOmega, z = Feel.shakeDamping
            let steps = max(1, Int((dt / 0.004).rounded(.up)))
            let h = dt / Float(steps)
            for _ in 0..<steps {
                shakeVel += (-w * w * shakeOffset - 2 * z * w * shakeVel) * h
                shakeOffset += shakeVel * h
            }
        }
        p += shakeOffset + kick
        kick *= max(0, 1 - dt * 12)
        p = Self.clampToArena(p, margin: Feel.cameraMargin * 0.5)
        pos = p
        look = hero
        fov = Float(user.fov) + 2
        velPos = .zero
        velLook = .zero
        velFov = 0
        dutch = 0
        velDutch = 0
        boardShot = -1
        var lk = hero
        // Coming out of a storyboard: ease from its last frame back onto the lock instead of cutting.
        if let r = returnFrom {
            let u = Float((c.now - returnStart) / Storyboard.returnTime)
            if u >= 1 {
                returnFrom = nil
            } else {
                let e = u * u * (3 - 2 * u)
                p = r.pos + (p - r.pos) * e
                lk = r.look + (hero - r.look) * e
                fov = r.fov + (fov - r.fov) * e
                pos = p
                look = lk
            }
        }
        node.simdPosition = p
        node.simdLook(at: lk, up: SIMD3<Float>(0, 1, 0), localFront: SIMD3<Float>(0, 0, -1))
        node.camera?.fieldOfView = CGFloat(max(20, fov + punch))
    }

    /// One storyboard shot: a hard cut on entering it, then a smooth (lightly damped) dolly inside it.
    private func updateBoard(_ c: Context, _ s: Storyboard.Shot, dt: Float, node: SCNNode) {
        if s.index != boardShot {
            boardShot = s.index
            pos = s.pos
            look = s.look
            fov = s.fov
            dutch = s.dutch
            velPos = .zero
            velLook = .zero
            velFov = 0
            velDutch = 0
        } else {
            Self.spring(&pos, &velPos, to: s.pos, omega: 16, dt: dt)
            Self.spring(&look, &velLook, to: s.look, omega: 18, dt: dt)
            Self.spring(&fov, &velFov, to: s.fov, omega: 12, dt: dt)
            Self.spring(&dutch, &velDutch, to: s.dutch, omega: 10, dt: dt)
        }
        Self.spring(&punch, &velPunch, to: 0, omega: Feel.punchOmega, dt: dt)
        if dt > 0 {
            let w = Feel.shakeOmega, z = Feel.shakeDamping
            let steps = max(1, Int((dt / 0.004).rounded(.up)))
            let h = dt / Float(steps)
            for _ in 0..<steps {
                shakeVel += (-w * w * shakeOffset - 2 * z * w * shakeVel) * h
                shakeOffset += shakeVel * h
            }
        }
        shake = 0
        var p = pos + shakeOffset
        // The caster's limbs reach far in big moves (raised arms, kicks): give her more room than the target.
        p = Self.keepClear(p, of: [c.attackerRoot ?? c.player], clearance: 2.1)
        p = Self.keepClear(p, of: [c.defenderRoot ?? c.enemy], clearance: 1.5)
        p = Self.clampToArena(p, margin: Feel.cameraMargin * 0.5)
        let lk = Self.clampToArena(look, margin: 0)
        node.simdPosition = p
        var fwd = lk - p
        fwd = simd_length(fwd) > 1e-4 ? simd_normalize(fwd) : SIMD3(0, 0, 1)
        let up = simd_quatf(angle: dutch * .pi / 180, axis: fwd).act(SIMD3<Float>(0, 1, 0))
        node.simdLook(at: lk, up: up, localFront: SIMD3<Float>(0, 0, -1))
        node.camera?.fieldOfView = CGFloat(max(20, fov + punch))
        returnFrom = (p, lk, fov)
        returnStart = c.now
    }

    /// Never put the lens inside or right against a fighter (special shots sit close to the attacker; with the pair
    /// at close range the camera could end up in a body — a black silhouette filling the screen). Pushes the camera
    /// out horizontally to `Feel.bodyClearance` from each fighter's body axis.
    static func keepClear(_ p: SIMD3<Float>, of bodies: [SIMD3<Float>], clearance: Float = Feel.bodyClearance) -> SIMD3<Float> {
        var q = p
        for b in bodies {
            var d = SIMD2<Float>(q.x - b.x, q.z - b.z)
            let l = simd_length(d)
            // Only near body height (the rig sits well above the heads).
            guard l < clearance, q.y < b.y + 2.6 else { continue }
            if l < 1e-3 { d = SIMD2(1, 0) } else { d /= l }
            q.x = b.x + d.x * clearance
            q.z = b.z + d.y * clearance
        }
        return q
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
        // Special / ultimate: one steady side-on shot that slowly dollies out (CameraTrack).
        if let side = c.closeUpSide {
            let att = side == 0 ? p : e, def = side == 0 ? e : p
            let fw = side == 0 ? f : -f                 // attacker → defender
            let sd = side == 0 ? right : -right         // always the same screen side for each attacker
            let sh = track.shot
            let k = CameraTrack.progress(now: c.now, start: c.trackStart, lastHit: c.trackLastHit)
            let off = sh.start + (sh.end - sh.start) * k
            let camPos = att + sd * off.x + SIMD3(0, off.y, 0) + fw * off.z
            let chest = c.closeUpChest + SIMD3(0, 0.1, 0)
            let mid = (att + def) / 2 + SIMD3(0, 1.0, 0)
            let lw = sh.lookStart + (sh.lookEnd - sh.lookStart) * k
            return (camPos, chest + (mid - chest) * lw, sh.fovStart + (sh.fovEnd - sh.fovStart) * k, 0)
        }
        // Follow camera: lock onto one fighter and ride behind them along the line to the opponent (turns with the
        // fight, follows dashes / knockbacks / side-steps); the user's distance / height / side / FOV still apply.
        let user0 = CameraSettings.shared
        if user0.follow {
            let lockA = user0.followSide == 0 ? p : e
            let other = user0.followSide == 0 ? e : p
            var dir = other - lockA
            dir.y = 0
            dir = simd_length(dir) > 1e-3 ? simd_normalize(dir) : (user0.followSide == 0 ? f : -f)
            let sideV = SIMD3<Float>(dir.z, 0, -dir.x)           // right of the travel line
            let k = max(1, c.playerScale)
            let fov = Float(user0.fov) + 4
            let back = 4.6 * k * Float(user0.distance)
            let pos = lockA - dir * back + SIMD3(0, 2.4 * k * Float(user0.height), 0) + sideV * (0.7 * k + Float(user0.side))
            let look = lockA + (other - lockA) * 0.55 + SIMD3(0, 1.0, 0) + sideV * 0.2
            return (pos, look, fov, 0)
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
