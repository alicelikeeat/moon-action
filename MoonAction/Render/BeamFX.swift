import SceneKit
import UIKit
import simd

/// Extra layers for energy beams (specials / ultimates): charge debris, shockwave rings, spiral trails, ground wake.
@MainActor
enum BeamFX {
    /// Rocks lift off the ground around `base` while a beam charges, slowly orbiting and jittering with energy.
    /// Returns the rock nodes so the firing can blast them away.
    @discardableResult
    static func levitate(around base: SIMD3<Float>, count: Int, duration: Double, color: UIColor, in fx: SCNNode) -> [SCNNode] {
        guard VFX.particlesEnabled else { return [] }
        let mat = Toon.material(UIColor(white: 0.34, alpha: 1), rim: false)
        mat.emission.contents = color.darker(0.6)
        var nodes: [SCNNode] = []
        for i in 0..<count {
            let s = CGFloat(Float.random(in: 0.06...0.18))
            let geo = SCNBox(width: s, height: s * CGFloat(Float.random(in: 0.6...1.3)), length: s, chamferRadius: s * 0.25)
            geo.materials = [mat]
            let n = SCNNode(geometry: geo)
            let a0: Float = Float(i) / Float(count) * 2 * .pi + Float.random(in: -0.3...0.3)
            let r: Float = Float.random(in: 0.9...1.8)
            let top: Float = Float.random(in: 0.6...2.4)
            let spin = SIMD3<Float>(Float.random(in: -3...3), Float.random(in: -3...3), Float.random(in: -3...3))
            n.simdPosition = base + SIMD3(cos(a0) * r, 0.05, sin(a0) * r)
            fx.addChildNode(n)
            let delay = Double(i) * 0.03
            n.runAction(.sequence([
                .wait(duration: delay),
                .customAction(duration: max(0.1, duration - delay)) { node, e in
                    let t = Float(e) / Float(max(0.1, duration - delay))
                    let rise: Float = 1 - (1 - t) * (1 - t)
                    let a: Float = a0 + t * 1.6
                    let jitter: Float = 0.03 * sin(Float(e) * 60 + a0 * 7)
                    node.simdPosition = base + SIMD3(cos(a) * r, 0.05 + rise * top + jitter, sin(a) * r)
                    node.simdEulerAngles = spin * Float(e)
                },
            ]), forKey: "levitate")
            nodes.append(n)
        }
        return nodes
    }

    /// The beam fires: the floating rocks are blasted outward (away from the shooter's front) and fall.
    static func blastAway(_ rocks: [SCNNode], from origin: SIMD3<Float>, forward: SIMD3<Float>) {
        for n in rocks {
            n.removeAction(forKey: "levitate")
            var dir: SIMD3<Float> = n.simdPosition - origin
            dir.y = 0
            let len = simd_length(dir)
            dir = len > 1e-3 ? dir / len : SIMD3(1, 0, 0)
            var vel: SIMD3<Float> = (dir * 5 + forward * 3 + SIMD3(0, 2.5, 0)) * Float.random(in: 0.7...1.3)
            var last: CGFloat = 0
            n.runAction(.sequence([
                .customAction(duration: 1.1) { node, e in
                    let dt = Float(e - last)
                    last = e
                    vel.y -= 9.8 * dt
                    var p = node.simdPosition + vel * dt
                    if p.y < 0.04 { p.y = 0.04; vel = SIMD3(vel.x * 0.5, -vel.y * 0.25, vel.z * 0.5) }
                    node.simdPosition = p
                    node.simdEulerAngles += SIMD3(dt * 9, dt * 6, 0)
                },
                .fadeOut(duration: 0.3),
                .removeFromParentNode(),
            ]))
        }
    }

    /// Shockwave rings racing down the beam from the muzzle to the target.
    static func travelRings(from a: SIMD3<Float>, to b: SIMD3<Float>, radius: Float, color: UIColor, count: Int, in fx: SCNNode) {
        let d = b - a
        let len = simd_length(d)
        guard len > 0.1 else { return }
        let dir = d / len
        let orient = simd_quatf(from: SIMD3(0, 1, 0), to: dir)
        for i in 0..<count {
            let ring = SCNNode(geometry: SCNTorus(ringRadius: CGFloat(radius * 1.6), pipeRadius: CGFloat(radius * 0.12)))
            ring.geometry?.materials = [Toon.energy(color.lighter(0.4), alpha: 0.85)]
            ring.simdOrientation = orient
            ring.simdPosition = a
            ring.opacity = 0
            fx.addChildNode(ring)
            let travel = 0.32
            ring.runAction(.sequence([
                .wait(duration: Double(i) * 0.09),
                .fadeIn(duration: 0.02),
                .group([
                    .customAction(duration: travel) { node, e in
                        let t = Float(e / travel)
                        node.simdPosition = a + d * t
                        let k: Float = 0.6 + 1.2 * t
                        node.simdScale = SIMD3(k, k, k)
                    },
                    .sequence([.wait(duration: travel * 0.6), .fadeOut(duration: travel * 0.4)]),
                ]),
                .removeFromParentNode(),
            ]))
        }
    }

    /// Two glowing motes spiralling along the beam (leaving trails) for `duration`.
    static func spiral(from a: SIMD3<Float>, to b: SIMD3<Float>, radius: Float, color: UIColor, duration: Double, in fx: SCNNode) {
        let d = b - a
        let len = simd_length(d)
        guard len > 0.1 else { return }
        let dir = d / len
        // Perpendicular frame around the beam axis.
        let ref: SIMD3<Float> = abs(dir.y) < 0.9 ? SIMD3(0, 1, 0) : SIMD3(1, 0, 0)
        let side = simd_normalize(simd_cross(dir, ref))
        let up = simd_cross(side, dir)
        for k in 0..<2 {
            let mote = VFX.billboard(Toon.glowImage, color: color.lighter(0.5), size: CGFloat(radius * 1.2), intensity: 3)
            let trail = SCNParticleSystem()
            trail.particleImage = Toon.glowImage
            trail.birthRate = 160
            trail.particleLifeSpan = 0.22
            trail.particleSize = CGFloat(radius * 0.7)
            trail.blendMode = .additive
            trail.isLightingEnabled = false
            trail.particleIntensity = 2
            trail.propertyControllers = [.color: VFX.colorRamp([.white, color], [0, 1]), .opacity: VFX.ramp([0.9, 0]),
                                         .size: VFX.ramp([1, 0.2])]
            mote.addFXParticles(trail)
            fx.addChildNode(mote)
            let phase: Float = Float(k) * .pi
            let lap = 0.45
            mote.runAction(.sequence([
                .customAction(duration: duration) { node, e in
                    let t = Float((Double(e) / lap).truncatingRemainder(dividingBy: 1))
                    let ang: Float = phase + Float(e) * 18
                    let r: Float = radius * (1.4 + 0.3 * sin(Float(e) * 9))
                    node.simdPosition = a + d * t + (side * cos(ang) + up * sin(ang)) * r
                },
                .fadeOut(duration: 0.1),
                .removeFromParentNode(),
            ]))
        }
    }

    /// Dust torn up from the ground under the beam's whole path, then scorch marks left along it.
    static func groundWake(from a: SIMD3<Float>, to b: SIMD3<Float>, color: UIColor, duration: Double, in fx: SCNNode) {
        var flat = b - a
        flat.y = 0
        let len = simd_length(flat)
        guard len > 0.5 else { return }
        let mid = SIMD3<Float>((a.x + b.x) / 2, 0.05, (a.z + b.z) / 2)
        let yaw = atan2(flat.x, flat.z)
        let dust = SCNParticleSystem()
        FXTex.useFlipbook(dust, FXTex.smoke, life: 0.8)
        dust.birthRate = 70
        dust.emissionDuration = CGFloat(duration)
        dust.loops = false
        dust.particleLifeSpan = 0.8
        dust.emitterShape = SCNBox(width: 0.8, height: 0.05, length: CGFloat(len), chamferRadius: 0)
        dust.birthLocation = .volume
        dust.particleVelocity = 2.2
        dust.particleVelocityVariation = 1
        dust.emittingDirection = SCNVector3(0, 1, 0)
        dust.spreadingAngle = 50
        dust.particleSize = 0.5
        dust.particleAngleVariation = 180
        dust.dampingFactor = 2
        dust.blendMode = .alpha
        dust.isLightingEnabled = false
        dust.particleColor = UIColor(white: 0.78, alpha: 1)
        dust.propertyControllers = [.opacity: VFX.ramp([0, 0.5, 0], [0, 0.2, 1]), .size: VFX.ramp([0.5, 1.6])]
        let sparks = VFX.sparks(color, count: 0, speed: 4, size: 0.05, life: 0.4)
        sparks.birthRate = 120
        sparks.emissionDuration = CGFloat(duration)
        sparks.emitterShape = SCNBox(width: 0.6, height: 0.05, length: CGFloat(len), chamferRadius: 0)
        sparks.birthLocation = .volume
        sparks.emittingDirection = SCNVector3(0, 1, 0)
        sparks.spreadingAngle = 45
        let n = SCNNode()
        n.simdPosition = mid
        n.simdEulerAngles = SIMD3(0, yaw, 0)
        n.addFXParticles(dust)
        n.addFXParticles(sparks)
        fx.addChildNode(n)
        n.runAction(.sequence([.wait(duration: duration + 1.2), .removeFromParentNode()]))
        // Scorch marks along the path once it's done.
        let steps = max(2, Int(len / 1.6))
        n.runAction(.sequence([.wait(duration: duration), .run { _ in
            for i in 0..<steps {
                let t = (Float(i) + 0.5) / Float(steps)
                let p = SIMD3<Float>(a.x + (b.x - a.x) * t, 0, a.z + (b.z - a.z) * t)
                FXDebris.scorch(at: p, size: CGFloat(Float.random(in: 1.0...1.6)), in: fx)
            }
        }]))
    }

    /// Wide translucent sheath around an ultimate's beam (pulses with the beam).
    static func sheath(radius: Float, length: Float, color: UIColor) -> SCNNode {
        let cyl = SCNNode(geometry: SCNCylinder(radius: CGFloat(radius * 2.3), height: CGFloat(length)))
        let m = VFX.beamMaterial(color, intensity: 0.9)
        cyl.geometry?.materials = [m]
        cyl.simdPosition = SIMD3(0, length / 2, 0)
        cyl.opacity = 0.5
        cyl.runAction(.repeatForever(.sequence([.scale(to: 1.12, duration: 0.07), .scale(to: 0.92, duration: 0.07)])))
        return cyl
    }
}
