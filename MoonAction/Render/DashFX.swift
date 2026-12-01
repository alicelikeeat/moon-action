import SceneKit
import UIKit
import simd

/// Movement presentation in the Dragon Ball style:
///  - `aura`: a charging dash ("dragon dash") — the fighter bursts out of a shock ring wrapped in a flaring aura with a
///    bow shock in front, streaks peeling off behind in world space and a wake of dust under the path;
///  - `flyTrail` / `skid`: a knocked-away fighter leaves a streak trail through the air and digs a skid of dust when
///    the flight bottoms out.
@MainActor
enum DashFX {
    /// Wrap `root` in a dash aura for `duration` seconds. `forward` is the travel direction (flattened).
    static func aura(on root: SCNNode, height: Float, color: UIColor, forward: SIMD3<Float>, duration: Double, in fx: SCNNode) {
        var fw = forward
        fw.y = 0
        fw = simd_length(fw) > 1e-3 ? simd_normalize(fw) : SIMD3(0, 0, 1)
        let base = root.simdWorldPosition
        let h = max(0.6, height)

        // 1. Departure: vertical shock ring facing the travel direction + a dust kick + a flash of aura light.
        let ring = SCNNode(geometry: SCNTorus(ringRadius: 0.55 * CGFloat(h), pipeRadius: 0.03))
        ring.geometry?.materials = [Toon.energy(color.lighter(0.5), alpha: 0.9)]
        ring.simdPosition = base + SIMD3(0, 1.0 * h, 0) - fw * 0.2
        ring.simdOrientation = simd_quatf(from: SIMD3(0, 1, 0), to: fw)
        fx.addChildNode(ring)
        ring.runAction(.sequence([.group([.scale(to: 2.2, duration: 0.3), .fadeOut(duration: 0.3)]), .removeFromParentNode()]))
        VFX.dust(at: base + SIMD3(0, 0.1, 0), scale: 0.8, in: fx)
        FXLight.flash(in: fx, at: base + SIMD3(0, 1.0 * h, 0), color: FXLight.hot(color), intensity: 700, range: 4, duration: 0.3)

        guard VFX.particlesEnabled else { return }
        let carrier = SCNNode()
        carrier.name = "dash-aura"
        root.addChildNode(carrier)

        // 2. Flaring aura shell: streaks blown backwards along the body (emitted in world space so they trail).
        let shell = SCNParticleSystem()
        shell.particleImage = Toon.sparkImage
        shell.birthRate = 420
        shell.emitterShape = SCNCylinder(radius: 0.42 * CGFloat(h), height: 1.6 * CGFloat(h))
        shell.birthLocation = .surface
        shell.particleLifeSpan = 0.28
        shell.particleLifeSpanVariation = 0.08
        shell.particleVelocity = 2.5
        shell.particleVelocityVariation = 1
        shell.emittingDirection = SCNVector3(-fw.x, 0.6, -fw.z)
        shell.spreadingAngle = 18
        shell.particleSize = 0.07
        shell.particleSizeVariation = 0.03
        shell.stretchFactor = 0.12
        shell.blendMode = .additive
        shell.isLightingEnabled = false
        shell.isLocal = false
        shell.particleIntensity = 1.8
        shell.propertyControllers = [
            .color: VFX.colorRamp([.white, color.lighter(0.3), color], [0, 0.3, 1]),
            .opacity: VFX.ramp([0, 0.9, 0], [0, 0.2, 1]),
            .size: VFX.ramp([1, 0.4], [0, 1]),
        ]
        let shellNode = SCNNode()
        shellNode.simdPosition = SIMD3(0, 0.95 * h, 0)
        shellNode.addParticleSystem(shell)
        carrier.addChildNode(shellNode)

        // 3. Long speed streaks left hanging in the air behind the fighter.
        let streaks = SCNParticleSystem()
        streaks.particleImage = Toon.sparkImage
        streaks.birthRate = 160
        streaks.emitterShape = SCNBox(width: 0.5 * CGFloat(h), height: 1.4 * CGFloat(h), length: 0.2, chamferRadius: 0)
        streaks.birthLocation = .volume
        streaks.particleLifeSpan = 0.22
        streaks.particleVelocity = 9
        streaks.emittingDirection = SCNVector3(-fw.x, 0, -fw.z)
        streaks.spreadingAngle = 2
        streaks.particleSize = 0.035
        streaks.stretchFactor = 0.3
        streaks.blendMode = .additive
        streaks.isLightingEnabled = false
        streaks.isLocal = false
        streaks.propertyControllers = [
            .color: VFX.colorRamp([.white, color.lighter(0.4)], [0, 1]),
            .opacity: VFX.ramp([0.9, 0], [0, 1]),
        ]
        let streakNode = SCNNode()
        streakNode.simdPosition = SIMD3(0, 0.95 * h, 0)
        streakNode.addParticleSystem(streaks)
        carrier.addChildNode(streakNode)

        // 4. Ground wake: dust thrown sideways under the path.
        let wake = SCNParticleSystem()
        FXTex.useFlipbook(wake, FXTex.smoke, life: 0.55)
        wake.birthRate = 70
        wake.particleLifeSpan = 0.55
        wake.particleVelocity = 1.6
        wake.particleVelocityVariation = 0.6
        wake.emittingDirection = SCNVector3(-fw.x, 0.5, -fw.z)
        wake.spreadingAngle = 60
        wake.particleSize = 0.35
        wake.particleAngleVariation = 180
        wake.dampingFactor = 2.5
        wake.blendMode = .alpha
        wake.isLightingEnabled = false
        wake.isLocal = false
        wake.particleColor = UIColor(white: 0.82, alpha: 1)
        wake.propertyControllers = [.opacity: VFX.ramp([0, 0.4, 0], [0, 0.2, 1]), .size: VFX.ramp([0.6, 1.6])]
        let wakeNode = SCNNode()
        wakeNode.simdPosition = SIMD3(0, 0.08, 0)
        wakeNode.addParticleSystem(wake)
        carrier.addChildNode(wakeNode)

        // 5. Bow shock: a translucent energy cone around the front of the body (fresnel rim so the middle stays clear).
        let cone = SCNNode(geometry: SCNCone(topRadius: 0.08, bottomRadius: 0.62 * CGFloat(h), height: 1.25 * CGFloat(h)))
        let m = Toon.energy(color.lighter(0.35), alpha: 0.55)
        m.shaderModifiers = [.fragment: """
        float f = abs(dot(normalize(_surface.normal), normalize(_surface.view)));
        _output.color.rgb *= pow(1.0 - f, 2.0);
        """]
        cone.geometry?.materials = [m]
        // Cone axis is +Y; in the fighter's local space +Z is forward: tip forward, wide end around the body.
        cone.simdOrientation = simd_quatf(from: SIMD3(0, 1, 0), to: SIMD3(0, 0, 1))
        cone.simdPosition = SIMD3(0, 0.95 * h, 0.25 * h)
        cone.opacity = 0
        carrier.addChildNode(cone)
        cone.runAction(.sequence([.fadeOpacity(to: 1, duration: 0.06),
                                  .wait(duration: max(0, duration - 0.06)),
                                  .fadeOut(duration: 0.12)]))
        cone.runAction(.repeatForever(.sequence([.scale(to: 1.08, duration: 0.05), .scale(to: 0.95, duration: 0.05)])))

        // 6. Stop emitting at the end of the dash; let the trails finish, then clean up.
        carrier.runAction(.sequence([
            .wait(duration: duration),
            .run { n in n.enumerateChildNodes { c, _ in c.particleSystems?.forEach { $0.birthRate = 0 } } },
            .wait(duration: 0.6),
            .removeFromParentNode(),
        ]))
    }

    /// Streak trail behind a fighter blown away by a finisher.
    static func flyTrail(on root: SCNNode, height: Float, color: UIColor, duration: Double) {
        guard VFX.particlesEnabled else { return }
        let h = max(0.6, height)
        let p = SCNParticleSystem()
        p.particleImage = Toon.sparkImage
        p.birthRate = 140
        p.emitterShape = SCNSphere(radius: 0.35 * CGFloat(h))
        p.birthLocation = .volume
        p.particleLifeSpan = 0.3
        p.particleVelocity = 0.4
        p.particleSize = 0.09
        p.stretchFactor = 0.0
        p.blendMode = .additive
        p.isLightingEnabled = false
        p.isLocal = false
        p.propertyControllers = [
            .color: VFX.colorRamp([.white, color.lighter(0.3), color], [0, 0.3, 1]),
            .opacity: VFX.ramp([0.8, 0], [0, 1]),
            .size: VFX.ramp([1, 0.3], [0, 1]),
        ]
        let n = SCNNode()
        n.simdPosition = SIMD3(0, 1.0 * h, 0)
        n.addParticleSystem(p)
        root.addChildNode(n)
        n.runAction(.sequence([.wait(duration: duration), .run { $0.particleSystems?.forEach { $0.birthRate = 0 } },
                               .wait(duration: 0.4), .removeFromParentNode()]))
    }

    /// Feet dig in at the end of a knockback: a dust skid line along the slide.
    static func skid(at p: SIMD3<Float>, back: SIMD3<Float>, in fx: SCNNode) {
        VFX.dust(at: p + SIMD3(0, 0.08, 0), scale: 0.55, in: fx)
        guard VFX.particlesEnabled else { return }
        let d = SCNParticleSystem()
        d.particleImage = Toon.sparkImage
        d.birthRate = 300
        d.emissionDuration = 0.05
        d.loops = false
        d.particleLifeSpan = 0.35
        d.particleVelocity = 3
        d.particleVelocityVariation = 1.5
        d.emittingDirection = SCNVector3(-back.x, 0.6, -back.z)
        d.spreadingAngle = 35
        d.particleSize = 0.03
        d.acceleration = SCNVector3(0, -9, 0)
        d.blendMode = .alpha
        d.isLightingEnabled = false
        d.particleColor = UIColor(white: 0.75, alpha: 1)
        let n = SCNNode()
        n.simdPosition = p + SIMD3(0, 0.05, 0)
        n.addParticleSystem(d)
        fx.addChildNode(n)
        n.runAction(.sequence([.wait(duration: 0.8), .removeFromParentNode()]))
    }
}
