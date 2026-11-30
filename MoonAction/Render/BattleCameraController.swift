import SceneKit
import simd

/// Dynamic battle camera: a fixed spring-damped over-the-shoulder rig (DBL style), dash FOV nudge,
/// special / ultimate low-angle close-up, combo side view, shake and impact kick.
/// Everything is smoothed with a critically damped spring; there are no hard cuts.
@MainActor
final class BattleCameraController {
    struct Context {
        var player: SIMD3<Float>
        var enemy: SIMD3<Float>
        var gap: Float
        /// 0…1: player is comboing / player is being comboed.
        var comboW: Float
        var guardW: Float
        /// Side doing a special / ultimate startup (close-up), if any.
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
    }

    private(set) var pos = SIMD3<Float>(0, 3, -9)
    private(set) var look = SIMD3<Float>(0, 1.2, 0)
    private(set) var fov: Float = 48
    private var velPos = SIMD3<Float>(repeating: 0)
    private var velLook = SIMD3<Float>(repeating: 0)
    private var velFov: Float = 0

    var shake: Float = 0
    private var shakeT: Float = 0
    var kick = SIMD3<Float>(repeating: 0)

    private var dashUntil: Double = 0
    private var closeUpStart: Double = -1

    /// Current FOV presets (brief §3.2).
    enum FOV {
        static let neutral: Float = 48
        static let dash: Float = 56
        static let vanish: Float = 50
        static let closeUp: Float = 38
    }

    var isDashing: Bool { lastNow < dashUntil }
    private var lastNow: Double = 0

    /// Forward dash / strike rush: lower, slightly closer, wider FOV for speed.
    func dashPulse(now: Double, duration: Double) { dashUntil = max(dashUntil, now + duration + 0.12) }

    /// Vanish: the camera stays on its rig (a hard 120° cut was disorienting); afterimages sell the move.
    func vanishCut(_ c: Context, vanisher: SIMD3<Float>) {}

    func snap(_ c: Context) {
        let t = target(c)
        pos = t.pos
        look = t.look
        fov = t.fov
        velPos = .zero
        velLook = .zero
        velFov = 0
    }

    /// Advance and write to the camera node.
    func update(_ c: Context, dt: Float, node: SCNNode) {
        lastNow = c.now
        let t = target(c)
        let stiff: Float = c.closeUpSide != nil ? 8 : 4.5
        Self.spring(&pos, &velPos, to: t.pos, omega: stiff, dt: dt)
        Self.spring(&look, &velLook, to: t.look, omega: stiff * 1.2, dt: dt)
        Self.spring(&fov, &velFov, to: t.fov, omega: 8, dt: dt)
        var p = pos + kick
        kick *= max(0, 1 - dt * 12)
        // Shake: smooth low-frequency wobble (no per-frame random jitter), capped and quickly damped.
        shake = CameraSettings.shared.shake ? min(shake, 0.12) : 0
        shakeT += dt
        if shake > 0.001 {
            let t = shakeT * 38
            p += SIMD3(sin(t) * 0.8, sin(t * 1.31 + 1.7), sin(t * 0.77 + 0.4) * 0.5) * shake
            shake *= max(0, 1 - dt * 12)
        }
        node.simdPosition = p
        node.simdLook(at: look, up: SIMD3<Float>(0, 1, 0), localFront: SIMD3<Float>(0, 0, -1))
        node.camera?.fieldOfView = CGFloat(fov)
    }

    // MARK: Framing

    private func target(_ c: Context) -> (pos: SIMD3<Float>, look: SIMD3<Float>, fov: Float) {
        let p = c.player, e = c.enemy
        // Fixed rig axis: the arena's z axis (player side → enemy side). Side-steps / vanishes shift the fighters
        // on screen but never rotate the camera around them.
        let f = SIMD3<Float>(0, 0, 1)
        let right = SIMD3<Float>(-1, 0, 0)
        // Strike clash: low, side-on, slowly orbiting the collision point.
        if let cc = c.clashCenter {
            let a = Float(c.now * 0.35)
            let dir = SIMD3<Float>(cos(a) * 0.95 + 0.05, 0, sin(a) * 0.3)
            return (cc + simd_normalize(dir) * 5.2 + SIMD3(0, 0.6, 0), cc + SIMD3(0, -0.1, 0), 44)
        }
        // Staged-special wide shot: far enough that both fighters stay whole in portrait while they leap / blink.
        if c.wide {
            let mid = (p + e) / 2
            return (mid + SIMD3(6.5, 3.6, -3.0), mid + SIMD3(0, 0.9, 0), 52)
        }
        // Rising Rush: wide side view of the whole exchange.
        if c.rush {
            let mid = (p + e) / 2
            return (mid + SIMD3(4.6, 2.0, -0.6), mid + SIMD3(0, 1.2, 0), 55)
        }
        // Special / ultimate close-up (the only shot that leaves the rig).
        if let s = c.closeUpSide {
            if closeUpStart < 0 { closeUpStart = c.now }
            let a = s == 0 ? p : e
            let fw = s == 0 ? f : -f
            let side = s == 0 ? right : -right
            // Side-on (70° → 85° off the facing axis): neither fighter can stand between the lens and the attacker.
            let orbit = Float.pi * 70 / 180 + Float(min(1, (c.now - closeUpStart) / 0.9)) * (.pi / 12)
            let dir = fw * cos(orbit) + side * sin(orbit)
            return (a + dir * 3.0 + SIMD3(0, 0.9, 0), c.closeUpChest + fw * 0.4 + SIMD3(0, 0.2, 0), FOV.closeUp)
        }
        closeUpStart = -1
        // Rig: pulled well back and above, looking down, so the WHOLE player stands at screen center (x ≈ 50 %)
        // above the card row (head ≈ 22 %, feet ≈ 56 % of the screen) and the opponent sits just right of center,
        // further up. The camera follows only half of the fighters' sideways drift.
        let drift = SIMD3<Float>((p.x + e.x) * 0.25, 0, 0)
        let k = max(1, c.playerScale)
        let guardPull = c.guardW * (1 - c.comboW)
        // Player's custom view (pause menu) scales the rig: distance, height, sideways shift, FOV.
        let user = CameraSettings.shared
        let back = (7.2 - c.comboW * 0.6 + guardPull * 0.6) * k * Float(user.distance)
        let shift = -right * Float(user.side)
        var pos = SIMD3<Float>(0, 3.2 * k * Float(user.height), p.z - back) + drift + right * 0.8 * k + shift
        let look = SIMD3<Float>(0, -0.2, p.z + 1.8) + drift - right * 0.2 + shift
        var fov = Float(user.fov)
        if isDashing { fov += 4 }
        pos.y += guardPull * 0.2
        return (pos, look, fov)
    }

    /// Critically damped spring (no overshoot).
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
