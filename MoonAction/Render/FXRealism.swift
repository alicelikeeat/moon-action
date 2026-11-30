import SceneKit
import UIKit
import simd

// MARK: - Effect lights

/// Effects that light the world: a small pool of omni lights per effects parent (explosions, impacts, beams,
/// teleports light up the fighters and the ground in their colour, then fade). The cel material's lighting model
/// adds every light's (attenuated) intensity, so the glow lands on characters in their toon bands.
@MainActor
enum FXLight {
    static let poolSize = 5   // + the arena's 3 lights = SceneKit's 8-lights-per-object limit

    private static func pool(in parent: SCNNode) -> [SCNNode] {
        if let holder = parent.childNode(withName: "fx.lights", recursively: false) { return holder.childNodes }
        let holder = SCNNode()
        holder.name = "fx.lights"
        parent.addChildNode(holder)
        for _ in 0..<poolSize {
            let n = SCNNode()
            let l = SCNLight()
            l.type = .omni
            l.intensity = 0
            l.castsShadow = false
            l.attenuationStartDistance = 0.3
            l.attenuationEndDistance = 4
            l.attenuationFalloffExponent = 2
            n.light = l
            holder.addChildNode(n)
        }
        return holder.childNodes
    }

    /// How many pool lights may be used at once (lowered by `PerfGovernor` when the phone runs hot).
    static var activeLimit = poolSize

    /// A free pool light; else the dimmest short flash; sustained (follow) lights are only taken as a last resort.
    private static func pick(in parent: SCNNode) -> SCNNode? {
        let all = Array(pool(in: parent).prefix(max(1, min(poolSize, activeLimit))))
        if let free = all.first(where: { !$0.hasActions }) { return free }
        let flashes = all.filter { $0.name != "follow" }
        return (flashes.isEmpty ? all : flashes).min { ($0.light?.intensity ?? 0) < ($1.light?.intensity ?? 0) }
    }

    /// Burst of light: rises over `attack`, then decays (quadratic ease-out) over `duration`; `flicker` (0…1) makes
    /// fire-like intensity jitter.
    static func flash(in parent: SCNNode, at p: SIMD3<Float>, color: UIColor, intensity: CGFloat, range: CGFloat,
                      duration: Double, attack: Double = 0.02, flicker: CGFloat = 0) {
        guard let n = pick(in: parent), let l = n.light else { return }
        n.removeAllActions()
        n.name = "flash"
        n.simdPosition = p
        l.color = color
        l.attenuationStartDistance = range * 0.08
        l.attenuationEndDistance = range
        let total = attack + duration
        n.runAction(.sequence([
            .customAction(duration: total) { node, e in
                let t = Double(e)
                var k = t < attack ? t / max(0.001, attack) : 1 - (t - attack) / max(0.001, duration)
                k = max(0, min(1, k))
                if t >= attack { k *= k }
                var i = intensity * CGFloat(k)
                if flicker > 0 { i *= 1 - flicker * CGFloat.random(in: 0...1) }
                node.light?.intensity = i
            },
            .run { $0.light?.intensity = 0 },
        ]))
    }

    /// Sustained light that follows `target` (beam ends, projectiles, charging orbs) for `duration`, pulsing a little,
    /// then fades out over 0.15 s.
    static func follow(_ target: SCNNode, in parent: SCNNode, color: UIColor, intensity: CGFloat, range: CGFloat,
                       duration: Double, pulse: CGFloat = 0.15) {
        guard let n = pick(in: parent), let l = n.light else { return }
        n.removeAllActions()
        n.name = "follow"
        l.color = color
        l.attenuationStartDistance = range * 0.08
        l.attenuationEndDistance = range
        let fade = 0.15
        n.runAction(.sequence([
            .customAction(duration: duration + fade) { node, e in
                let t = Double(e)
                if target.parent != nil { node.simdPosition = target.presentation.simdWorldPosition }
                let k = t < 0.05 ? t / 0.05 : (t > duration ? max(0, 1 - (t - duration) / fade) : 1)
                let wobble = 1 - pulse + pulse * CGFloat(0.5 + 0.5 * sin(t * 40))
                node.light?.intensity = intensity * CGFloat(k) * wobble
            },
            .run { $0.light?.intensity = 0 },
        ]))
    }

    /// Hot, slightly whitened version of an effect colour (light from energy reads brighter than the energy itself).
    static func hot(_ c: UIColor) -> UIColor { c.lighter(0.35) }
}

// MARK: - Procedural textures (turbulent fire / smoke flipbooks, scorch, energy flow)

@MainActor
enum FXTex {
    // Value noise + fBm (deterministic, tileable enough for small sprites).
    nonisolated static func hash(_ x: Int, _ y: Int, _ s: Int) -> Float {
        var h = UInt32(truncatingIfNeeded: x &* 374761393 &+ y &* 668265263 &+ s &* 2147483647)
        h = (h ^ (h >> 13)) &* 1274126177
        h ^= h >> 16
        return Float(h & 0xFFFF) / 65535
    }

    nonisolated private static func noise(_ x: Float, _ y: Float, _ s: Int) -> Float {
        let xi = Int(floor(x)), yi = Int(floor(y))
        let xf = x - floor(x), yf = y - floor(y)
        let u = xf * xf * (3 - 2 * xf), v = yf * yf * (3 - 2 * yf)
        let a = hash(xi, yi, s), b = hash(xi + 1, yi, s), c = hash(xi, yi + 1, s), d = hash(xi + 1, yi + 1, s)
        let top: Float = a + (b - a) * u
        let bottom: Float = c + (d - c) * u
        return top + (bottom - top) * v
    }

    nonisolated static func fbm(_ x: Float, _ y: Float, _ s: Int, octaves: Int = 4) -> Float {
        var sum: Float = 0, amp: Float = 0.5, f: Float = 1
        for o in 0..<octaves {
            sum += amp * noise(x * f, y * f, s + o * 17)
            f *= 2.03
            amp *= 0.5
        }
        return sum
    }

    /// Grayscale + alpha image from a per-pixel function (value, alpha in 0…1).
    private static func image(width: Int, height: Int, _ f: (Int, Int) -> (Float, Float)) -> UIImage {
        var px = [UInt8](repeating: 0, count: width * height * 4)
        for y in 0..<height {
            for x in 0..<width {
                let (v, a) = f(x, y)
                let i = (y * width + x) * 4
                let av = max(0, min(1, a))
                let vv = max(0, min(1, v)) * av                       // premultiplied
                px[i] = UInt8(vv * 255); px[i + 1] = UInt8(vv * 255); px[i + 2] = UInt8(vv * 255); px[i + 3] = UInt8(av * 255)
            }
        }
        let cs = CGColorSpaceCreateDeviceRGB()
        let ctx = CGContext(data: &px, width: width, height: height, bitsPerComponent: 8, bytesPerRow: width * 4, space: cs,
                            bitmapInfo: CGImageAlphaInfo.premultipliedLast.rawValue)!
        return UIImage(cgImage: ctx.makeImage()!)
    }

    static let frames = 4   // flipbooks are frames × frames

    /// Turbulent fire puff flipbook (4×4, 64 px frames): a hot core that boils, breaks up and burns out.
    static let fire: UIImage = FXTex.flipbook(seed: 3) { (u: Float, v: Float, t: Float, s: Int) -> (Float, Float) in
        let r: Float = (u * u + v * v).squareRoot()
        let nx: Float = u * 2.6 + t * 1.7
        let ny: Float = v * 2.6 - t * 2.4
        let n: Float = FXTex.fbm(nx, ny, s)
        let edge: Float = 0.95 - t * 0.35                            // shrinks as it burns out
        let core: Float = max(0, 1 - r / edge)
        let shape: Float = core + (n - 0.5) * 0.9
        let fade: Float = 1 - t * 0.55
        let a: Float = FXTex.smooth(0.05, 0.45, shape) * fade
        let heat: Float = FXTex.smooth(0.2, 0.9, shape + n * 0.3)
        return (0.55 + 0.45 * heat, a)
    }

    /// Soft billowing smoke flipbook: wispy edges that expand and thin out.
    static let smoke: UIImage = FXTex.flipbook(seed: 11) { (u: Float, v: Float, t: Float, s: Int) -> (Float, Float) in
        let r: Float = (u * u + v * v).squareRoot()
        let nx: Float = u * 2.0 + t * 0.8
        let ny: Float = v * 2.0 + t * 0.5
        let n: Float = FXTex.fbm(nx, ny, s, octaves: 5)
        let radius: Float = 0.75 + t * 0.25
        let core: Float = max(0, 1 - r / radius) * 1.2
        let shape: Float = core + (n - 0.5) * 1.1
        let a: Float = FXTex.smooth(0.1, 0.6, shape) * (0.9 - t * 0.5)
        return (0.75 + 0.25 * n, a)
    }

    /// Scorch decal: dark burnt centre with a ragged, noisy edge.
    static let scorch: UIImage = FXTex.image(width: 128, height: 128) { (x: Int, y: Int) -> (Float, Float) in
        let u: Float = Float(x) / 64 - 1
        let v: Float = Float(y) / 64 - 1
        let r: Float = (u * u + v * v).squareRoot()
        let n: Float = FXTex.fbm(u * 3 + 10, v * 3 + 10, 29, octaves: 5)
        let shape: Float = (1 - r) * 1.3 + (n - 0.5) * 0.8
        let a: Float = FXTex.smooth(0.05, 0.5, shape) * 0.85
        return (0.04 + 0.08 * n, a)
    }

    /// Flowing energy stripes along a beam (tileable in v).
    static let flow: UIImage = FXTex.image(width: 64, height: 128) { (x: Int, y: Int) -> (Float, Float) in
        let u: Float = Float(x) / 64
        let v: Float = Float(y) / 128
        let n1: Float = FXTex.fbm(u * 4, v * 6, 41)
        let n2: Float = FXTex.fbm(u * 9, v * 14, 43)
        let n: Float = n1 * 0.6 + n2 * 0.4
        let phase: Float = (v * 6 + n * 2.5) * Float.pi * 2
        let streak: Float = 0.55 + 0.45 * sin(phase)
        return (0.6 + 0.4 * streak, 1)
    }

    nonisolated static func smooth(_ a: Float, _ b: Float, _ x: Float) -> Float {
        let t = max(0, min(1, (x - a) / (b - a)))
        return t * t * (3 - 2 * t)
    }

    /// frames×frames atlas of 64 px frames; `f(u, v, t, seed)` with u, v in -1…1 and t the frame progress 0…1.
    private static func flipbook(seed: Int, _ f: @escaping (Float, Float, Float, Int) -> (Float, Float)) -> UIImage {
        let fs = 64, n = frames
        return image(width: fs * n, height: fs * n) { x, y in
            let fx = x / fs, fy = y / fs
            let idx = fy * n + fx
            let t = Float(idx) / Float(n * n - 1)
            let half = Float(fs / 2)
            let u: Float = Float(x % fs) / half - 1
            let v: Float = Float(y % fs) / half - 1
            return f(u, v, t, seed)
        }
    }

    /// Configure a particle system to play one of the flipbooks over each particle's life.
    static func useFlipbook(_ p: SCNParticleSystem, _ img: UIImage, life: CGFloat) {
        p.particleImage = img
        p.imageSequenceRowCount = frames
        p.imageSequenceColumnCount = frames
        p.imageSequenceFrameRate = CGFloat(frames * frames) / max(0.1, life)
        p.imageSequenceAnimationMode = .clamp
        p.imageSequenceInitialFrame = 0
        p.imageSequenceInitialFrameVariation = 2
    }
}

// MARK: - Physical leftovers (debris, scorch)

@MainActor
enum FXDebris {
    /// Small rock chunks thrown out in ballistic arcs (gravity), tumbling, settling and fading.
    static func rocks(at p: SIMD3<Float>, count: Int, speed: Float, color: UIColor, in parent: SCNNode) {
        guard VFX.particlesEnabled else { return }
        let mat = Toon.material(color, rim: false)
        for _ in 0..<count {
            let s = CGFloat(Float.random(in: 0.04...0.11))
            let geo = SCNBox(width: s, height: s * CGFloat(Float.random(in: 0.6...1.2)), length: s, chamferRadius: s * 0.2)
            geo.materials = [mat]
            let n = SCNNode(geometry: geo)
            n.simdPosition = SIMD3(p.x, max(0.05, p.y), p.z)
            parent.addChildNode(n)
            let a = Float.random(in: 0..<(2 * .pi))
            let up = Float.random(in: 0.5...1.0)
            let flat: Float = 1 - up * 0.5
            let mag: Float = speed * Float.random(in: 0.5...1.0)
            var vel = SIMD3<Float>(cos(a) * flat, up, sin(a) * flat) * mag
            let spin = SIMD3<Float>(Float.random(in: -14...14), Float.random(in: -14...14), Float.random(in: -14...14))
            let life = Double.random(in: 0.9...1.4)
            var last: CGFloat = 0
            n.runAction(.sequence([
                .customAction(duration: life) { node, e in
                    let dt = Float(e - last)
                    last = e
                    vel.y -= 9.8 * dt
                    var q = node.simdPosition + vel * dt
                    if q.y < 0.03 {                                    // bounce, losing most energy
                        q.y = 0.03
                        vel = SIMD3(vel.x * 0.45, -vel.y * 0.3, vel.z * 0.45)
                    }
                    node.simdPosition = q
                    let spinRate: Float = q.y > 0.04 ? 1 : 0.2
                    node.simdEulerAngles += spin * (dt * spinRate)
                },
                .fadeOut(duration: 0.4),
                .removeFromParentNode(),
            ]))
        }
    }

    /// Burnt mark on the ground that slowly fades.
    static func scorch(at p: SIMD3<Float>, size: CGFloat, in parent: SCNNode) {
        let plane = SCNPlane(width: size, height: size)
        let m = SCNMaterial()
        m.diffuse.contents = FXTex.scorch
        m.lightingModel = .constant
        m.blendMode = .alpha
        m.writesToDepthBuffer = false
        plane.materials = [m]
        let n = SCNNode(geometry: plane)
        n.simdPosition = SIMD3(p.x, 0.012, p.z)
        n.simdEulerAngles = SIMD3(-.pi / 2, Float.random(in: 0..<(2 * .pi)), 0)
        n.renderingOrder = -5
        parent.addChildNode(n)
        n.runAction(.sequence([.wait(duration: 2.5), .fadeOut(duration: 1.5), .removeFromParentNode()]))
    }
}
