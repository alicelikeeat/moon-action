import SceneKit
import UIKit

/// Teleport (瞬移) effects. A teleport has three beats (game time, scaled together for fast rushes):
///  1. departure (`outTime`): the body pinches into a line and flashes out; a glowing silhouette is left behind,
///     stretching upward as it fades, with an imploding ring, inward-rushing sparks and a closing slit of light;
///  2. transit (`gapTime`): nothing on screen but a thin energy trail flashing along the path;
///  3. arrival (`inTime`): a slit of light opens, the body springs out of it (line → overshoot → settle) with a
///     flash, a ground shock ring, a radial spark burst and a small camera kick.
/// The body motion lives in `FighterModel.teleportOut / teleportIn`; `CoreBattleScreen.teleport` sequences it.
@MainActor
enum Teleport {
    static let outTime = 0.07
    static let gapTime = 0.04
    static let inTime = 0.09
    /// From departure start until the arrival begins.
    static var leadTime: Double { outTime + gapTime }

    // MARK: Departure

    static func departFX(_ m: FighterModel, color: UIColor, in fx: SCNNode) {
        let base = m.root.simdWorldPosition
        let h = 2.1 * m.def.look.height
        let chest = base + SIMD3(0, h * 0.55, 0)

        // Silhouette left behind: stretches upward and thins as it fades.
        let sil = m.silhouette(color: color)
        fx.addChildNode(sil)
        let s0 = sil.simdScale
        sil.runAction(.sequence([
            .group([
                .customAction(duration: 0.22) { n, e in
                    let x = Float(e / 0.22)
                    n.simdScale = SIMD3(s0.x * (1 - 0.65 * x), s0.y * (1 + 0.55 * x), s0.z * (1 - 0.65 * x))
                },
                .fadeOut(duration: 0.22),
            ]),
            .removeFromParentNode(),
        ]))

        // Imploding ring around the chest + sparks rushing inward.
        ring(at: chest, radius: 0.85, pipe: 0.03, color: color, from: 1, to: 0.05, duration: 0.12, tilt: 0.3, in: fx)
        let conv = VFX.chargeIn(color: color, radius: 0.9)
        conv.simdPosition = chest
        fx.addChildNode(conv)
        conv.runAction(.sequence([.wait(duration: 0.12), .fadeOut(duration: 0.06), .removeFromParentNode()]))

        // Slit of light closing on the spot.
        slit(at: base, height: h, color: color, opening: false, in: fx)
        Sound.play(.dodge, pitch: 1.55)
    }

    // MARK: Transit

    /// Thin energy trail from the old chest position to the new one (flashes and thins out in ~0.14 s).
    static func trail(from a: SIMD3<Float>, to b: SIMD3<Float>, color: UIColor, in fx: SCNNode) {
        let d = b - a
        let len = simd_length(d)
        guard len > 0.05 else { return }
        let dir = d / len
        let orient = simd_quatf(from: SIMD3(0, 1, 0), to: dir)

        let core = SCNNode(geometry: SCNCylinder(radius: 0.05, height: CGFloat(len)))
        core.geometry?.materials = [Toon.energy(color.lighter(0.5), alpha: 0.95)]
        core.simdPosition = (a + b) / 2
        core.simdOrientation = orient
        fx.addChildNode(core)
        core.runAction(.sequence([
            .group([
                .customAction(duration: 0.14) { n, e in
                    let w = 1 - Float(e / 0.14)
                    n.simdScale = SIMD3(w, 1, w)
                },
                .fadeOut(duration: 0.14),
            ]),
            .removeFromParentNode(),
        ]))

        let glow = SCNNode(geometry: SCNCylinder(radius: 0.16, height: CGFloat(len)))
        glow.geometry?.materials = [Toon.energy(color, alpha: 0.35)]
        glow.simdPosition = core.simdPosition
        glow.simdOrientation = orient
        fx.addChildNode(glow)
        glow.runAction(.sequence([.fadeOut(duration: 0.1), .removeFromParentNode()]))

        // Sparks shed along the whole path.
        let ps = VFX.sparks(color, count: 18, speed: 2.5, size: 0.06, life: 0.28)
        ps.emitterShape = SCNCylinder(radius: 0.06, height: CGFloat(len))
        ps.birthLocation = .volume
        let holder = SCNNode()
        holder.simdPosition = core.simdPosition
        holder.simdOrientation = orient
        holder.addFXParticles(ps)
        fx.addChildNode(holder)
        holder.runAction(.sequence([.wait(duration: 0.7), .removeFromParentNode()]))
    }

    // MARK: Arrival

    static func arriveFX(_ m: FighterModel, color: UIColor, in fx: SCNNode) {
        let base = m.root.simdWorldPosition
        let h = 2.1 * m.def.look.height
        let chest = base + SIMD3(0, h * 0.55, 0)

        slit(at: base, height: h, color: color, opening: true, in: fx)
        FXLight.flash(in: fx, at: chest, color: FXLight.hot(color), intensity: 900, range: 3.5, duration: 0.18)

        // Flash: a bright glow that pops and fades.
        // Kept small and tinted: it accents the arrival without hiding the body.
        let flash = VFX.billboard(Toon.glowImage, color: color.lighter(0.3), size: 1.3, intensity: 1.4)
        flash.simdPosition = chest
        flash.simdScale = SIMD3(repeating: 0.3)
        flash.opacity = 0.8
        fx.addChildNode(flash)
        flash.runAction(.sequence([
            .group([.scale(to: 1.0, duration: 0.1), .fadeOut(duration: 0.1)]),
            .removeFromParentNode(),
        ]))

        // Ground shock ring at the feet and a tighter one around the waist.
        ring(at: base + SIMD3(0, 0.04, 0), radius: 0.3, pipe: 0.025, color: color, from: 1, to: 6, duration: 0.28, tilt: 0, in: fx)
        ring(at: chest, radius: 0.4, pipe: 0.02, color: .white, from: 1, to: 3.2, duration: 0.16, tilt: 0.25, in: fx)

        // Radial spark burst.
        let burst = VFX.sparks(color, count: 26, speed: 6, size: 0.07, life: 0.28)
        let bn = SCNNode()
        bn.simdPosition = chest
        bn.addFXParticles(burst)
        fx.addChildNode(bn)
        bn.runAction(.sequence([.wait(duration: 0.8), .removeFromParentNode()]))

        VFX.dust(at: base + SIMD3(0, 0.1, 0), scale: 0.45, in: fx)
        Sound.play(.zap, pitch: 1.8)
        Sound.play(.whoosh, pitch: 1.6)
    }

    // MARK: Pieces

    /// Vertical slit of light standing at `base` (faces the camera around Y). Opening: flares open then closes;
    /// closing: shrinks to a line and fades.
    private static func slit(at base: SIMD3<Float>, height h: Float, color: UIColor, opening: Bool, in fx: SCNNode) {
        let plane = SCNPlane(width: 0.6, height: CGFloat(h * 1.3))
        let m = SCNMaterial()
        m.diffuse.contents = Toon.glowImage
        m.multiply.contents = color.lighter(0.5)
        m.emission.contents = Toon.glowImage
        m.emission.intensity = 2.5
        m.lightingModel = .constant
        m.blendMode = .add
        m.writesToDepthBuffer = false
        m.isDoubleSided = true
        plane.materials = [m]
        let n = SCNNode(geometry: plane)
        let bb = SCNBillboardConstraint()
        bb.freeAxes = .Y
        n.constraints = [bb]
        n.simdPosition = base + SIMD3(0, h * 0.55, 0)
        fx.addChildNode(n)
        if opening {
            n.simdScale = SIMD3(0.05, 1.1, 1)
            n.runAction(.sequence([
                .customAction(duration: 0.05) { node, e in
                    let x = Float(e / 0.05)
                    node.simdScale = SIMD3(0.05 + 0.95 * x, 1.1 - 0.1 * x, 1)
                },
                .group([
                    .customAction(duration: 0.12) { node, e in
                        let x = Float(e / 0.12)
                        node.simdScale = SIMD3(1 - 0.95 * x, 1 + 0.15 * x, 1)
                    },
                    .fadeOut(duration: 0.12),
                ]),
                .removeFromParentNode(),
            ]))
        } else {
            n.runAction(.sequence([
                .group([
                    .customAction(duration: 0.1) { node, e in
                        let x = Float(e / 0.1)
                        node.simdScale = SIMD3(1 - 0.97 * x, 1 + 0.25 * x, 1)
                    },
                    .fadeOut(duration: 0.1),
                ]),
                .removeFromParentNode(),
            ]))
        }
    }

    private static func ring(at p: SIMD3<Float>, radius: CGFloat, pipe: CGFloat, color: UIColor, from: CGFloat, to: CGFloat,
                             duration: Double, tilt: Float, in fx: SCNNode) {
        let r = SCNNode(geometry: SCNTorus(ringRadius: radius, pipeRadius: pipe))
        r.geometry?.materials = [Toon.energy(color.lighter(0.3), alpha: 0.9)]
        r.simdPosition = p
        r.simdEulerAngles = SIMD3(tilt, 0, 0)
        r.scale = SCNVector3(from, from, from)
        fx.addChildNode(r)
        r.runAction(.sequence([.group([.scale(to: to, duration: duration), .fadeOut(duration: duration)]), .removeFromParentNode()]))
    }
}
