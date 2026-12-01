import SceneKit
import UIKit
import simd
import BattleCore

/// Element hit signatures: every fighter's blows land with her element's own effect on top of the shared impact
/// spark — fire bursts into flame tongues and rising embers, thunder cracks into jagged forked bolts, void implodes
/// into a dark ring, wind cuts crescent slashes, ice shatters into spinning shards, light scatters twinkling stars.
/// All shapes and textures are drawn procedurally here; each comes with a matching synthesized sound layer
/// (`SFX.elFire` …).
@MainActor
enum ElementFX {
    static func sound(_ e: BattleCore.Element) -> SFX {
        switch e {
        case .red: return .elFire
        case .yel: return .elThunder
        case .pur: return .elVoid
        case .grn: return .elWind
        case .blu: return .elIce
        case .lgt: return .elStar
        }
    }

    static func color(_ e: BattleCore.Element) -> UIColor {
        switch e {
        case .red: return UIColor(hex: 0xFF6A1F)
        case .yel: return UIColor(hex: 0xFFE45C)
        case .pur: return UIColor(hex: 0xB04DFF)
        case .grn: return UIColor(hex: 0x5CFFB0)
        case .blu: return UIColor(hex: 0x8FE6FF)
        case .lgt: return UIColor(hex: 0xFFF4C2)
        }
    }

    /// Element layer for one hit at `p`, blown along `dir`. `k` is the camera-distance scale.
    static func hit(_ e: BattleCore.Element, at p: SIMD3<Float>, dir: SIMD3<Float>, heavy: Bool, in parent: SCNNode, scale k: CGFloat) {
        let c = color(e)
        switch e {
        case .red: fire(at: p, dir: dir, heavy: heavy, color: c, in: parent, k: k)
        case .yel: thunder(at: p, heavy: heavy, color: c, in: parent, k: k)
        case .pur: void(at: p, heavy: heavy, color: c, in: parent, k: k)
        case .grn: wind(at: p, dir: dir, heavy: heavy, color: c, in: parent, k: k)
        case .blu: ice(at: p, dir: dir, heavy: heavy, color: c, in: parent, k: k)
        case .lgt: star(at: p, heavy: heavy, color: c, in: parent, k: k)
        }
    }

    // MARK: - Textures

    private static func image(_ size: CGFloat, _ draw: (CGContext, CGFloat) -> Void) -> UIImage {
        UIGraphicsImageRenderer(size: CGSize(width: size, height: size)).image { ctx in draw(ctx.cgContext, size) }
    }

    /// Thin crescent blade with a bright leading edge.
    static let crescent: UIImage = image(256) { c, s in
        let outer = UIBezierPath(arcCenter: CGPoint(x: s / 2, y: s / 2), radius: s * 0.46, startAngle: .pi * 1.05,
                                 endAngle: .pi * 1.95, clockwise: true)
        outer.addArc(withCenter: CGPoint(x: s / 2, y: s * 0.58), radius: s * 0.40, startAngle: .pi * 1.92,
                     endAngle: .pi * 1.08, clockwise: false)
        outer.close()
        c.saveGState()
        c.addPath(outer.cgPath)
        c.clip()
        let g = CGGradient(colorsSpace: CGColorSpaceCreateDeviceRGB(),
                           colors: [UIColor.white.withAlphaComponent(0.1).cgColor, UIColor.white.cgColor,
                                    UIColor.white.withAlphaComponent(0.1).cgColor] as CFArray, locations: [0, 0.5, 1])!
        c.drawLinearGradient(g, start: CGPoint(x: 0, y: 0), end: CGPoint(x: s, y: 0), options: [])
        c.restoreGState()
    }

    /// Four-point twinkle star with a soft halo.
    static let twinkle: UIImage = image(128) { c, s in
        let m = s / 2
        let halo = CGGradient(colorsSpace: CGColorSpaceCreateDeviceRGB(),
                              colors: [UIColor.white.withAlphaComponent(0.6).cgColor, UIColor.clear.cgColor] as CFArray,
                              locations: [0, 1])!
        c.drawRadialGradient(halo, startCenter: CGPoint(x: m, y: m), startRadius: 0, endCenter: CGPoint(x: m, y: m),
                             endRadius: s * 0.22, options: [])
        let p = UIBezierPath()
        for i in 0..<8 {
            let a = CGFloat(i) / 8 * 2 * .pi - .pi / 2
            let r = i % 2 == 0 ? s * 0.48 : s * 0.07
            let pt = CGPoint(x: m + cos(a) * r, y: m + sin(a) * r)
            if i == 0 { p.move(to: pt) } else { p.addLine(to: pt) }
        }
        p.close()
        c.setFillColor(UIColor.white.cgColor)
        c.addPath(p.cgPath)
        c.fillPath()
    }

    /// Hollow ring with a dark inner edge (void implosion).
    static let voidRing: UIImage = image(256) { c, s in
        let m = CGPoint(x: s / 2, y: s / 2)
        let g = CGGradient(colorsSpace: CGColorSpaceCreateDeviceRGB(),
                           colors: [UIColor.clear.cgColor, UIColor.clear.cgColor, UIColor.white.cgColor,
                                    UIColor.white.withAlphaComponent(0.3).cgColor, UIColor.clear.cgColor] as CFArray,
                           locations: [0, 0.62, 0.78, 0.86, 1])!
        c.drawRadialGradient(g, startCenter: m, startRadius: 0, endCenter: m, endRadius: s / 2, options: [])
    }

    private static func emissive(_ color: UIColor, alpha: CGFloat = 1) -> SCNMaterial {
        let m = SCNMaterial()
        m.diffuse.contents = UIColor.black
        m.emission.contents = color
        m.emission.intensity = 1.6
        m.lightingModel = .constant
        m.blendMode = .add
        m.transparency = alpha
        m.writesToDepthBuffer = false
        m.isDoubleSided = true
        return m
    }

    // MARK: - Fire: flame tongues licking out along the blow + embers floating up

    private static func fire(at p: SIMD3<Float>, dir: SIMD3<Float>, heavy: Bool, color: UIColor, in parent: SCNNode, k: CGFloat) {
        let tongues = heavy ? 5 : 3
        for i in 0..<tongues {
            let f = VFX.billboard(VFX.flame, color: i == 0 ? color.lighter(0.4) : color, size: (heavy ? 0.5 : 0.34) * k, intensity: 1.5)
            let jitter = SIMD3<Float>(Float.random(in: -0.12...0.12), Float.random(in: 0...0.12), Float.random(in: -0.12...0.12))
            let travel = (dir * Float.random(in: 0.25...0.5) + SIMD3(0, Float.random(in: 0.2...0.45), 0)) * Float(k)
            f.scale = SCNVector3(0.5, 0.5, 0.5)
            f.runAction(.group([.move(by: SCNVector3(travel.x, travel.y, travel.z), duration: 0.32),
                                .scale(to: 1.25, duration: 0.18),
                                .sequence([.wait(duration: 0.12), .fadeOut(duration: 0.2)])]))
            VFX.spawn(f, at: p + jitter * Float(k), in: parent, life: 0.36)
        }
        let embers = SCNParticleSystem()
        embers.particleImage = Toon.sparkImage
        embers.birthRate = heavy ? 260 : 140
        embers.emissionDuration = 0.06
        embers.loops = false
        embers.particleLifeSpan = 0.6
        embers.particleLifeSpanVariation = 0.25
        embers.particleVelocity = 2.6
        embers.particleVelocityVariation = 1.6
        embers.spreadingAngle = 70
        embers.emittingDirection = SCNVector3(0, 1, 0)
        embers.acceleration = SCNVector3(0, 2.2, 0)
        embers.particleSize = 0.035 * k
        embers.particleSizeVariation = 0.015 * k
        embers.blendMode = .additive
        embers.isLightingEnabled = false
        embers.dampingFactor = 1.2
        embers.particleIntensity = 2
        embers.propertyControllers = [
            .color: VFX.colorRamp([UIColor(hex: 0xFFF1B0), color, color.darker(0.5)], [0, 0.4, 1]),
            .opacity: VFX.ramp([1, 1, 0], [0, 0.5, 1]),
        ]
        VFX.emitter(embers, at: p, in: parent, life: 1.0)
    }

    // MARK: - Thunder: forked lightning bolts that flicker for a few frames

    private static func bolt(from a: SIMD3<Float>, to b: SIMD3<Float>, width: CGFloat, material: SCNMaterial) -> SCNNode {
        let n = SCNNode()
        var pts = [a]
        let segs = 6
        let d = b - a
        let side = simd_normalize(simd_cross(d, SIMD3(0.3, 1, 0.2)))
        let up = simd_normalize(simd_cross(d, side))
        for i in 1..<segs {
            let t = Float(i) / Float(segs)
            let off = simd_length(d) * 0.18
            pts.append(a + d * t + side * Float.random(in: -off...off) + up * Float.random(in: -off...off))
        }
        pts.append(b)
        for i in 0..<(pts.count - 1) {
            let p0 = pts[i], p1 = pts[i + 1]
            let len = simd_length(p1 - p0)
            let cyl = SCNCylinder(radius: width * CGFloat(1 - Float(i) / Float(pts.count) * 0.6), height: CGFloat(len))
            cyl.radialSegmentCount = 4
            cyl.materials = [material]
            let s = SCNNode(geometry: cyl)
            s.simdPosition = (p0 + p1) / 2
            s.simdOrientation = simd_quatf(from: SIMD3(0, 1, 0), to: simd_normalize(p1 - p0))
            n.addChildNode(s)
        }
        return n
    }

    private static func thunder(at p: SIMD3<Float>, heavy: Bool, color: UIColor, in parent: SCNNode, k: CGFloat) {
        let mat = emissive(color.lighter(0.5))
        mat.emission.intensity = 2.4
        let n = SCNNode()
        let count = heavy ? 5 : 3
        let reach = Float(heavy ? 0.9 : 0.6) * Float(k)
        for _ in 0..<count {
            var d = SIMD3<Float>(Float.random(in: -1...1), Float.random(in: -0.6...1), Float.random(in: -1...1))
            d = simd_normalize(d) * reach * Float.random(in: 0.7...1.1)
            n.addChildNode(bolt(from: .zero, to: d, width: 0.014 * k, material: mat))
            if heavy {
                let mid = d * 0.5
                let fork = mid + simd_normalize(SIMD3(Float.random(in: -1...1), Float.random(in: -1...1), Float.random(in: -1...1))) * reach * 0.4
                n.addChildNode(bolt(from: mid, to: fork, width: 0.009 * k, material: mat))
            }
        }
        // Flicker: on, off, on (re-rolled shape), out.
        n.runAction(.sequence([.wait(duration: 0.04), .hide(), .wait(duration: 0.025), .unhide(),
                               .rotateBy(x: 0, y: CGFloat.random(in: 0.6...1.4), z: 0, duration: 0),
                               .wait(duration: 0.05), .fadeOut(duration: 0.06)]))
        VFX.spawn(n, at: p, in: parent, life: 0.2)
        let glow = VFX.billboard(Toon.glowImage, color: color, size: (heavy ? 0.9 : 0.6) * k, intensity: 1.4)
        glow.runAction(.sequence([.wait(duration: 0.03), .fadeOut(duration: 0.1)]))
        VFX.spawn(glow, at: p, in: parent, life: 0.15)
    }

    // MARK: - Void: a dark ring that implodes onto the hit point, then a violet pulse

    private static func void(at p: SIMD3<Float>, heavy: Bool, color: UIColor, in parent: SCNNode, k: CGFloat) {
        let ring = VFX.billboard(voidRing, color: color, size: (heavy ? 1.6 : 1.1) * k, intensity: 1.3)
        ring.runAction(.group([.scale(to: 0.15, duration: 0.16), .sequence([.wait(duration: 0.1), .fadeOut(duration: 0.08)])]))
        VFX.spawn(ring, at: p, in: parent, life: 0.2)
        // Dark core: an alpha-blended black disc swallows the light for an instant.
        let core = VFX.billboard(Toon.glowImage, color: UIColor(white: 0, alpha: 0.85), size: (heavy ? 0.6 : 0.4) * k,
                                 additive: false, intensity: 0)
        core.scale = SCNVector3(0.3, 0.3, 0.3)
        core.runAction(.sequence([.scale(to: 1, duration: 0.1), .group([.scale(to: 1.6, duration: 0.12), .fadeOut(duration: 0.12)])]))
        VFX.spawn(core, at: p, in: parent, life: 0.25)
        let pulse = VFX.billboard(VFX.ring, color: color.lighter(0.2), size: 0.3 * k, intensity: 1.4)
        pulse.opacity = 0
        pulse.runAction(.sequence([.wait(duration: 0.14), .fadeIn(duration: 0.01),
                                   .group([.scale(to: heavy ? 5 : 3.5, duration: 0.18), .fadeOut(duration: 0.18)])]))
        VFX.spawn(pulse, at: p, in: parent, life: 0.36)
    }

    // MARK: - Wind: crescent slashes cutting across the hit

    private static func wind(at p: SIMD3<Float>, dir: SIMD3<Float>, heavy: Bool, color: UIColor, in parent: SCNNode, k: CGFloat) {
        let count = heavy ? 3 : 2
        for i in 0..<count {
            let plane = SCNPlane(width: (heavy ? 1.1 : 0.8) * k, height: (heavy ? 1.1 : 0.8) * k)
            let m = SCNMaterial()
            m.diffuse.contents = crescent
            m.multiply.contents = i == 0 ? UIColor.white : color
            m.emission.contents = crescent
            m.emission.intensity = 1.4
            m.lightingModel = .constant
            m.blendMode = .add
            m.writesToDepthBuffer = false
            m.isDoubleSided = true
            plane.materials = [m]
            let n = SCNNode(geometry: plane)
            n.constraints = [SCNBillboardConstraint()]
            let holder = SCNNode()
            holder.addChildNode(n)
            n.eulerAngles.z = Float.random(in: -1.2...1.2) + Float(i) * 0.9
            n.scale = SCNVector3(0.6, 0.6, 0.6)
            n.opacity = 0
            let delay = Double(i) * 0.035
            n.runAction(.sequence([.wait(duration: delay), .fadeIn(duration: 0.01),
                                   .group([.scale(to: 1.25, duration: 0.14),
                                           .rotateBy(x: 0, y: 0, z: CGFloat.random(in: 0.5...0.9) * (i % 2 == 0 ? 1 : -1), duration: 0.14),
                                           .sequence([.wait(duration: 0.06), .fadeOut(duration: 0.1)])])]))
            let t = dir * 0.25 * Float(k)
            holder.runAction(.move(by: SCNVector3(t.x, t.y, t.z), duration: 0.2))
            VFX.spawn(holder, at: p, in: parent, life: 0.3)
        }
    }

    // MARK: - Ice: crystal shards burst out spinning and fall, plus a frost ring

    private static let shardGeo: SCNGeometry = {
        let g = SCNPyramid(width: 0.05, height: 0.16, length: 0.05)
        return g
    }()

    private static func ice(at p: SIMD3<Float>, dir: SIMD3<Float>, heavy: Bool, color: UIColor, in parent: SCNNode, k: CGFloat) {
        let mat = emissive(color, alpha: 0.9)
        mat.emission.intensity = 1.3
        let geo = shardGeo.copy() as? SCNGeometry ?? shardGeo
        geo.materials = [mat]
        let count = heavy ? 10 : 6
        for _ in 0..<count {
            let n = SCNNode(geometry: geo)
            let sz = Float(k) * Float.random(in: 0.7...1.4) * (heavy ? 1.2 : 1)
            n.simdScale = SIMD3(repeating: sz)
            n.simdEulerAngles = SIMD3(Float.random(in: 0...6), Float.random(in: 0...6), Float.random(in: 0...6))
            var v = simd_normalize(dir + SIMD3(Float.random(in: -0.9...0.9), Float.random(in: -0.3...0.9), Float.random(in: -0.9...0.9)))
            v *= Float.random(in: 0.35...0.7) * Float(k)
            let fall = SCNAction.move(by: SCNVector3(v.x, v.y, v.z), duration: 0.22)
            fall.timingMode = .easeOut
            let drop = SCNAction.move(by: SCNVector3(0, -0.35 * Float(k), 0), duration: 0.2)
            drop.timingMode = .easeIn
            n.runAction(.group([.sequence([fall, drop]),
                                .rotateBy(x: CGFloat.random(in: -8...8), y: CGFloat.random(in: -8...8), z: 0, duration: 0.42),
                                .sequence([.wait(duration: 0.26), .fadeOut(duration: 0.16)])]))
            VFX.spawn(n, at: p, in: parent, life: 0.45)
        }
        let frost = VFX.billboard(VFX.ring, color: color.lighter(0.4), size: 0.4 * k, intensity: 1.2)
        frost.runAction(.group([.scale(to: heavy ? 3.2 : 2.3, duration: 0.16), .fadeOut(duration: 0.16)]))
        VFX.spawn(frost, at: p, in: parent, life: 0.2)
    }

    // MARK: - Light: a cross flare and twinkling stars scattering out

    private static func star(at p: SIMD3<Float>, heavy: Bool, color: UIColor, in parent: SCNNode, k: CGFloat) {
        let flare = VFX.billboard(twinkle, color: .white, size: (heavy ? 1.2 : 0.8) * k, intensity: 1.6)
        flare.scale = SCNVector3(0.4, 0.4, 0.4)
        flare.runAction(.group([.scale(to: 1.1, duration: 0.08), .rotateBy(x: 0, y: 0, z: 0.5, duration: 0.2),
                                .sequence([.wait(duration: 0.08), .fadeOut(duration: 0.12)])]))
        VFX.spawn(flare, at: p, in: parent, life: 0.22)
        let s = SCNParticleSystem()
        s.particleImage = twinkle
        s.birthRate = heavy ? 220 : 120
        s.emissionDuration = 0.05
        s.loops = false
        s.particleLifeSpan = 0.45
        s.particleLifeSpanVariation = 0.15
        s.particleVelocity = 3.2
        s.particleVelocityVariation = 1.5
        s.spreadingAngle = 180
        s.particleSize = 0.07 * k
        s.particleSizeVariation = 0.03 * k
        s.particleAngularVelocity = 360
        s.particleAngularVelocityVariation = 200
        s.dampingFactor = 3
        s.blendMode = .additive
        s.isLightingEnabled = false
        s.particleIntensity = 2
        s.propertyControllers = [
            .color: VFX.colorRamp([.white, color, UIColor(hex: 0xFFD36B)], [0, 0.5, 1]),
            .opacity: VFX.ramp([1, 0.3, 1, 0.4, 1, 0], [0, 0.2, 0.4, 0.6, 0.8, 1]),
        ]
        VFX.emitter(s, at: p, in: parent, life: 0.8)
    }
}
