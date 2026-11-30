import SceneKit
import UIKit
import simd

/// Anime-style visual effects built from procedural textures + particles.
/// Energy materials use high emission so the camera's bloom makes them glow.
@MainActor
enum VFX {
    /// Player setting: particle effects on / off (sparks, smoke, dust, auras, embers). Saved in UserDefaults.
    static var particlesEnabled: Bool {
        get { UserDefaults.standard.object(forKey: "moonaction.particles") as? Bool ?? true }
        set {
            UserDefaults.standard.set(newValue, forKey: "moonaction.particles")
            FighterModel.refreshAuras()
        }
    }

    // MARK: - Procedural textures

    private static func render(_ size: CGFloat, _ draw: (CGContext, CGFloat) -> Void) -> UIImage {
        UIGraphicsImageRenderer(size: CGSize(width: size, height: size)).image { ctx in draw(ctx.cgContext, size) }
    }

    /// Sharp anime impact star.
    static let starburst: UIImage = render(256) { c, s in
        let center = CGPoint(x: s / 2, y: s / 2)
        let glow = CGGradient(colorsSpace: CGColorSpaceCreateDeviceRGB(),
                              colors: [UIColor.white.cgColor, UIColor.white.withAlphaComponent(0).cgColor] as CFArray, locations: [0, 1])!
        c.drawRadialGradient(glow, startCenter: center, startRadius: 0, endCenter: center, endRadius: s * 0.22, options: [])
        c.setFillColor(UIColor.white.cgColor)
        let spikes = 12
        for i in 0..<spikes {
            let a = CGFloat(i) / CGFloat(spikes) * 2 * .pi + (i % 2 == 0 ? 0 : 0.12)
            let len = s * (i % 2 == 0 ? 0.49 : 0.3)
            let w: CGFloat = s * 0.035
            c.move(to: CGPoint(x: center.x + cos(a + .pi / 2) * w, y: center.y + sin(a + .pi / 2) * w))
            c.addLine(to: CGPoint(x: center.x + cos(a) * len, y: center.y + sin(a) * len))
            c.addLine(to: CGPoint(x: center.x + cos(a - .pi / 2) * w, y: center.y + sin(a - .pi / 2) * w))
            c.closePath()
        }
        c.fillPath()
    }

    /// Thin soft ring (shockwaves).
    static let ring: UIImage = render(256) { c, s in
        let center = CGPoint(x: s / 2, y: s / 2)
        let g = CGGradient(colorsSpace: CGColorSpaceCreateDeviceRGB(),
                           colors: [UIColor.white.withAlphaComponent(0).cgColor, UIColor.white.cgColor,
                                    UIColor.white.withAlphaComponent(0).cgColor] as CFArray,
                           locations: [0.72, 0.86, 1])!
        c.drawRadialGradient(g, startCenter: center, startRadius: 0, endCenter: center, endRadius: s / 2, options: [])
    }

    /// Teardrop flame for auras.
    static let flame: UIImage = render(128) { c, s in
        let path = UIBezierPath()
        path.move(to: CGPoint(x: s * 0.5, y: s * 0.02))
        path.addCurve(to: CGPoint(x: s * 0.5, y: s * 0.98), controlPoint1: CGPoint(x: s * 0.95, y: s * 0.5),
                      controlPoint2: CGPoint(x: s * 0.85, y: s * 0.98))
        path.addCurve(to: CGPoint(x: s * 0.5, y: s * 0.02), controlPoint1: CGPoint(x: s * 0.15, y: s * 0.98),
                      controlPoint2: CGPoint(x: s * 0.05, y: s * 0.5))
        c.saveGState()
        c.addPath(path.cgPath)
        c.clip()
        let center = CGPoint(x: s / 2, y: s * 0.7)
        let g = CGGradient(colorsSpace: CGColorSpaceCreateDeviceRGB(),
                           colors: [UIColor.white.cgColor, UIColor.white.withAlphaComponent(0.25).cgColor] as CFArray, locations: [0, 1])!
        c.drawRadialGradient(g, startCenter: center, startRadius: 0, endCenter: center, endRadius: s * 0.6, options: [.drawsAfterEndLocation])
        c.restoreGState()
    }

    /// Soft noisy puff for smoke and fireballs.
    static let smoke: UIImage = render(128) { c, s in
        var gen = UInt64(7)
        func rnd() -> CGFloat {
            gen = gen &* 6364136223846793005 &+ 1442695040888963407
            return CGFloat((gen >> 33) & 0xFFFF) / CGFloat(0xFFFF)
        }
        for _ in 0..<26 {
            let r = s * (0.12 + rnd() * 0.2)
            let p = CGPoint(x: s / 2 + (rnd() - 0.5) * s * 0.45, y: s / 2 + (rnd() - 0.5) * s * 0.45)
            let g = CGGradient(colorsSpace: CGColorSpaceCreateDeviceRGB(),
                               colors: [UIColor(white: 1, alpha: 0.35).cgColor, UIColor(white: 1, alpha: 0).cgColor] as CFArray, locations: [0, 1])!
            c.drawRadialGradient(g, startCenter: p, startRadius: 0, endCenter: p, endRadius: r, options: [])
        }
    }

    /// Thin vertical light streak (teleport).
    static let streak: UIImage = UIGraphicsImageRenderer(size: CGSize(width: 32, height: 256)).image { ctx in
        let g = CGGradient(colorsSpace: CGColorSpaceCreateDeviceRGB(),
                           colors: [UIColor.white.withAlphaComponent(0).cgColor, UIColor.white.cgColor,
                                    UIColor.white.withAlphaComponent(0).cgColor] as CFArray, locations: [0, 0.5, 1])!
        ctx.cgContext.drawLinearGradient(g, start: CGPoint(x: 0, y: 0), end: CGPoint(x: 0, y: 256), options: [])
        ctx.cgContext.setBlendMode(.destinationIn)
        let h = CGGradient(colorsSpace: CGColorSpaceCreateDeviceRGB(),
                           colors: [UIColor.white.withAlphaComponent(0).cgColor, UIColor.white.cgColor,
                                    UIColor.white.withAlphaComponent(0).cgColor] as CFArray, locations: [0, 0.5, 1])!
        ctx.cgContext.drawLinearGradient(h, start: CGPoint(x: 0, y: 0), end: CGPoint(x: 32, y: 0), options: [])
    }

    // MARK: - Building blocks

    static func billboard(_ image: UIImage, color: UIColor, size: CGFloat, additive: Bool = true, intensity: CGFloat = 2) -> SCNNode {
        let plane = SCNPlane(width: size, height: size)
        let m = SCNMaterial()
        m.diffuse.contents = image
        m.multiply.contents = color
        m.emission.contents = image
        m.emission.intensity = intensity
        m.lightingModel = .constant
        m.blendMode = additive ? .add : .alpha
        m.writesToDepthBuffer = false
        m.isDoubleSided = true
        plane.materials = [m]
        let n = SCNNode(geometry: plane)
        n.constraints = [SCNBillboardConstraint()]
        return n
    }

    static func colorRamp(_ colors: [UIColor], _ times: [NSNumber]) -> SCNParticlePropertyController {
        let a = CAKeyframeAnimation()
        a.values = colors
        a.keyTimes = times
        return SCNParticlePropertyController(animation: a)
    }

    static func ramp(_ values: [NSNumber], _ times: [NSNumber]? = nil) -> SCNParticlePropertyController {
        let a = CAKeyframeAnimation()
        a.values = values
        a.keyTimes = times
        return SCNParticlePropertyController(animation: a)
    }

    /// Place a temporary effect node that removes itself.
    private static func spawn(_ n: SCNNode, at p: SIMD3<Float>, in parent: SCNNode, life: Double) {
        n.simdPosition = p
        parent.addChildNode(n)
        n.runAction(.sequence([.wait(duration: life), .removeFromParentNode()]))
    }

    private static func emitter(_ ps: SCNParticleSystem, at p: SIMD3<Float>, in parent: SCNNode, life: Double = 1.5) {
        let n = SCNNode()
        n.addFXParticles(ps)
        spawn(n, at: p, in: parent, life: life)
    }

    // MARK: - Particle systems

    static func sparks(_ color: UIColor, count: CGFloat, speed: CGFloat, size: CGFloat = 0.1, life: CGFloat = 0.3) -> SCNParticleSystem {
        let p = SCNParticleSystem()
        p.particleImage = Toon.sparkImage
        p.birthRate = count / 0.04
        p.emissionDuration = 0.04
        p.loops = false
        p.particleLifeSpan = life
        p.particleLifeSpanVariation = life * 0.4
        p.particleVelocity = speed
        p.particleVelocityVariation = speed * 0.6
        p.spreadingAngle = 180
        p.particleSize = size
        p.particleSizeVariation = size * 0.5
        p.stretchFactor = 0.035
        p.blendMode = .additive
        p.isLightingEnabled = false
        p.particleColor = .white
        p.dampingFactor = 1.6
        // Real sparks fall and cool: white-hot → colour → dull ember.
        p.acceleration = SCNVector3(0, -7, 0)
        p.particleIntensity = 2.2
        p.propertyControllers = [
            .color: colorRamp([.white, color.lighter(0.3), color, color.darker(0.5)], [0, 0.25, 0.7, 1]),
            .opacity: ramp([1, 1, 0], [0, 0.6, 1]),
        ]
        return p
    }

    /// Power-up aura: thin bright streaks rising fast along the body (flame-shaped shell), not blobs.
    static func auraSystem(_ color: UIColor) -> SCNParticleSystem {
        let p = SCNParticleSystem()
        p.particleImage = Toon.sparkImage
        p.birthRate = 0
        p.emitterShape = SCNCylinder(radius: 0.4, height: 1.4)
        p.birthLocation = .surface
        p.particleLifeSpan = 0.32
        p.particleLifeSpanVariation = 0.1
        p.particleVelocity = 3.4
        p.particleVelocityVariation = 1.2
        p.emittingDirection = SCNVector3(0, 1, 0)
        p.spreadingAngle = 5
        p.particleSize = 0.06
        p.particleSizeVariation = 0.02
        p.stretchFactor = 0.1
        p.blendMode = .additive
        p.isLightingEnabled = false
        p.acceleration = SCNVector3(0, 4, 0)
        p.propertyControllers = [
            .color: colorRamp([.white, color.lighter(0.3), color], [0, 0.3, 1]),
            .opacity: ramp([0, 0.85, 0], [0, 0.25, 1]),
            .size: ramp([1, 0.5], [0, 1]),
        ]
        return p
    }

    static func chargeSparks(_ color: UIColor) -> SCNParticleSystem {
        let p = SCNParticleSystem()
        p.particleImage = Toon.sparkImage
        p.birthRate = 0
        p.emitterShape = SCNSphere(radius: 1.3)
        p.birthLocation = .surface
        p.birthDirection = .surfaceNormal
        p.particleVelocity = -3.2
        p.particleLifeSpan = 0.35
        p.particleSize = 0.08
        p.stretchFactor = 0.05
        p.blendMode = .additive
        p.isLightingEnabled = false
        p.propertyControllers = [
            .color: colorRamp([color, .white], [0, 1]),
            .opacity: ramp([0, 1, 0.8], [0, 0.3, 1]),
        ]
        return p
    }

    // MARK: - Effects

    /// Hit impact: star flash + shockwave ring + sparks (+ debris for heavy).
    /// `scale` shrinks the flash for impacts close to the camera (hits on the player's own fighter).
    /// Hit spark in the arcade-fighter style: a tiny white core and short sparks along the hit. Nothing lingers.
    static func impact(at p: SIMD3<Float>, color: UIColor, heavy: Bool, in parent: SCNNode, dir: SIMD3<Float>? = nil, scale k: CGFloat = 1) {
        if let dir { directional(at: p, dir: dir, color: color, heavy: heavy, in: parent, scale: k) }
        // The hit lights up both fighters for an instant.
        FXLight.flash(in: parent, at: p, color: FXLight.hot(color), intensity: (heavy ? 1100 : 450) * k, range: (heavy ? 3.6 : 2.4) * k,
                      duration: heavy ? 0.16 : 0.09)
        if heavy { smokePuff(at: p, size: 0.5 * k, in: parent) }
        let core = billboard(Toon.glowImage, color: .white, size: (heavy ? 0.55 : 0.35) * k, intensity: 1.2)
        core.runAction(.group([.scale(to: 1.3, duration: 0.07), .fadeOut(duration: 0.07)]))
        spawn(core, at: p, in: parent, life: 0.12)
        if heavy {
            let ringNode = billboard(ring, color: color.lighter(0.3), size: 0.5 * k, intensity: 1.2)
            ringNode.scale = SCNVector3(0.4, 0.4, 0.4)
            ringNode.runAction(.group([.scale(to: 1.6, duration: 0.14), .fadeOut(duration: 0.14)]))
            spawn(ringNode, at: p, in: parent, life: 0.2)
        }
        if dir == nil {
            emitter(sparks(color, count: heavy ? 18 : 8, speed: heavy ? 9 : 6, size: (heavy ? 0.07 : 0.05) * k, life: 0.14), at: p, in: parent, life: 0.4)
        }
    }

    /// Fighting-game style hit sparks: fast streaks sprayed along the hit direction + a flat slash flash.
    static func directional(at p: SIMD3<Float>, dir: SIMD3<Float>, color: UIColor, heavy: Bool, in parent: SCNNode, scale k: CGFloat = 1) {
        let s = SCNParticleSystem()
        s.particleImage = Toon.sparkImage
        s.birthRate = heavy ? 500 : 220
        s.emissionDuration = 0.03
        s.loops = false
        s.particleLifeSpan = heavy ? 0.14 : 0.1
        s.particleLifeSpanVariation = 0.06
        s.particleVelocity = heavy ? 18 : 12
        s.particleVelocityVariation = 6
        s.emittingDirection = SCNVector3(dir.x, dir.y, dir.z)
        s.spreadingAngle = heavy ? 32 : 24
        s.particleSize = (heavy ? 0.09 : 0.06) * k
        s.stretchFactor = 0.07
        s.blendMode = .additive
        s.isLightingEnabled = false
        s.particleLifeSpan *= 1.6
        s.dampingFactor = 2
        s.acceleration = SCNVector3(0, -9, 0)
        s.particleIntensity = 2.4
        s.propertyControllers = [.color: colorRamp([.white, color.lighter(0.4), color, color.darker(0.5)], [0, 0.25, 0.7, 1]),
                                 .opacity: ramp([1, 1, 0], [0, 0.55, 1])]
        emitter(s, at: p, in: parent, life: 0.7)
    }

    static func muzzleSparks(at p: SIMD3<Float>, dir: SIMD3<Float>, color: UIColor, in parent: SCNNode) {
        let s = SCNParticleSystem()
        s.particleImage = Toon.sparkImage
        s.birthRate = 300
        s.emissionDuration = 0.03
        s.loops = false
        s.particleLifeSpan = 0.14
        s.particleVelocity = 10
        s.particleVelocityVariation = 4
        s.emittingDirection = SCNVector3(dir.x, dir.y, dir.z)
        s.spreadingAngle = 35
        s.particleSize = 0.05
        s.stretchFactor = 0.06
        s.blendMode = .additive
        s.isLightingEnabled = false
        s.propertyControllers = [.color: colorRamp([.white, color], [0, 1]), .opacity: ramp([1, 0])]
        emitter(s, at: p, in: parent, life: 0.4)
    }

    static func muzzle(at p: SIMD3<Float>, color: UIColor, size: CGFloat, in parent: SCNNode) {
        let core = billboard(Toon.glowImage, color: color.lighter(0.5), size: size * 0.6, intensity: 1.1)
        core.runAction(.group([.scale(to: 1.3, duration: 0.07), .fadeOut(duration: 0.07)]))
        spawn(core, at: p, in: parent, life: 0.12)
    }

    /// Energy ball for blasts.
    static func projectile(color: UIColor, radius: Float) -> SCNNode {
        let n = SCNNode()
        let core = SCNNode(geometry: SCNSphere(radius: CGFloat(radius * 0.5)))
        let cm = SCNMaterial()
        cm.diffuse.contents = UIColor.white
        cm.emission.contents = UIColor.white
        cm.emission.intensity = 1.6
        cm.lightingModel = .constant
        core.geometry?.materials = [cm]
        n.addChildNode(core)
        let corona = billboard(Toon.glowImage, color: color, size: CGFloat(radius * 2.2), intensity: 1.0)
        n.addChildNode(corona)
        let trail = SCNParticleSystem()
        trail.particleImage = Toon.glowImage
        trail.birthRate = 70
        trail.particleLifeSpan = 0.22
        trail.particleSize = CGFloat(radius * 2.2)
        trail.emitterShape = SCNSphere(radius: CGFloat(radius * 0.3))
        trail.birthLocation = .volume
        trail.blendMode = .additive
        trail.isLightingEnabled = false
        trail.propertyControllers = [
            .color: colorRamp([.white, color, color.darker(0.3)], [0, 0.3, 1]),
            .size: ramp([1, 0.1]),
            .opacity: ramp([0.9, 0]),
        ]
        n.addFXParticles(trail)
        return n
    }

    /// Soft-edged cylinder material (fresnel falloff) for beams.
    static func beamMaterial(_ color: UIColor, intensity: CGFloat) -> SCNMaterial {
        let m = SCNMaterial()
        m.diffuse.contents = color
        m.emission.contents = color
        m.emission.intensity = intensity
        m.lightingModel = .constant
        m.blendMode = .add
        m.writesToDepthBuffer = false
        m.isDoubleSided = false
        m.shaderModifiers = [.fragment: """
        float f = abs(dot(normalize(_surface.normal), normalize(_surface.view)));
        _output.color.rgb *= pow(f, 1.4);
        """]
        return m
    }

    /// Layered energy beam pointing along +Y of the returned holder (length `length`).
    static func beam(color: UIColor, radius: Float, length: Float) -> SCNNode {
        let holder = SCNNode()
        let outer = SCNNode(geometry: SCNCylinder(radius: CGFloat(radius * 1.25), height: CGFloat(length)))
        outer.geometry?.materials = [beamMaterial(color, intensity: 2)]
        outer.simdPosition = SIMD3(0, length / 2, 0)
        let mid = SCNNode(geometry: SCNCylinder(radius: CGFloat(radius * 0.75), height: CGFloat(length)))
        // Energy flowing along the beam (scrolling turbulent stripes) instead of a flat tube.
        let flowMat = beamMaterial(color.lighter(0.5), intensity: 3)
        flowMat.diffuse.contents = FXTex.flow
        flowMat.multiply.contents = color.lighter(0.5)
        flowMat.emission.contents = FXTex.flow
        for prop in [flowMat.diffuse, flowMat.emission] { prop.wrapS = .repeat; prop.wrapT = .repeat }
        mid.geometry?.materials = [flowMat]
        let reps = Float(max(1, length / 1.2))
        mid.runAction(.repeatForever(.customAction(duration: 1) { _, e in
            let t = SCNMatrix4MakeTranslation(0, -Float(e) * 2.5, 0)
            let m = SCNMatrix4Mult(SCNMatrix4MakeScale(1, reps, 1), t)
            flowMat.diffuse.contentsTransform = m
            flowMat.emission.contentsTransform = m
        }))
        mid.simdPosition = SIMD3(0, length / 2, 0)
        let core = SCNNode(geometry: SCNCylinder(radius: CGFloat(radius * 0.32), height: CGFloat(length)))
        core.geometry?.materials = [beamMaterial(.white, intensity: 6)]       // white-hot, over-exposed core
        core.simdPosition = SIMD3(0, length / 2, 0)
        for n in [outer, mid, core] { holder.addChildNode(n) }
        outer.runAction(.repeatForever(.sequence([.scale(to: 1.1, duration: 0.04), .scale(to: 0.94, duration: 0.04)])))

        // Spiralling energy along the beam
        let swirl = SCNParticleSystem()
        swirl.particleImage = Toon.sparkImage
        swirl.birthRate = 260
        swirl.particleLifeSpan = 0.3
        swirl.emitterShape = SCNCylinder(radius: CGFloat(radius * 1.3), height: CGFloat(length * 0.4))
        swirl.birthLocation = .surface
        swirl.particleVelocity = 14
        swirl.emittingDirection = SCNVector3(0, 1, 0)
        swirl.spreadingAngle = 8
        swirl.particleSize = CGFloat(radius * 0.35)
        swirl.stretchFactor = 0.08
        swirl.blendMode = .additive
        swirl.isLightingEnabled = false
        swirl.propertyControllers = [.color: colorRamp([.white, color], [0, 1]), .opacity: ramp([1, 0])]
        let swirlNode = SCNNode()
        swirlNode.simdPosition = SIMD3(0, length * 0.2, 0)
        swirlNode.addFXParticles(swirl)
        holder.addChildNode(swirlNode)

        let flare = billboard(starburst, color: color.lighter(0.4), size: CGFloat(radius * 6), intensity: 3)
        flare.runAction(.repeatForever(.sequence([.scale(to: 1.15, duration: 0.05), .scale(to: 0.9, duration: 0.05)])))
        holder.addChildNode(flare)
        return holder
    }

    /// Particles converging into the hand while charging a beam.
    static func chargeIn(color: UIColor, radius: CGFloat) -> SCNNode {
        let n = SCNNode()
        let p = SCNParticleSystem()
        p.particleImage = Toon.sparkImage
        p.birthRate = 140
        p.emitterShape = SCNSphere(radius: radius)
        p.birthLocation = .surface
        p.birthDirection = .surfaceNormal
        p.particleVelocity = -radius * 3.2
        p.particleLifeSpan = 0.3
        p.particleSize = 0.09
        p.stretchFactor = 0.06
        p.blendMode = .additive
        p.isLightingEnabled = false
        p.propertyControllers = [.color: colorRamp([color, .white], [0, 1]), .opacity: ramp([0, 1], [0, 0.4])]
        n.addFXParticles(p)
        let orb = billboard(Toon.glowImage, color: color.lighter(0.3), size: 0.5, intensity: 3)
        orb.name = "orb"
        n.addChildNode(orb)
        return n
    }

    /// Big explosion: flash, fireball, smoke, ground shockwave, debris. No full-screen whiteout.
    static func explosion(at p: SIMD3<Float>, color: UIColor, in parent: SCNNode) {
        // 1. Light: a hot burst that lights fighters and ground, flickering like fire as it dies.
        FXLight.flash(in: parent, at: p + SIMD3(0, 0.3, 0), color: FXLight.hot(color), intensity: 2200, range: 8,
                      duration: 0.65, attack: 0.03, flicker: 0.3)

        // 2. White-hot core: tiny and very short (over-exposed, so the bloom does the glowing).
        let flash = billboard(Toon.glowImage, color: UIColor(hex: 0xFFF1D0), size: 0.75, intensity: 1.8)
        flash.runAction(.group([.scale(to: 1.4, duration: 0.06), .fadeOut(duration: 0.07)]))
        spawn(flash, at: p, in: parent, life: 0.12)

        // 3. Fireball: turbulent fire flipbook, boiling outward and rising while it cools.
        let fire = SCNParticleSystem()
        FXTex.useFlipbook(fire, FXTex.fire, life: 0.75)
        fire.birthRate = 420
        fire.emissionDuration = 0.07
        fire.loops = false
        fire.particleLifeSpan = 0.75
        fire.particleLifeSpanVariation = 0.25
        fire.particleVelocity = 4.2
        fire.particleVelocityVariation = 2.5
        fire.spreadingAngle = 180
        fire.emitterShape = SCNSphere(radius: 0.35)
        fire.birthLocation = .volume
        fire.particleSize = 0.6
        fire.particleSizeVariation = 0.25
        fire.particleAngleVariation = 180
        fire.particleAngularVelocityVariation = 120
        fire.dampingFactor = 3.2
        fire.acceleration = SCNVector3(0, 2.6, 0)                 // hot gas rises
        fire.blendMode = .additive
        fire.isLightingEnabled = false
        fire.particleIntensity = 1.5
        fire.propertyControllers = [
            .color: colorRamp([UIColor(hex: 0xFFF0C8), UIColor(hex: 0xFFC070), color, color.darker(0.5), UIColor(white: 0.05, alpha: 1)],
                              [0, 0.12, 0.35, 0.7, 1]),
            .size: ramp([0.5, 1.4, 1.9], [0, 0.4, 1]),
            .opacity: ramp([0.85, 0.7, 0], [0, 0.5, 1]),
        ]
        emitter(fire, at: p, in: parent, life: 1.4)

        // 4. Smoke: lit (the burst and the scene light it), dark, rolling upward and lingering.
        let smk = SCNParticleSystem()
        FXTex.useFlipbook(smk, FXTex.smoke, life: 2.4)
        smk.birthRate = 140
        smk.emissionDuration = 0.18
        smk.loops = false
        smk.particleLifeSpan = 2.4
        smk.particleLifeSpanVariation = 0.6
        smk.particleVelocity = 1.8
        smk.particleVelocityVariation = 1.2
        smk.spreadingAngle = 70
        smk.emittingDirection = SCNVector3(0, 1, 0)
        smk.emitterShape = SCNSphere(radius: 0.5)
        smk.birthLocation = .volume
        smk.particleSize = 1.3
        smk.particleSizeVariation = 0.5
        smk.particleAngleVariation = 180
        smk.particleAngularVelocityVariation = 25
        smk.dampingFactor = 1.2
        smk.acceleration = SCNVector3(0, 0.7, 0)
        smk.blendMode = .alpha
        smk.isLightingEnabled = true
        smk.particleColor = UIColor(white: 0.2, alpha: 1)
        smk.propertyControllers = [.opacity: ramp([0, 0.7, 0.45, 0], [0, 0.12, 0.5, 1]), .size: ramp([0.7, 1.8, 2.8], [0, 0.4, 1])]
        emitter(smk, at: p + SIMD3(0, 0.2, 0), in: parent, life: 3.2)

        // 5. Shock ring hugging the ground (fast, thin).
        let shock = SCNNode(geometry: SCNPlane(width: 2, height: 2))
        let sm = SCNMaterial()
        sm.diffuse.contents = ring
        sm.multiply.contents = color.lighter(0.3)
        sm.emission.contents = ring
        sm.emission.intensity = 1.6
        sm.lightingModel = .constant
        sm.blendMode = .add
        sm.writesToDepthBuffer = false
        sm.isDoubleSided = true
        shock.geometry?.materials = [sm]
        shock.simdEulerAngles = SIMD3(-.pi / 2, 0, 0)
        shock.runAction(.group([.scale(to: 6, duration: 0.3), .fadeOut(duration: 0.3)]))
        spawn(shock, at: SIMD3(p.x, 0.06, p.z), in: parent, life: 0.4)

        // 6. Sparks and embers under gravity, rock debris, ground dust and a scorch mark left behind.
        emitter(sparks(color, count: 40, speed: 13, size: 0.08, life: 0.55), at: p, in: parent, life: 1.2)
        let embers = sparks(UIColor(hex: 0xFFB35A), count: 22, speed: 5, size: 0.05, life: 1.3)
        embers.acceleration = SCNVector3(0, -2.5, 0)
        embers.stretchFactor = 0
        emitter(embers, at: p, in: parent, life: 2)
        FXDebris.rocks(at: SIMD3(p.x, 0.1, p.z), count: 10, speed: 5.5, color: UIColor(white: 0.32, alpha: 1), in: parent)
        dust(at: SIMD3(p.x, 0.1, p.z), scale: 2.2, in: parent)
        FXDebris.scorch(at: p, size: 2.6, in: parent)
    }

    /// Small lit smoke puff (heavy hits, landings).
    static func smokePuff(at p: SIMD3<Float>, size: CGFloat, in parent: SCNNode) {
        let d = SCNParticleSystem()
        FXTex.useFlipbook(d, FXTex.smoke, life: 0.9)
        d.birthRate = 160
        d.emissionDuration = 0.05
        d.loops = false
        d.particleLifeSpan = 0.9
        d.particleVelocity = 1.2
        d.particleVelocityVariation = 0.8
        d.spreadingAngle = 180
        d.particleSize = size
        d.particleAngleVariation = 180
        d.dampingFactor = 2.5
        d.acceleration = SCNVector3(0, 0.5, 0)
        d.blendMode = .alpha
        d.isLightingEnabled = false
        d.particleColor = UIColor(white: 0.62, alpha: 1)
        d.propertyControllers = [.opacity: ramp([0, 0.45, 0], [0, 0.15, 1]), .size: ramp([0.6, 1.8])]
        emitter(d, at: p, in: parent, life: 1.3)
    }

    /// Crescent smear texture for swing arcs (white, fading toward the tail).
    static let crescent: UIImage = UIGraphicsImageRenderer(size: CGSize(width: 256, height: 256)).image { ctx in
        let c = ctx.cgContext
        c.setLineCap(.round)
        for i in 0..<24 {
            let t = CGFloat(i) / 24
            c.setStrokeColor(UIColor(white: 1, alpha: 0.9 * (1 - t)).cgColor)
            c.setLineWidth(26 * (1 - t) + 2)
            let a0 = -CGFloat.pi * 0.15 - t * 0.9, a1 = a0 - 0.08
            c.addArc(center: CGPoint(x: 128, y: 128), radius: 100, startAngle: a1, endAngle: a0, clockwise: false)
            c.strokePath()
        }
    }

    /// Swing smear: a crescent arc flashed in front of the striker on the impact frame (punch / kick trail).
    static func swingArc(at p: SIMD3<Float>, forward: SIMD3<Float>, color: UIColor, size: Float, roll: Float, in parent: SCNNode) {
        let plane = SCNPlane(width: CGFloat(size), height: CGFloat(size))
        let m = SCNMaterial()
        m.diffuse.contents = crescent
        m.multiply.contents = color.lighter(0.5)
        m.emission.contents = crescent
        m.emission.intensity = 2
        m.lightingModel = .constant
        m.blendMode = .add
        m.writesToDepthBuffer = false
        m.isDoubleSided = true
        plane.materials = [m]
        let n = SCNNode(geometry: plane)
        var f = forward
        f.y = 0
        f = simd_length(f) > 1e-3 ? simd_normalize(f) : SIMD3(0, 0, 1)
        // Plane faces sideways (perpendicular to the strike) so the arc sweeps across the strike direction.
        n.simdOrientation = simd_quatf(from: SIMD3(0, 0, 1), to: simd_normalize(SIMD3(f.z, 0, -f.x))) * simd_quatf(angle: roll, axis: SIMD3(0, 0, 1))
        n.runAction(.group([.scale(to: 1.25, duration: 0.14), .fadeOut(duration: 0.14)]))
        spawn(n, at: p, in: parent, life: 0.16)
    }

    /// Power-up: vertical light pillar + rising sparks around a fighter.
    static func pillar(at base: SIMD3<Float>, color: UIColor, in parent: SCNNode) {
        FXLight.flash(in: parent, at: base + SIMD3(0, 1.4, 0), color: FXLight.hot(color), intensity: 1600, range: 6, duration: 0.5)
        let cyl = SCNNode(geometry: SCNCylinder(radius: 0.55, height: 3.2))
        let m = beamMaterial(color.lighter(0.3), intensity: 1.6)
        m.shaderModifiers = [.fragment: """
        float f = abs(dot(normalize(_surface.normal), normalize(_surface.view)));
        _output.color.rgb *= pow(1.0 - f, 1.8);
        """]
        cyl.geometry?.materials = [m]
        cyl.simdScale = SIMD3(0.4, 0.05, 0.4)
        cyl.runAction(.sequence([.group([.customAction(duration: 0.18) { n, e in
            let x = Float(e / 0.18)
            n.simdScale = SIMD3(0.4 + 0.7 * x, max(0.05, x), 0.4 + 0.7 * x)
        }]), .wait(duration: 0.25), .group([.fadeOut(duration: 0.3), .scale(to: 1.4, duration: 0.3)])]))
        spawn(cyl, at: base + SIMD3(0, 1.6, 0), in: parent, life: 0.8)
        let up = sparks(color.lighter(0.4), count: 40, speed: 6, size: 0.08, life: 0.5)
        up.emittingDirection = SCNVector3(0, 1, 0)
        up.spreadingAngle = 25
        emitter(up, at: base + SIMD3(0, 0.2, 0), in: parent)
    }

    /// Forward dash: white cone shock wave behind the feet plus a short trail.
    static func dashBurst(at base: SIMD3<Float>, forward: SIMD3<Float>, color: UIColor, in parent: SCNNode) {
        var back = -forward
        back.y = 0
        back = simd_length(back) > 1e-3 ? simd_normalize(back) : SIMD3(0, 0, -1)
        let cone = SCNNode(geometry: SCNCone(topRadius: 0.05, bottomRadius: 0.45, height: 0.9))
        cone.geometry?.materials = [Toon.energy(UIColor.white, alpha: 0.55)]
        // Cone axis is +Y: point it backwards (wide end trailing).
        cone.simdOrientation = simd_quatf(from: SIMD3(0, 1, 0), to: back)
        cone.simdPosition = base + SIMD3(0, 0.35, 0) + back * 0.5
        parent.addChildNode(cone)
        cone.runAction(.sequence([.group([.scale(to: 1.6, duration: 0.25), .fadeOut(duration: 0.25)]), .removeFromParentNode()]))
        let trail = sparks(color.lighter(0.5), count: 18, speed: 5, size: 0.06, life: 0.3)
        trail.emittingDirection = SCNVector3(back.x, 0.15, back.z)
        trail.spreadingAngle = 20
        emitter(trail, at: base + SIMD3(0, 0.5, 0), in: parent)
        dust(at: base + SIMD3(0, 0.1, 0), scale: 0.6, in: parent)
    }

    /// Ground dust puff (dashes, knockdowns, landings).
    static func dust(at p: SIMD3<Float>, scale: CGFloat = 1, in parent: SCNNode) {
        let d = SCNParticleSystem()
        FXTex.useFlipbook(d, FXTex.smoke, life: 0.7)
        d.birthRate = 260 * scale
        d.emissionDuration = 0.06
        d.loops = false
        d.particleLifeSpan = 0.7
        d.particleVelocity = 2.2 * scale
        d.particleVelocityVariation = 1
        d.emittingDirection = SCNVector3(0, 1, 0)
        d.spreadingAngle = 85
        d.particleSize = 0.45 * scale
        d.particleAngleVariation = 180
        d.dampingFactor = 3
        d.blendMode = .alpha
        d.isLightingEnabled = false                                  // light dust (lit dust went black in shadow)
        d.particleColor = UIColor(white: 0.82, alpha: 1)
        d.propertyControllers = [.opacity: ramp([0, 0.55, 0], [0, 0.15, 1]), .size: ramp([0.6, 1.8])]
        emitter(d, at: p, in: parent)
    }

    /// Teleport: vertical light streak + ripple ring + sparks.
    static func vanish(at base: SIMD3<Float>, height: Float, color: UIColor, in parent: SCNNode) {
        let plane = SCNPlane(width: 0.5, height: CGFloat(height * 1.4))
        let m = SCNMaterial()
        m.diffuse.contents = streak
        m.multiply.contents = color.lighter(0.4)
        m.emission.contents = streak
        m.emission.intensity = 3
        m.lightingModel = .constant
        m.blendMode = .add
        m.writesToDepthBuffer = false
        m.isDoubleSided = true
        plane.materials = [m]
        let s = SCNNode(geometry: plane)
        let bb = SCNBillboardConstraint()
        bb.freeAxes = .Y
        s.constraints = [bb]
        s.runAction(.group([.scaleX(to: 0.05, duration: 0.22), .fadeOut(duration: 0.22)]))
        spawn(s, at: base + SIMD3(0, height * 0.55, 0), in: parent, life: 0.3)

        emitter(sparks(color, count: 14, speed: 4, size: 0.07, life: 0.25), at: base + SIMD3(0, height * 0.5, 0), in: parent)
    }
}

extension SCNNode {
    func scaleX(_ x: Float) { simdScale = SIMD3(x, simdScale.y, simdScale.z) }
}

extension SCNAction {
    static func scaleX(to x: CGFloat, duration: TimeInterval) -> SCNAction {
        SCNAction.customAction(duration: duration) { node, t in
            let k = Float(duration > 0 ? t / CGFloat(duration) : 1)
            node.simdScale = SIMD3(1 + (Float(x) - 1) * k, node.simdScale.y, node.simdScale.z)
        }
    }
}

extension SCNNode {
    /// Adds a particle system only when particle effects are enabled.
    @MainActor
    func addFXParticles(_ ps: SCNParticleSystem) {
        if VFX.particlesEnabled { addParticleSystem(ps) }
    }
}
