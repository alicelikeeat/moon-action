import SceneKit
import UIKit
import simd

enum Joint: CaseIterable {
    case spine, head, shoulderL, elbowL, shoulderR, elbowR, hipL, kneeL, hipR, kneeR
    /// Upper body above the spine (twist / arch on top of it), wrists (fist snap) and ankles (feet planted / pointed).
    /// Unauthored they default to 0; the animator adds procedural motion on top (see `Animator.secondary`).
    case chest, wristL, wristR, ankleL, ankleR
    /// Neck (carries part of the head's turn / nod) and collarbones (shrug on overhead moves, reach on punches).
    case neck, clavicleL, clavicleR
}

typealias Pose = [Joint: SIMD3<Float>]

/// A fighter modeled procedurally with MeshKit: one smooth skinned body mesh (bone-weighted
/// lofts + ellipsoids), anime face, Bézier hair locks, outfit pieces and an outline hull.
/// Faces +Z. Animated by rotating skeleton joints.
@MainActor
final class FighterModel {
    let def: FighterDef
    let root = SCNNode()      // world placement + yaw (skeleton space)
    let body = SCNNode()      // hover / bob / tilt
    private(set) var joints: [Joint: SCNNode] = [:]
    let hips = SCNNode()
    let fistL = SCNNode()
    let fistR = SCNNode()
    let headTop = SCNNode()
    private let auraNode = SCNNode()
    private let aura: SCNParticleSystem
    private var barrier: SCNNode?
    private var powerGlow: SCNNode?
    private var materials: [SCNMaterial] = []
    private var currentAura = -1
    /// Pulsing glow ring on the ground while powering up.
    private lazy var auraGround: SCNNode = {
        let n = Toon.glowSprite(def.look.aura, size: 2.0)
        n.constraints = nil
        n.simdEulerAngles = SIMD3(-.pi / 2, 0, 0)
        n.simdPosition = SIMD3(0, 0.03, 0)
        n.opacity = 0
        root.addChildNode(n)
        return n
    }()
    private lazy var sparks: SCNParticleSystem = VFX.chargeSparks(def.look.aura)
    private var rng: UInt64
    private var retarget: Retargeter?
    private var animator: Animator!
    private var importedHolder: SCNNode?
    /// Number of game joints mapped onto an imported skeleton (nil = procedural model).
    private(set) var importedBones: Int?

    private struct Weak { weak var m: FighterModel? }
    private static var live: [Weak] = []

    /// Called once per frame: copies procedural poses onto imported skeletons.
    static func syncImported() {
        live.removeAll { $0.m == nil }
        for w in live { w.m?.syncPose() }
    }

    func syncPose() {
        retarget?.sync(joints: joints, reference: hips)
        // Imported hands: fists while fighting, open for palms / energy moves / victory poses.
        if let r = retarget {
            let target = FighterModel.handOpen(animator?.playing) ? 0.15 : 0.92
            let k = Float(min(1, lastSpringDt * 14))
            fist += (Float(target) - fist) * (lastSpringDt > 0 ? k : 1)
            r.curlFingers(left: fist, right: fist)
        }
        // Imported rigs: physics bones run after the body pose has been copied onto the rig.
        if isImported { updateSprings(lastSpringDt) }
    }

    /// Current fist amount of an imported rig's hands (0 open … 1 fist).
    private var fist: Float = 0.92

    /// Moves done with an open hand: palm strikes, energy shots / beams / charges, power-ups, victory poses.
    static func handOpen(_ clip: String?) -> Bool {
        guard let c = clip?.lowercased() else { return false }
        return ["palm", "shot", "beam", "fire", "charge", "power", "victory", "summon", "taunt", "wave", "flick", "twirl"]
            .contains { c.contains($0) }
    }

    /// Animation time advanced this frame (imported rigs step their springs in `syncPose`).
    private var lastSpringDt: Double = 0

    static let hover: Float = 0.28

    // Bone indices
    private enum B {
        static let hips = 0, spine = 1, head = 2, shL = 3, elL = 4, fsL = 5, shR = 6, elR = 7, fsR = 8, hpL = 9, knL = 10, hpR = 11, knR = 12
        static let chest = 13, wrL = 14, wrR = 15, anL = 16, anR = 17, neck = 18, clL = 19, clR = 20
    }
    // Material slots
    private enum S { static let skin = 0, primary = 1, secondary = 2, accent = 3, hair = 4, white = 5, iris = 6, dark = 7, coat = 8, boots = 9, brow = 10 }

    init(def: FighterDef) {
        self.def = def
        rng = def.id.unicodeScalars.reduce(UInt64(1469598103934665603)) { ($0 ^ UInt64($1.value)) &* 1099511628211 } | 1
        aura = VFX.auraSystem(def.look.aura)
        buildSkeleton()
        if let url = ModelLibrary.url(for: def.id), let node = ModelLibrary.load(url) {
            setupImported(node)
        } else {
            buildMesh()
        }
        root.simdScale = SIMD3(repeating: def.look.height)
        animator = Animator(joints: joints, body: body, rest: SIMD3(0, FighterModel.hover, 0))
        // Guard stance comes from the fighter's move set (see MoveSets.swift).
        animator.base = MoveSets.stance(for: FightStyle.of(def))
        animator.set(animator.base)
        animator.onImpact = { [weak self] _ in self?.impactStretch() }
        FighterModel.all.append(Weak(m: self))
    }

    private func rand(_ lo: Float, _ hi: Float) -> Float {
        rng = rng &* 6364136223846793005 &+ 1442695040888963407
        let u = Float((rng >> 33) & 0xFFFFFF) / Float(0xFFFFFF)
        return lo + (hi - lo) * u
    }

    // MARK: - Skeleton

    private func joint(_ j: Joint?, _ node: SCNNode = SCNNode(), parent: SCNNode, at p: SIMD3<Float>) -> SCNNode {
        node.simdPosition = p
        parent.addChildNode(node)
        if let j { joints[j] = node }
        return node
    }

    private var bones: [SCNNode] = []

    private func buildSkeleton() {
        let b = def.look.bulk
        root.addChildNode(body)
        body.simdPosition = SIMD3(0, FighterModel.hover, 0)
        _ = joint(nil, hips, parent: body, at: SIMD3(0, 0.95, 0))
        let spine = joint(.spine, parent: hips, at: SIMD3(0, 0.07, 0))
        // Chest: a second torso bone 0.3 up the spine, carrying the head and shoulders (twist / arch through the body).
        let chest = joint(.chest, parent: spine, at: SIMD3(0, 0.3, 0))
        let neck = joint(.neck, parent: chest, at: SIMD3(0, 0.32, 0))
        let head = joint(.head, parent: neck, at: SIMD3(0, 0.12, 0.01))
        // Collarbones from the sternum out to each shoulder.
        let clL = joint(.clavicleL, parent: chest, at: SIMD3(0.1 * b, 0.17, 0))
        let clR = joint(.clavicleR, parent: chest, at: SIMD3(-0.1 * b, 0.17, 0))
        let shL = joint(.shoulderL, parent: clL, at: SIMD3(0.17 * b, 0, 0))
        let elL = joint(.elbowL, parent: shL, at: SIMD3(0, -0.3, 0))
        // Wrist 6 cm above the fist centre, the fist hangs off it (snap on punches, cocked on wind-ups).
        let wrL = joint(.wristL, parent: elL, at: SIMD3(0, -0.26, 0.005))
        _ = joint(nil, fistL, parent: wrL, at: SIMD3(0, -0.06, 0.005))
        let shR = joint(.shoulderR, parent: clR, at: SIMD3(-0.17 * b, 0, 0))
        let elR = joint(.elbowR, parent: shR, at: SIMD3(0, -0.3, 0))
        let wrR = joint(.wristR, parent: elR, at: SIMD3(0, -0.26, 0.005))
        _ = joint(nil, fistR, parent: wrR, at: SIMD3(0, -0.06, 0.005))
        let hpL = joint(.hipL, parent: hips, at: SIMD3(0.1 * b, -0.05, 0))
        let knL = joint(.kneeL, parent: hpL, at: SIMD3(0, -0.44, 0))
        // Ankle: the foot pivots here (planted flat on the ground, pointed in kicks and in the air).
        let anL = joint(.ankleL, parent: knL, at: SIMD3(0, -0.4, 0))
        let hpR = joint(.hipR, parent: hips, at: SIMD3(-0.1 * b, -0.05, 0))
        let knR = joint(.kneeR, parent: hpR, at: SIMD3(0, -0.44, 0))
        let anR = joint(.ankleR, parent: knR, at: SIMD3(0, -0.4, 0))
        bones = [hips, spine, head, shL, elL, fistL, shR, elR, fistR, hpL, knL, hpR, knR, chest, wrL, wrR, anL, anR, neck, clL, clR]
        headTop.simdPosition = SIMD3(0, 0.3, 0)
        head.addChildNode(headTop)
        auraNode.simdPosition = SIMD3(0, 0.95, 0)
        auraNode.addParticleSystem(aura)
        auraNode.addParticleSystem(sparks)
        body.addChildNode(auraNode)

        // Ground shadow
        let plane = SCNPlane(width: 0.95, height: 0.95)
        let sm = SCNMaterial()
        sm.diffuse.contents = Toon.glowImage
        sm.multiply.contents = UIColor.black
        sm.lightingModel = .constant
        sm.transparency = 0.5
        sm.writesToDepthBuffer = false
        plane.materials = [sm]
        let shadow = SCNNode(geometry: plane)
        shadow.simdEulerAngles = SIMD3(-.pi / 2, 0, 0)
        shadow.simdPosition = SIMD3(0, 0.01, 0)
        root.addChildNode(shadow)
    }

    private func P(_ n: SCNNode) -> SIMD3<Float> { n.simdConvertPosition(.zero, to: root) }

    // MARK: - Imported model

    private func setupImported(_ container: SCNNode) {
        let opts = ModelLibrary.settings(for: def.id)
        // Measure the model in its own space.
        var lo = SIMD3<Float>(repeating: .greatestFiniteMagnitude)
        var hi = SIMD3<Float>(repeating: -.greatestFiniteMagnitude)
        container.enumerateHierarchy { n, _ in
            guard n.geometry != nil else { return }
            let (a, b) = n.boundingBox
            for x in [a.x, b.x] { for y in [a.y, b.y] { for z in [a.z, b.z] {
                let p = n.simdConvertPosition(SIMD3(Float(x), Float(y), Float(z)), to: container)
                lo = simd_min(lo, p)
                hi = simd_max(hi, p)
            } } }
        }
        let height = max(0.001, hi.y - lo.y)
        let target = Float(opts["height"] ?? 2.15)
        let k = target / height
        let holder = SCNNode()
        holder.simdScale = SIMD3(repeating: k)
        holder.simdEulerAngles = SIMD3(0, Float(opts["yaw"] ?? 0) * .pi / 180, 0)
        let center = (lo + hi) / 2
        container.simdPosition = SIMD3(-center.x, -lo.y, -center.z)
        holder.addChildNode(container)
        body.addChildNode(holder)
        importedHolder = holder

        container.enumerateHierarchy { n, _ in
            for m in n.geometry?.materials ?? [] {
                m.isDoubleSided = m.isDoubleSided || m.transparency < 1
                self.materials.append(m)
            }
        }
        let r = Retargeter(container: container)
        importedBones = r.mappedCount
        // Physics bones on the imported rig: its own hair / skirt / cape / ribbon bones swing like the procedural ones.
        for (n, hair) in Retargeter.secondaryBones(in: container, excluding: r.mappedNodes) {
            let p = (hair ? SpringKind.hair : SpringKind.long).params
            let child = n.childNodes.first { $0.geometry == nil }
            let tip = child.map { simd_length($0.simdPosition) > 1e-5 ? simd_normalize($0.simdPosition) : SIMD3<Float>(0, -1, 0) }
                ?? SIMD3<Float>(0, -1, 0)
            var sp = Spring(node: n, tipLocal: tip, stiffness: p.k, damping: p.c, inertia: p.inertia, maxAngle: p.maxAngle)
            sp.restLocal = n.simdOrientation
            springs.append(sp)
        }
        if r.isValid {
            retarget = r
            FighterModel.live.append(Weak(m: self))
            syncPose()
        } else if !springs.isEmpty {
            FighterModel.live.append(Weak(m: self))     // no body mapping, but its physics bones still run
        }
    }

    // MARK: - Spring bones (hair / cloth)

    /// A secondary bone driven by a small physics spring instead of the animation: it keeps its world orientation
    /// for an instant when its parent turns or moves (inertia), springs back to rest and overshoots a little. Hair
    /// locks, ponytails, coat tails, capes and scarf ends hang on two-bone chains of these, so they trail behind
    /// dashes, whip on hits and settle after a spin.
    private struct Spring {
        let node: SCNNode
        let tipLocal: SIMD3<Float>
        let stiffness: Float, damping: Float, inertia: Float, maxAngle: Float
        /// Rest orientation relative to the parent (identity for procedural chains, the bind pose for imported rigs).
        var restLocal = simd_quatf(angle: 0, axis: SIMD3(0, 1, 0))
        var world = simd_quatf(angle: 0, axis: SIMD3(0, 1, 0))
        var angVel = SIMD3<Float>(repeating: 0)
        var lastPos = SIMD3<Float>(repeating: 0)
        var lastVel = SIMD3<Float>(repeating: 0)
        var primed = false
    }
    private var springs: [Spring] = []
    private var chains: [String: (Int, Int)] = [:]
    /// Number of physics (spring) bones on this fighter.
    var springBoneCount: Int { springs.count }
    /// Largest current swing of any spring bone away from its rest (radians) — tests.
    var springSwing: Float {
        springs.map { s -> Float in
            var q = s.node.simdOrientation
            if q.real < 0 { q = simd_quatf(real: -q.real, imag: -q.imag) }
            return q.angle
        }.max() ?? 0
    }

    private enum SpringKind {
        case hair, long
        var params: (k: Float, c: Float, inertia: Float, maxAngle: Float) {
            self == .hair ? (110, 8.5, 0.2, 0.45) : (48, 5.5, 0.25, 1.0)
        }
    }

    /// Two-bone spring chain hanging from `parent` at `anchor` (root space) along `dir`, `len` long. One chain per key.
    private func springChain(_ key: String, parent: Int, anchor: SIMD3<Float>, dir: SIMD3<Float>, len: Float,
                             kind: SpringKind) -> (Int, Int) {
        if let c = chains[key] { return c }
        let pn = bones[parent]
        let d = simd_normalize(dir)
        let n1 = SCNNode()
        n1.simdPosition = pn.simdConvertPosition(anchor, from: root)
        pn.addChildNode(n1)
        let n2 = SCNNode()
        n2.simdPosition = d * len * 0.5
        n1.addChildNode(n2)
        bones.append(n1)
        bones.append(n2)
        let p = kind.params
        // The tip half swings further and looser than the root half.
        springs.append(Spring(node: n1, tipLocal: d, stiffness: p.k, damping: p.c, inertia: p.inertia, maxAngle: p.maxAngle))
        springs.append(Spring(node: n2, tipLocal: d, stiffness: p.k * 0.8, damping: p.c * 0.85, inertia: p.inertia * 1.3,
                              maxAngle: p.maxAngle))
        let c = (bones.count - 2, bones.count - 1)
        chains[key] = c
        return c
    }

    /// Skinning along a strand on a chain: the root blends from the parent bone onto the chain (no gap at the scalp /
    /// seam), the rest from the chain's root bone to its tip bone.
    private static func chainBind(_ parent: Int, _ c: (Int, Int)) -> (Float) -> MeshBuilder.Bind {
        { t in
            t < 0.3 ? MeshBuilder.Bind(parent, c.0, t / 0.3) : MeshBuilder.Bind(c.0, c.1, simd_smoothstep(0.3, 0.9, t))
        }
    }

    /// Advance the spring bones (after the animator has posed the skeleton).
    func updateSprings(_ dt: Double) {
        guard !springs.isEmpty, dt > 0 else { return }
        let h = Float(min(dt, 1.0 / 30))
        let ident = simd_quatf(angle: 0, axis: SIMD3(0, 1, 0))
        for i in springs.indices {
            var s = springs[i]
            guard let parent = s.node.parent else { continue }
            let restW = parent.simdWorldOrientation * s.restLocal
            let pos = s.node.simdWorldPosition
            if !s.primed {
                s.world = restW
                s.lastPos = pos
                s.primed = true
            }
            var vel = (pos - s.lastPos) / h
            if simd_length(vel) > 40 { vel = .zero }              // teleports / placement snaps: no fling
            var acc = (vel - s.lastVel) / h
            let al = simd_length(acc)
            if al > 120 { acc *= 120 / al }
            s.lastPos = pos
            s.lastVel = vel
            // Spring back towards rest + inertia (the tip lags the body's acceleration).
            var dq = restW * s.world.inverse
            if dq.real < 0 { dq = simd_quatf(real: -dq.real, imag: -dq.imag) }
            let ang = dq.angle
            let e = ang > 1e-5 ? dq.axis * ang : SIMD3<Float>(repeating: 0)
            let tip = s.world.act(s.tipLocal)
            let torque = simd_cross(tip, -acc) * s.inertia
            s.angVel += (e * s.stiffness + torque - s.angVel * s.damping) * h
            let w = simd_length(s.angVel)
            if w > 1e-5 { s.world = simd_normalize(simd_quatf(angle: w * h, axis: s.angVel / w) * s.world) }
            // Limit how far it can swing from rest.
            var dev = restW.inverse * s.world
            if dev.real < 0 { dev = simd_quatf(real: -dev.real, imag: -dev.imag) }
            if dev.angle > s.maxAngle {
                dev = simd_slerp(ident, dev, s.maxAngle / dev.angle)
                s.angVel *= 0.5
            }
            s.world = restW * dev
            s.node.simdOrientation = s.restLocal * dev
            springs[i] = s
        }
    }

    // MARK: - Mesh

    private func buildMesh() {
        let L = def.look
        let b = L.bulk
        let mb = MeshBuilder()
        typealias Bd = MeshBuilder.Bind
        for s in [S.white, S.iris, S.dark, S.brow] { mb.disableOutline(slot: s) }

        let hipsP = P(hips)
        let spineP = P(bones[B.spine])
        let headP = P(bones[B.head])

        // ---- Torso (pelvis → chest → neck base), blended hips/spine
        let ys: [Float] = [-0.13, -0.05, 0.03, 0.11, 0.23, 0.35, 0.47, 0.55, 0.61]
        let rad: [SIMD2<Float>] = [
            SIMD2(0.12 * b, 0.095), SIMD2(0.165 * b, 0.115), SIMD2(0.158 * b, 0.11), SIMD2(0.138 * b, 0.1),
            SIMD2(0.165 * b, 0.118), SIMD2(0.2 * b, 0.13), SIMD2(0.205 * b, 0.125), SIMD2(0.165 * b, 0.105), SIMD2(0.07, 0.065),
        ]
        let zs: [Float] = [0, 0, 0, 0, 0.005, 0.012, 0.008, 0, 0]
        let path = ys.enumerated().map { hipsP + SIMD3(0, $0.element, zs[$0.offset]) }
        let binds = ys.map { y -> Bd in
            y < 0.2 ? Bd(B.hips, B.spine, simd_smoothstep(0.0, 0.18, y)) : Bd(B.spine, B.chest, simd_smoothstep(0.25, 0.45, y))
        }
        mb.loft(path: path, radii: rad, binds: binds,
                slots: [S.secondary, S.secondary, S.accent, S.primary, S.primary, S.primary, S.primary, S.primary],
                sides: 20, capStart: true)

        // Lapels / collar detail
        for s in [Float(1), Float(-1)] {
            mb.strand(spineP + SIMD3(s * 0.11, 0.53, 0.07), spineP + SIMD3(s * 0.08, 0.46, 0.125),
                      spineP + SIMD3(s * 0.03, 0.36, 0.14), spineP + SIMD3(0, 0.28, 0.14),
                      width: 0.03, flatten: 0.3, taper: 0.4, bind: Bd(B.chest), slot: S.accent, segments: 5, sides: 5, ref: SIMD3(0, 0, 1))
        }
        // Neck
        mb.loft(path: [spineP + SIMD3(0, 0.55, 0), spineP + SIMD3(0, 0.63, 0.005), headP + SIMD3(0, -0.1, 0.0)],
                radii: [SIMD2(0.062, 0.058), SIMD2(0.055, 0.052), SIMD2(0.055, 0.05)],
                binds: [Bd(B.chest), Bd(B.chest, B.neck, 0.7), Bd(B.neck, B.head, 0.6)], slots: [S.skin], sides: 12)

        // ---- Head (anime proportions: wide cranium, narrow V jaw)
        mb.ellipsoid(center: headP, radii: SIMD3(0.152, 0.17, 0.162), bind: Bd(B.head), slot: S.skin, rings: 18, sides: 22) { u in
            var v = u
            if v.y < 0 {
                let k = pow(-v.y, 1.3)
                v.x *= 1 - 0.36 * L.jaw * k
                if v.z > 0 { v.z *= 1 + 0.07 * k }
            }
            if v.z < 0 { v.z *= 1.05 }
            return v
        }
        for s in [Float(1), Float(-1)] {
            mb.ellipsoid(center: headP + SIMD3(s * 0.147, -0.012, -0.01), radii: SIMD3(0.024, 0.042, 0.03), bind: Bd(B.head),
                         slot: S.skin, rings: 6, sides: 8)
        }
        mb.ellipsoid(center: headP + SIMD3(0, -0.035, 0.153), radii: SIMD3(0.014, 0.022, 0.018), bind: Bd(B.head), slot: S.skin, rings: 5, sides: 8)
        buildFace(mb, headP)
        buildHair(mb, headP)

        // ---- Arms
        for (s, sh, el, wr, fs, shoulder, elbow, fist) in [(Float(1), B.shL, B.elL, B.wrL, B.fsL, bones[B.shL], bones[B.elL], fistL),
                                                         (Float(-1), B.shR, B.elR, B.wrR, B.fsR, bones[B.shR], bones[B.elR], fistR)] {
            let S0 = P(shoulder), E = P(elbow), F = P(fist)
            let sleeve = L.sleeves
            let segSlots = [sleeve >= 1 ? S.primary : S.skin, sleeve >= 1 ? S.primary : S.skin,
                            sleeve >= 2 ? S.primary : S.skin, sleeve >= 2 ? S.primary : S.skin]
            mb.loft(path: [S0 + SIMD3(0, 0.03, 0), S0 + SIMD3(0, -0.13, 0), E, E + SIMD3(0, -0.14, 0), F + SIMD3(0, 0.065, 0)],
                    radii: [SIMD2(0.082 * b, 0.078 * b), SIMD2(0.07 * b, 0.068 * b), SIMD2(0.057 * b, 0.055 * b),
                            SIMD2(0.058 * b, 0.054 * b), SIMD2(0.044, 0.04)],
                    binds: [Bd(sh), Bd(sh), Bd(sh, el, 0.5), Bd(el), Bd(el, wr, 0.4)],
                    slots: segSlots, sides: 14)
            // Sleeve cuff / wristband
            mb.loft(path: [F + SIMD3(0, 0.09, 0), F + SIMD3(0, 0.035, 0)], radii: [SIMD2(0.052, 0.049), SIMD2(0.05, 0.047)],
                    binds: [Bd(el, wr, 0.3), Bd(wr)], slots: [S.accent], sides: 12)
            let fistSlot = L.gloves ? S.accent : S.skin
            mb.ellipsoid(center: F + SIMD3(0, -0.012, 0.012), radii: SIMD3(0.056 * b, 0.062, 0.068), bind: Bd(fs), slot: fistSlot, rings: 8, sides: 12)
            mb.ellipsoid(center: F + SIMD3(-s * 0.038, 0.0, 0.04), radii: SIMD3(0.022, 0.03, 0.024), bind: Bd(fs), slot: fistSlot, rings: 5, sides: 8)
            if L.shoulderPads {
                mb.ellipsoid(center: S0 + SIMD3(s * 0.035, 0.04, 0), radii: SIMD3(0.115, 0.07, 0.115), bind: Bd(sh), slot: S.accent, rings: 8, sides: 14)
            }
        }

        // ---- Legs + boots
        for (hp, kn, an, hipJ, knee) in [(B.hpL, B.knL, B.anL, bones[B.hpL], bones[B.knL]), (B.hpR, B.knR, B.anR, bones[B.hpR], bones[B.knR])] {
            let H = P(hipJ), K = P(knee)
            let A = K + SIMD3<Float>(0, -0.4, 0)
            mb.loft(path: [H + SIMD3(0, 0.06, 0), H + SIMD3(0, -0.12, 0), K, K + SIMD3(0, -0.14, 0), A + SIMD3(0, 0.08, 0)],
                    radii: [SIMD2(0.105 * b, 0.11 * b), SIMD2(0.093 * b, 0.096 * b), SIMD2(0.067 * b, 0.07 * b),
                            SIMD2(0.072 * b, 0.077 * b), SIMD2(0.058, 0.06)],
                    binds: [Bd(hp), Bd(hp), Bd(hp, kn, 0.5), Bd(kn), Bd(kn)], slots: [S.secondary], sides: 14)
            mb.loft(path: [K + SIMD3(0, -0.2, 0), A + SIMD3(0, 0.02, 0), A + SIMD3(0, -0.05, 0)],
                    radii: [SIMD2(0.074, 0.078), SIMD2(0.066, 0.07), SIMD2(0.064, 0.07)],
                    binds: [Bd(kn), Bd(kn, an, 0.6), Bd(an)], slots: [S.boots], sides: 14, capEnd: true)
            mb.ellipsoid(center: A + SIMD3(0, -0.07, 0.055), radii: SIMD3(0.068, 0.052, 0.135), bind: Bd(an), slot: S.boots, rings: 8, sides: 14)
            mb.loft(path: [K + SIMD3(0, -0.17, 0), K + SIMD3(0, -0.22, 0)], radii: [SIMD2(0.082, 0.086), SIMD2(0.08, 0.084)],
                    binds: [Bd(kn), Bd(kn)], slots: [S.accent], sides: 14)
        }

        // ---- Outfit pieces
        if L.coat {
            for s in [Float(1), Float(-1)] {
                let a = hipsP + SIMD3(s * 0.1 * b, 0.06, -0.1)
                let ch = springChain(s > 0 ? "coatL" : "coatR", parent: B.hips, anchor: a, dir: SIMD3(0, -1, -0.15), len: 0.68, kind: .long)
                mb.strand(a, hipsP + SIMD3(s * 0.12 * b, -0.15, -0.14),
                          hipsP + SIMD3(s * 0.13 * b, -0.38, -0.17), hipsP + SIMD3(s * 0.12 * b, -0.62, -0.2),
                          width: 0.1, flatten: 0.15, taper: 0.35, bind: Bd(B.hips), slot: S.coat, segments: 6, sides: 8, ref: SIMD3(0, 0, -1),
                          bindAt: Self.chainBind(B.hips, ch))
            }
        }
        if L.cape {
            let a = spineP + SIMD3<Float>(0, 0.5, -0.13)
            let ch = springChain("cape", parent: B.chest, anchor: a, dir: SIMD3(0, -1, -0.15), len: 1.25, kind: .long)
            mb.strand(a, spineP + SIMD3(0, 0.2, -0.2),
                      hipsP + SIMD3(0, -0.3, -0.27), hipsP + SIMD3(0, -0.72, -0.32),
                      width: 0.24, flatten: 0.1, taper: -0.25, bind: Bd(B.chest), slot: S.coat, segments: 8, sides: 10, ref: SIMD3(0, 0, -1),
                      bindAt: Self.chainBind(B.chest, ch))
        }
        if L.scarf {
            var ring: [SIMD3<Float>] = []
            for i in 0...12 {
                let a = Float(i) / 12 * 2 * .pi
                ring.append(spineP + SIMD3(cos(a) * 0.088, 0.56, sin(a) * 0.082))
            }
            mb.loft(path: ring, radii: Array(repeating: SIMD2(0.036, 0.03), count: ring.count),
                    binds: Array(repeating: Bd(B.chest), count: ring.count), slots: [S.accent], sides: 8, ref: SIMD3(0, 1, 0))
            let sa = spineP + SIMD3<Float>(0.05, 0.54, -0.08)
            let sch = springChain("scarf", parent: B.chest, anchor: sa, dir: SIMD3(0.2, -0.8, -0.55), len: 0.55, kind: .long)
            mb.strand(sa, spineP + SIMD3(0.09, 0.42, -0.2),
                      spineP + SIMD3(0.12, 0.25, -0.28), spineP + SIMD3(0.16, 0.08, -0.36),
                      width: 0.05, flatten: 0.3, taper: 0.3, bind: Bd(B.chest), slot: S.accent, segments: 6, sides: 6, ref: SIMD3(0, 0, -1),
                      bindAt: Self.chainBind(B.chest, sch))
        }
        if L.headband {
            var ring: [SIMD3<Float>] = []
            for i in 0...14 {
                let a = Float(i) / 14 * 2 * .pi
                ring.append(headP + SIMD3(cos(a) * 0.165, 0.075 + sin(a) * 0.012, sin(a) * 0.172 - 0.01))
            }
            mb.loft(path: ring, radii: Array(repeating: SIMD2(0.012, 0.025), count: ring.count),
                    binds: Array(repeating: Bd(B.head), count: ring.count), slots: [S.accent], sides: 6, ref: SIMD3(0, 1, 0))
            for s in [Float(1), Float(-1)] {
                let ba = headP + SIMD3(s * 0.03, 0.07, -0.18)
                let bch = springChain(s > 0 ? "bandL" : "bandR", parent: B.head, anchor: ba, dir: SIMD3(s * 0.3, -0.6, -0.7),
                                      len: 0.3, kind: .long)
                mb.strand(ba, headP + SIMD3(s * 0.07, 0.03, -0.26),
                          headP + SIMD3(s * 0.1, -0.06, -0.3), headP + SIMD3(s * 0.12, -0.16, -0.32),
                          width: 0.025, flatten: 0.3, taper: 0.2, bind: Bd(B.head), slot: S.accent, segments: 5, sides: 5, ref: SIMD3(0, 0, -1),
                          bindAt: Self.chainBind(B.head, bch))
            }
        }
        // Belt sash
        mb.strand(hipsP + SIMD3(0.13 * b, 0.07, 0.06), hipsP + SIMD3(0.16 * b, 0.0, 0.07),
                  hipsP + SIMD3(0.17 * b, -0.1, 0.06), hipsP + SIMD3(0.17 * b, -0.2, 0.05),
                  width: 0.03, flatten: 0.3, taper: 0.2, bind: Bd(B.hips), slot: S.accent, segments: 4, sides: 5, ref: SIMD3(1, 0, 0))

        // ---- Materials & skin binding
        var mats: [Int: SCNMaterial] = [
            S.skin: Toon.material(L.skin), S.primary: Toon.material(L.primary), S.secondary: Toon.material(L.secondary),
            S.accent: Toon.material(L.accent), S.hair: Toon.material(L.hair), S.white: Toon.material(.white, rim: false),
            S.iris: Toon.material(L.eyes, rim: false, emission: L.eyes.darker(0.6)), S.dark: Toon.material(UIColor(white: 0.12, alpha: 1), rim: false),
            S.coat: Toon.material(L.primary.darker(0.15)), S.boots: Toon.material(L.accent.darker(0.35)),
            S.brow: Toon.material(L.hair.darker(0.45), rim: false),
        ]
        for (_, m) in mats { materials.append(m) }
        mats[S.white]?.emission.contents = UIColor(white: 0.35, alpha: 1)
        let (mesh, hull) = mb.buildSkinned(bones: bones, skeleton: root, materials: mats, outline: Toon.outline, outlineWidth: 0.009)
        root.addChildNode(hull)
        root.addChildNode(mesh)
    }

    private func buildFace(_ mb: MeshBuilder, _ headP: SIMD3<Float>) {
        typealias Bd = MeshBuilder.Bind
        let L = def.look
        let sharp = L.eyeShape < 0 ? def.speed == .fast : L.eyeShape == 1
        let e = L.eyeScale
        for s in [Float(1), Float(-1)] {
            let q = simd_quatf(angle: s * 0.4, axis: SIMD3(0, 1, 0))
            let c = headP + SIMD3(s * 0.058 * L.eyeGap, -0.008, 0.138)
            mb.ellipsoid(center: c, radii: SIMD3(0.036 * e, (sharp ? 0.036 : 0.043) * e, 0.012), bind: Bd(B.head), slot: S.white, rings: 6, sides: 12,
                         rotation: q * simd_quatf(angle: sharp ? -s * 0.18 : 0, axis: SIMD3(0, 0, 1)))
            mb.ellipsoid(center: c + q.act(SIMD3(-s * 0.004, -0.002, 0.008) * e), radii: SIMD3(0.022 * e, (sharp ? 0.03 : 0.035) * e, 0.01),
                         bind: Bd(B.head), slot: S.iris, rings: 6, sides: 12, rotation: q)
            mb.ellipsoid(center: c + q.act(SIMD3(-s * 0.009, -0.006, 0.014) * e), radii: SIMD3(0.011 * e, 0.016 * e, 0.006),
                         bind: Bd(B.head), slot: S.dark, rings: 4, sides: 8, rotation: q)
            mb.ellipsoid(center: c + q.act(SIMD3(s * 0.006, 0.012, 0.017) * e), radii: SIMD3(0.007 * e, 0.009 * e, 0.004),
                         bind: Bd(B.head), slot: S.white, rings: 4, sides: 6, rotation: q)
            // Brow (follows eye size/spacing; tilt: + fierce, - soft)
            let lift = (e - 1) * 0.04
            let inner = headP + SIMD3(s * 0.028 * L.eyeGap, 0.048 + lift - L.browTilt * 0.012, 0.152)
            let outer = headP + SIMD3(s * 0.095 * L.eyeGap, (sharp ? 0.07 : 0.058) + lift + L.browTilt * 0.014, 0.128)
            mb.strand(inner, inner + (outer - inner) * 0.33 + SIMD3(0, 0.006, 0.004), inner + (outer - inner) * 0.66 + SIMD3(0, 0.006, 0.002), outer,
                      width: 0.011, flatten: 0.5, taper: 0.6, bind: Bd(B.head), slot: S.brow, segments: 4, sides: 5, ref: SIMD3(0, 0, 1))
        }
        mb.ellipsoid(center: headP + SIMD3(0, -0.095, 0.142), radii: SIMD3(0.022, 0.0045, 0.006), bind: Bd(B.head), slot: S.dark, rings: 4, sides: 8)
    }

    private func buildHair(_ mb: MeshBuilder, _ headP: SIMD3<Float>) {
        typealias Bd = MeshBuilder.Bind
        let style = def.look.hairStyle
        let small = style == 10 || style == 8
        let capC = headP + (small ? SIMD3<Float>(0, 0.025, -0.01) : SIMD3<Float>(0, 0.045, -0.022))
        let capR: SIMD3<Float> = small ? SIMD3(0.158, 0.158, 0.168) : SIMD3(0.168, 0.165, 0.176)
        mb.ellipsoid(center: capC, radii: capR, bind: Bd(B.head), slot: S.hair, rings: 14, sides: 20)

        func dirFrom(lat: Float, lon: Float) -> SIMD3<Float> {
            SIMD3(sin(lon) * cos(lat), sin(lat), cos(lon) * cos(lat))
        }
        func lock(_ anchor: SIMD3<Float>, _ dir: SIMD3<Float>, _ len: Float, _ w: Float,
                  bend: SIMD3<Float> = .zero, flat: Float = 0.55) {
            let a = simd_normalize(anchor)
            let A = capC + a * capR * 0.93
            let d = simd_normalize(dir)
            // Locks share a spring chain per region of the head (front / left / right / top / back): the first lock of
            // a region places its chain, the others follow it.
            let region = a.z > 0.55 && a.y < 0.75 ? "hairF" : (a.x > 0.42 ? "hairL" : (a.x < -0.42 ? "hairR" : (a.y > 0.8 ? "hairT" : "hairB")))
            let ch = springChain(region, parent: B.head, anchor: A, dir: d, len: max(0.12, len), kind: len > 0.35 ? .long : .hair)
            mb.strand(A - d * 0.02, A + d * len * 0.33, A + d * len * 0.66 + bend * len * 0.4, A + d * len + bend * len * 0.6,
                      width: w, flatten: flat, bind: Bd(B.head), slot: S.hair, segments: 7, sides: 6, ref: simd_normalize(A - headP),
                      bindAt: Self.chainBind(B.head, ch))
        }
        func bangs(_ n: Int = 5, length: Float = 0.15, sweep: Float = 0) {
            for i in 0..<n {
                let x = (Float(i) / Float(max(1, n - 1)) - 0.5) * 0.9
                lock(SIMD3(x, 0.62, 0.78), SIMD3(x * 0.6 + sweep, -0.88, 0.48), length * rand(0.85, 1.15), 0.042,
                     bend: SIMD3(sweep, -0.2, 0.2))
            }
        }
        let deg: Float = .pi / 180
        switch style {
        case 1: // long straight
            for lon in stride(from: Float(70), through: 290, by: 18) {
                let a = dirFrom(lat: 0.15, lon: lon * deg)
                lock(a, SIMD3(a.x * 0.25, -1, a.z * 0.2), rand(0.5, 0.62), 0.07, bend: SIMD3(a.x * 0.15, 0, a.z * 0.1))
            }
            for s in [Float(1), Float(-1)] { lock(SIMD3(s * 0.9, 0.2, 0.4), SIMD3(s * 0.15, -1, 0.15), 0.4, 0.05) }
            bangs(5, length: 0.15, sweep: 0.25)
        case 2: // flat top
            mb.ellipsoid(center: headP + SIMD3(0, 0.15, -0.02), radii: SIMD3(0.172, 0.085, 0.172), bind: Bd(B.head), slot: S.hair, rings: 8, sides: 18) { u in
                SIMD3(u.x, u.y > 0 ? min(u.y, 0.55) : u.y, u.z)
            }
            for s in [Float(1), Float(-1)] { lock(SIMD3(s * 0.95, 0.0, 0.25), SIMD3(0, -1, 0.1), 0.07, 0.035) }
        case 3: // ponytail
            bangs(4, length: 0.13, sweep: -0.2)
            let tie = headP + SIMD3<Float>(0, 0.07, -0.19)
            mb.ellipsoid(center: tie, radii: SIMD3(0.045, 0.045, 0.04), bind: Bd(B.head), slot: S.accent, rings: 6, sides: 10)
            for (dx, w) in [(Float(0), Float(0.08)), (Float(0.035), Float(0.05)), (Float(-0.035), Float(0.05))] {
                let ch = springChain("pony", parent: B.head, anchor: tie, dir: SIMD3(0, -0.85, -0.5), len: 0.55, kind: .long)
                mb.strand(tie, tie + SIMD3(dx, 0.03, -0.13), tie + SIMD3(dx * 1.5, -0.2, -0.22), tie + SIMD3(dx, -0.5, -0.16),
                          width: w, flatten: 0.6, bind: Bd(B.head), slot: S.hair, segments: 8, sides: 6, ref: SIMD3(0, 0, -1),
                          bindAt: Self.chainBind(B.head, ch))
            }
            for s in [Float(1), Float(-1)] { lock(SIMD3(s * 0.9, 0.15, 0.4), SIMD3(s * 0.1, -1, 0.2), 0.22, 0.04) }
        case 4: // swept-back blades
            for i in 0..<10 {
                let lat = rand(0.1, 0.8)
                let lon = rand(110, 250) * deg
                let a = dirFrom(lat: lat, lon: lon)
                lock(a, SIMD3(a.x * 0.45, 0.2 + lat * 0.2, -1), rand(0.34, 0.46), 0.06, bend: SIMD3(0, -0.15, 0), flat: 0.4)
                _ = i
            }
            for s in [Float(1), Float(-1)] { lock(SIMD3(s * 0.7, 0.5, 0.5), SIMD3(s * 0.5, 0.25, -1), 0.3, 0.05, flat: 0.4) }
            lock(SIMD3(0.2, 0.6, 0.75), SIMD3(0.4, -0.85, 0.4), 0.17, 0.045)
        case 5: // flame crest
            for _ in 0..<9 {
                let a = dirFrom(lat: rand(0.6, 1.3), lon: rand(-120, 120) * deg)
                lock(a, a + SIMD3(0, 1.3, -0.25), rand(0.3, 0.44), 0.07, bend: SIMD3(0, 0.25, -0.1))
            }
            for lon in stride(from: Float(120), through: 240, by: 30) {
                let a = dirFrom(lat: 0.3, lon: lon * deg)
                lock(a, a + SIMD3(0, 0.6, -0.4), 0.26, 0.065)
            }
            bangs(3, length: 0.13)
        case 6: // bob
            for lon in stride(from: Float(55), through: 305, by: 16) {
                let a = dirFrom(lat: 0.3, lon: lon * deg)
                lock(a, SIMD3(a.x * 0.2, -1, a.z * 0.2), 0.21, 0.085, bend: SIMD3(-a.x * 0.35, 0, -a.z * 0.35), flat: 0.45)
            }
            bangs(6, length: 0.14)
        case 7: // twin tails
            bangs(5, length: 0.14)
            for s in [Float(1), Float(-1)] {
                let tie = headP + SIMD3<Float>(s * 0.15, 0.1, -0.08)
                mb.ellipsoid(center: tie, radii: SIMD3(0.04, 0.04, 0.04), bind: Bd(B.head), slot: S.accent, rings: 6, sides: 10)
                let ch = springChain(s > 0 ? "twinL" : "twinR", parent: B.head, anchor: tie, dir: SIMD3(s * 0.15, -1, -0.05), len: 0.65, kind: .long)
                mb.strand(tie, tie + SIMD3(s * 0.1, 0.02, -0.05), tie + SIMD3(s * 0.15, -0.3, -0.08), tie + SIMD3(s * 0.1, -0.62, -0.04),
                          width: 0.075, flatten: 0.6, bind: Bd(B.head), slot: S.hair, segments: 8, sides: 6, ref: SIMD3(s, 0, 0),
                          bindAt: Self.chainBind(B.head, ch))
            }
        case 8: // mohawk ridge
            for i in 0..<8 {
                let ang = (-20 + Float(i) * 30) * deg
                let a = SIMD3<Float>(0, cos(ang), sin(ang) * -1)
                lock(a, a + SIMD3(0, 0.7, 0), rand(0.17, 0.24), 0.05, flat: 0.25)
            }
        case 9: // shaggy
            for _ in 0..<16 {
                let a = dirFrom(lat: rand(0.1, 0.9), lon: rand(-170, 170) * deg)
                if a.z > 0.55 && a.y < 0.6 { continue }
                lock(a, a * 0.5 + SIMD3(rand(-0.2, 0.2), -0.85, 0), rand(0.17, 0.26), 0.055, bend: SIMD3(rand(-0.3, 0.3), 0, rand(-0.2, 0.2)))
            }
            bangs(5, length: 0.16, sweep: rand(-0.3, 0.3))
        case 10: // close crop
            break
        case 11: // wild mane
            for _ in 0..<14 {
                let a = dirFrom(lat: rand(-0.1, 0.85), lon: rand(90, 270) * deg)
                lock(a, a + SIMD3(0, 0.1, -0.7), rand(0.34, 0.5), 0.08, bend: SIMD3(0, -0.25, -0.1))
            }
            for _ in 0..<5 {
                let a = dirFrom(lat: rand(0.8, 1.3), lon: rand(-60, 60) * deg)
                lock(a, a + SIMD3(0, 0.6, -0.5), rand(0.25, 0.32), 0.07)
            }
            bangs(4, length: 0.17, sweep: 0.15)
        default: // 0: spiky swept-back
            for lat in [Float(0.35), Float(0.75)] {
                for lon in stride(from: Float(-150), through: 150, by: 30) {
                    if lat < 0.5 && abs(lon) < 45 { continue }
                    let a = dirFrom(lat: lat, lon: lon * deg)
                    lock(a, a * 0.6 + SIMD3(0, 0.55, -0.6), rand(0.24, 0.32), 0.065, bend: SIMD3(0, 0.3, -0.2))
                }
            }
            lock(SIMD3(0, 1, 0), SIMD3(0, 1, -0.3), 0.3, 0.07, bend: SIMD3(0, 0.1, -0.3))
            bangs(3, length: 0.15)
        }
    }

    // MARK: - Poses

    static let stancePose: Pose = [
        .spine: SIMD3(0.1, 0.25, 0), .head: SIMD3(0, -0.2, 0),
        .shoulderL: SIMD3(-1.0, 0, 0.3), .elbowL: SIMD3(-1.75, 0, 0),
        .shoulderR: SIMD3(-0.75, 0, -0.35), .elbowR: SIMD3(-1.95, 0, 0),
        .hipL: SIMD3(-0.5, 0, 0.06), .kneeL: SIMD3(0.85, 0, 0),
        .hipR: SIMD3(0.2, 0, -0.06), .kneeR: SIMD3(0.7, 0, 0),
    ]

    static let dashPose: Pose = [
        .spine: SIMD3(0.6, 0, 0), .head: SIMD3(-0.4, 0, 0),
        .shoulderL: SIMD3(0.9, 0, 0.25), .elbowL: SIMD3(-0.3, 0, 0),
        .shoulderR: SIMD3(0.9, 0, -0.25), .elbowR: SIMD3(-0.3, 0, 0),
        .hipL: SIMD3(0.5, 0, 0.05), .kneeL: SIMD3(1.0, 0, 0),
        .hipR: SIMD3(0.8, 0, -0.05), .kneeR: SIMD3(1.2, 0, 0),
    ]

    /// Power-up stance: wide low base, fists clenched at the hips, chest out.
    static let chargePose: Pose = [
        .spine: SIMD3(-0.12, 0, 0), .head: SIMD3(0.05, 0, 0),
        .shoulderL: SIMD3(0.25, 0, 0.42), .elbowL: SIMD3(-1.35, 0, 0),
        .shoulderR: SIMD3(0.25, 0, -0.42), .elbowR: SIMD3(-1.35, 0, 0),
        .hipL: SIMD3(-0.35, 0, 0.42), .kneeL: SIMD3(0.75, 0, 0),
        .hipR: SIMD3(-0.35, 0, -0.42), .kneeR: SIMD3(0.75, 0, 0),
    ]

    static let beamChargePose: Pose = [
        .spine: SIMD3(0.05, 0.75, 0), .head: SIMD3(0, -0.6, 0),
        .shoulderL: SIMD3(0.35, 0, 0.1), .elbowL: SIMD3(-1.5, 0, 0),
        .shoulderR: SIMD3(0.45, 0, -0.1), .elbowR: SIMD3(-1.4, 0, 0),
        .hipL: SIMD3(-0.6, 0, 0.15), .kneeL: SIMD3(0.7, 0, 0),
        .hipR: SIMD3(0.3, 0, -0.15), .kneeR: SIMD3(0.5, 0, 0),
    ]

    static let beamFirePose: Pose = [
        .spine: SIMD3(-0.05, 0, 0), .head: SIMD3(0, 0, 0),
        .shoulderL: SIMD3(-1.55, 0, -0.18), .elbowL: SIMD3(-0.05, 0, 0),
        .shoulderR: SIMD3(-1.55, 0, 0.18), .elbowR: SIMD3(-0.05, 0, 0),
        .hipL: SIMD3(-0.6, 0, 0.15), .kneeL: SIMD3(0.5, 0, 0),
        .hipR: SIMD3(0.45, 0, -0.15), .kneeR: SIMD3(0.4, 0, 0),
    ]

    static let victoryPose: Pose = [
        .spine: SIMD3(-0.1, 0.1, 0), .head: SIMD3(-0.15, 0, 0),
        .shoulderL: SIMD3(0.2, 0, 0.35), .elbowL: SIMD3(-1.9, 0, 0),
        .shoulderR: SIMD3(-2.95, 0, -0.2), .elbowR: SIMD3(-0.25, 0, 0),
        .hipL: SIMD3(-0.25, 0, 0.1), .kneeL: SIMD3(0.4, 0, 0),
        .hipR: SIMD3(0.1, 0, -0.1), .kneeR: SIMD3(0.3, 0, 0),
    ]

    // MARK: - Actions (keyframe clips, see Moves)

    /// Animation playback rate set by the battle (0 during hit stop / pause, < 1 in slow motion).
    var animRate: Double = 1
    private var comboStep = 0

    private static var all: [Weak] = []

    /// Re-apply aura emission to every live model (after the particle setting changes).
    static func refreshAuras() {
        for w in all {
            guard let m = w.m else { continue }
            let level = m.currentAura
            m.currentAura = -1
            m.setAura(level)
        }
    }

    /// Advance every fighter's animator (called once per frame before imported skeletons sync).
    static func tickAll(_ dt: Double) {
        all.removeAll { $0.m == nil }
        for w in all {
            if let m = w.m {
                m.animator.tick(dt * m.animRate)
                m.lastSpringDt = dt * m.animRate
                if !m.isImported { m.updateSprings(dt * m.animRate) }
            }
        }
    }

    func play(_ clip: Clip, speed: Double = 1) { animator.play(clip, speed: speed) }
    /// Advance only this fighter's animation (tests / offscreen renders).
    func animatorTick(_ dt: Double) {
        animator.tick(dt * animRate)
        lastSpringDt = dt * animRate
        if isImported { syncPose() } else { updateSprings(dt * animRate) }
        // Idle flourishes: after a few seconds standing in guard, play a random one (any move interrupts it).
        guard idleFlourishes && animRate > 0 else { return }
        if animator.idling {
            idleClock += dt * animRate
            if idleClock >= nextFlourish {
                idleClock = 0
                nextFlourish = Double.random(in: 3.5...7)
                if let c = MoveSets.idles(for: def.id).randomElement() { animator.play(c) }
            }
        } else if !(animator.playing ?? "").hasPrefix("idle") {
            idleClock = 0
        }
    }

    /// Plays one idle flourish now (viewer button); returns its name.
    @discardableResult
    func playIdleFlourish() -> String? {
        guard let c = MoveSets.idles(for: def.id).randomElement() else { return nil }
        animator.play(c)
        idleClock = 0
        return c.name
    }

    /// Random idle flourishes on/off (off for fighters that are KO'd, etc.).
    var idleFlourishes = true
    private var idleClock: Double = 0
    private var nextFlourish = Double.random(in: 2.5...5)
    var animatorClipName: String? { animator.playing }

    func apply(_ pose: Pose, duration: Double) {
        if duration <= 0 { animator.set(pose) } else { animator.play(Moves.hold(pose, duration)) }
    }

    /// Momentary pose, then return to stance.
    func strikeAndReturn(_ pose: Pose, hold: Double = 0.08, recover: Double = 0.14) {
        animator.play(Clip(name: "pose", keys: [Key(0.045, pose, ease: .snap), Key(0.045 + hold, pose)], blendOut: recover))
    }

    func stance() {
        idleFlourishes = true
        // Only leave held poses (dash, charge, beam…); strikes already settle back on their own.
        if animator.isHolding { animator.play(Clip(name: "stance", keys: [Key(0.14, animator.base, body: .zero, rot: .zero, ease: .inOut)])) }
    }

    func idle() {}

    /// Combo string hit `i` (0-based). Returns the clip so callers can sync the hit to its impact frame.
    @discardableResult
    func attack(_ i: Int, speed: Double = 1) -> Clip {
        let c = Moves.string[i % Moves.string.count]
        animator.play(c, speed: speed)
        return c
    }

    /// Heavy closing hit of a string (uppercut launcher / smash / flying kick).
    @discardableResult
    func finisher(_ variant: Int? = nil, speed: Double = 1) -> Clip {
        comboStep += 1
        let c = Moves.finishers[(variant ?? comboStep) % Moves.finishers.count]
        animator.play(c, speed: speed)
        return c
    }

    func dash() { animator.play(Moves.dash) }

    private var shotSide = 0
    /// Alternating one-hand shots; `big` uses the two-hand heavy shot.
    @discardableResult
    func blast(big: Bool = false) -> Clip {
        shotSide += 1
        let c = big ? Moves.shotBig : (shotSide % 2 == 1 ? Moves.shotR : Moves.shotL)
        animator.play(c)
        return c
    }

    /// Play a shot clip; the basic one-hand shot alternates hands on repeats.
    @discardableResult
    func shoot(_ clip: Clip, speed: Double = 1) -> Clip {
        if clip.name == "shotR" || clip.name == "shotL" {
            shotSide += 1
            let c = shotSide % 2 == 1 ? Moves.shotR : Moves.shotL
            animator.play(c, speed: speed)
            return c
        }
        animator.play(clip, speed: speed)
        return clip
    }

    func stepBack() { animator.play(Moves.stepBack) }
    func sidestep(_ dir: Float) {
        animator.play(FightStyle.of(def) == .dancer ? Moves.sideFlip(dir) : Moves.sidestep(dir))
    }

    /// Forward dash clip for this fighter's move set.
    var forwardDashClip: Clip { FightStyle.of(def) == .dancer ? Moves.slideDash : Moves.forwardDash }
    func charge() { animator.play(Moves.charge) }

    private var hitSide = 0
    /// Move-specific hit reaction. Heavy (launching) hits always use a knockdown or a launch.
    /// Play the reaction answering a blow. `dir`: side it landed from (0 = alternate), `k`: strength.
    func react(_ r: HitReact, heavy: Bool, dir: Float = 0, k: Float = 1) {
        hitSide += 1
        let side: Float = dir != 0 ? dir : (hitSide % 2 == 0 ? 1 : -1)
        let clip: Clip
        switch (r, heavy) {
        case (.slam, true): clip = Moves.slam
        case (.trip, _): clip = Moves.trip
        case (.blowAway, true), (.stagger, true): clip = Moves.blownAway
        case (_, true): clip = Moves.launched
        case (.gut, _): clip = Moves.hitFold(k)
        case (.spin, _): clip = Moves.hitTwist(side, k)
        case (.lift, _), (.launch, _): clip = Moves.hitLift(k)
        case (.crumple, _), (.slam, _): clip = Moves.hitCrumple(side, k)
        case (.stagger, _), (.blowAway, _): clip = Moves.hitStagger(k)
        case (.blast, _): clip = Moves.hitBlast
        case (.head, _): clip = Moves.hitSnap(side, k)
        }
        animator.play(clip)
        flash()
    }

    func hurt(heavy: Bool) {
        if heavy {
            animator.play(Moves.launched)
        } else {
            hitSide += 1
            animator.play(hitSide % 2 == 0 ? Moves.hitGut : Moves.hitHead)
        }
        flash()
    }

    func ko() {
        idleFlourishes = false
        setAura(0)
        animator.play(Moves.knockedOut)
    }

    func revive() {
        idleFlourishes = true
        animator.set(animator.base)
    }

    func victory() {
        setAura(1)
        idleFlourishes = false
        animator.play(MoveSets.victory(for: def.id))
    }

    // MARK: - FX helpers

    /// 0 off, 1 idle glow, 2 charging, 3 burst
    func setAura(_ level: Int) {
        guard level != currentAura else { return }
        currentAura = level
        let l = max(0, min(3, level))
        let on: CGFloat = VFX.particlesEnabled ? 1 : 0
        aura.birthRate = [0, 0, 150, 230][l] * on
        sparks.birthRate = [0, 0, 14, 24][l] * on
        let g = auraGround
        g.removeAllActions()
        if l >= 2 {
            g.runAction(.fadeOpacity(to: 0.55, duration: 0.15))
            let up = SCNAction.scale(to: 1.15, duration: 0.3)
            up.timingMode = .easeInEaseOut
            let down = SCNAction.scale(to: 0.9, duration: 0.3)
            down.timingMode = .easeInEaseOut
            g.runAction(.repeatForever(.sequence([up, down])), forKey: "pulse")
        } else {
            g.runAction(.fadeOpacity(to: 0, duration: 0.25))
        }
    }

    /// Squash & stretch on the impact frame: a quick stretch along the strike (forward), then settle.
    func impactStretch() {
        body.removeAction(forKey: "stretch")
        let d = 0.12
        body.runAction(.customAction(duration: d) { n, e in
            let x = Float(e / d)
            let k = sin(x * .pi) * (1 - x * 0.3)
            n.simdScale = SIMD3(1 - 0.05 * k, 1 - 0.04 * k, 1 + 0.12 * k)
        }, forKey: "stretch")
        body.runAction(.sequence([.wait(duration: d + 0.01), .run { $0.simdScale = SIMD3(repeating: 1) }]))
    }

    /// Rim flash on a hit: a bright fresnel edge for `duration` (0.05 s), decaying fast. Runs on real time through
    /// a node action, so it plays during hit stop (animation frozen, effects alive).
    func flash(duration: Double = 0.05) {
        installRimFlash()
        let rims = rimMaterials, others = plainMaterials
        func apply(_ v: Double) {
            for m in rims { m.setValue(NSNumber(value: v), forKey: "rimFlash") }
            for m in others { m.emission.contents = UIColor(white: CGFloat(0.5 * v), alpha: 1) }
        }
        root.removeAction(forKey: "rimFlash")
        root.runAction(.sequence([
            .customAction(duration: duration) { _, e in
                let k = max(0, 1 - Double(e) / duration)
                apply(k * k)
            },
            .run { _ in apply(0) },
        ]), forKey: "rimFlash")
    }

    private var rimInstalled = false
    private var rimMaterials: [SCNMaterial] = []
    /// Materials that already carry a fragment modifier: flashed through emission instead.
    private var plainMaterials: [SCNMaterial] = []
    private static let rimShader = """
    #pragma arguments
    float rimFlash;
    #pragma body
    float rimF = 1.0 - abs(dot(normalize(_surface.normal), normalize(_surface.view)));
    _output.color.rgb += rimFlash * (0.35 + 1.6 * pow(rimF, 2.0));
    """

    /// Add the rim term to every material once (those with their own fragment modifier use emission).
    private func installRimFlash() {
        guard !rimInstalled else { return }
        rimInstalled = true
        var seen = Set<ObjectIdentifier>()
        root.enumerateHierarchy { n, _ in
            for m in n.geometry?.materials ?? [] where seen.insert(ObjectIdentifier(m)).inserted {
                if m.shaderModifiers?[.fragment] == nil {
                    var mods = m.shaderModifiers ?? [:]
                    mods[.fragment] = Self.rimShader
                    m.shaderModifiers = mods
                    m.setValue(NSNumber(value: 0), forKey: "rimFlash")
                    rimMaterials.append(m)
                } else {
                    plainMaterials.append(m)
                }
            }
        }
    }

    // MARK: Afterimages (pooled)

    /// Pre-built ghost copies (geometry + additive material made once), reused for every dash / side-step / vanish.
    private var ghostPool: [(node: SCNNode, parts: [SCNNode])] = []
    private var ghostNext = 0
    private lazy var sourceParts: [SCNNode] = {
        var a: [SCNNode] = []
        root.enumerateHierarchy { n, _ in a.append(n) }
        return a
    }()
    /// Pool size (ghosts alive at once); the battle screen trims it from PerfGovernor.
    static var afterimageLimit = 3

    /// Leave a fading ghost of the current pose (pose copied into a pooled clone; nothing is created per call).
    func afterimage(in parent: SCNNode, color: UIColor? = nil, fade: Double = 0.28) {
        let limit = Self.afterimageLimit
        guard limit > 0 else { return }
        while ghostPool.count < limit {
            let g = silhouette(color: color ?? def.look.aura)
            g.isHidden = true
            var parts: [SCNNode] = []
            g.enumerateHierarchy { n, _ in parts.append(n) }
            ghostPool.append((g, parts))
        }
        let slot = ghostPool[ghostNext % limit]
        ghostNext += 1
        let g = slot.node
        if g.parent !== parent { parent.addChildNode(g) }
        // Copy the pose: same hierarchy, same order.
        let src = sourceParts
        for (i, n) in slot.parts.enumerated() where i > 0 && i < src.count { n.simdTransform = src[i].presentation.simdTransform }
        g.simdTransform = root.presentation.simdWorldTransform
        g.removeAllActions()
        g.isHidden = false
        g.opacity = 0.55
        g.runAction(.sequence([.fadeOut(duration: fade), .hide()]))
    }

    func setVisible(_ v: Bool) {
        root.opacity = v ? 1 : 0.15
    }

    func setBarrier(_ on: Bool) {
        if on, barrier == nil {
            let s = SCNNode(geometry: SCNSphere(radius: 1.05))
            let m = VFX.beamMaterial(UIColor(hex: 0x6FD0FF), intensity: 1.2)
            // Rim-lit shield: bright at the silhouette, clear in the middle.
            m.shaderModifiers = [.fragment: """
            float f = abs(dot(normalize(_surface.normal), normalize(_surface.view)));
            _output.color.rgb *= pow(1.0 - f, 2.5);
            """]
            s.geometry?.materials = [m]
            s.simdPosition = SIMD3(0, 1.0, 0)
            s.runAction(.repeatForever(.sequence([.scale(to: 1.05, duration: 0.4), .scale(to: 0.97, duration: 0.4)])))
            body.addChildNode(s)
            barrier = s
        } else if !on, let b = barrier {
            b.runAction(.sequence([.fadeOut(duration: 0.2), .removeFromParentNode()]))
            barrier = nil
        }
    }

    func setPowered(_ on: Bool) {
        if on, powerGlow == nil {
            // Subtle power-up marker: a thin red ring at the feet.
            let g = SCNNode(geometry: SCNTorus(ringRadius: 0.55, pipeRadius: 0.015))
            g.geometry?.materials = [Toon.energy(UIColor(hex: 0xFF6A5A), alpha: 0.8)]
            g.simdPosition = SIMD3(0, 0.03, 0)
            g.runAction(.repeatForever(.sequence([.scale(to: 1.15, duration: 0.5), .scale(to: 0.95, duration: 0.5)])))
            root.addChildNode(g)
            powerGlow = g
        } else if !on, let g = powerGlow {
            g.removeFromParentNode()
            powerGlow = nil
        }
    }

    var handWorld: SIMD3<Float> { retarget?.handR?.simdWorldPosition ?? fistR.simdWorldPosition }
    var handLWorld: SIMD3<Float> { retarget?.handL?.simdWorldPosition ?? fistL.simdWorldPosition }
    var isImported: Bool { importedHolder != nil }
    var chestWorld: SIMD3<Float> { root.simdWorldPosition + SIMD3(0, 1.35 * def.look.height, 0) }
}

// MARK: - Teleport (瞬移)

extension FighterModel {
    /// Departure: the body pinches into a thin vertical line, flashes white and is gone (`duration` ≈ 0.07 s).
    func teleportOut(duration d: Double) {
        body.removeAction(forKey: "stretch")
        body.removeAction(forKey: "teleport")
        root.removeAction(forKey: "teleportFade")
        for m in materials { m.emission.contents = UIColor(white: 0.9, alpha: 1) }
        body.runAction(.customAction(duration: d) { n, e in
            let x = Float(min(1, e / d))
            let k = x * x                                   // accelerate into the pinch
            n.simdScale = SIMD3(1 - 0.85 * k, 1 + 0.45 * k, 1 - 0.85 * k)
        }, forKey: "teleport")
        root.runAction(.sequence([.wait(duration: d * 0.55), .fadeOut(duration: d * 0.45)]), forKey: "teleportFade")
    }

    /// Arrival: springs out of a slit of light — thin line → overshoot → settle, white flash fading to normal.
    func teleportIn(duration d: Double) {
        body.removeAction(forKey: "teleport")
        root.removeAction(forKey: "teleportFade")
        root.opacity = 0
        root.runAction(.fadeIn(duration: d * 0.3), forKey: "teleportFade")
        for m in materials { m.emission.contents = UIColor(white: 0.85, alpha: 1) }
        body.simdScale = SIMD3(0.15, 1.45, 0.15)
        body.runAction(.sequence([
            .customAction(duration: d) { n, e in
                let x = Float(min(1, e / d))
                // 0 → 0.55: open from the line to a 12 % overshoot; 0.55 → 1: settle (damped).
                let w: Float, h: Float
                if x < 0.55 {
                    let u = x / 0.55
                    let eased = 1 - (1 - u) * (1 - u)
                    w = 0.15 + (1.12 - 0.15) * eased
                    h = 1.45 + (0.92 - 1.45) * eased
                } else {
                    let u = (x - 0.55) / 0.45
                    let eased = u * u * (3 - 2 * u)
                    w = 1.12 + (1 - 1.12) * eased
                    h = 0.92 + (1 - 0.92) * eased
                }
                n.simdScale = SIMD3(w, h, w)
            },
            .run { $0.simdScale = SIMD3(repeating: 1) },
        ]), forKey: "teleport")
        Task { @MainActor [weak self] in
            try? await Task.sleep(nanoseconds: UInt64(d * 0.8 * 1_000_000_000))
            self?.materials.forEach { $0.emission.contents = UIColor.black }
        }
    }

    /// Glowing additive copy of the current pose (departure silhouette).
    func silhouette(color: UIColor) -> SCNNode {
        let g = root.clone()
        g.removeAllActions()
        g.opacity = 1
        g.enumerateHierarchy { n, _ in
            n.removeAllParticleSystems()
            n.removeAllActions()
            guard let geo = n.geometry?.copy() as? SCNGeometry else { return }
            let m = SCNMaterial()
            m.diffuse.contents = UIColor.black
            m.emission.contents = color.lighter(0.25)
            m.emission.intensity = 1.6
            m.lightingModel = .constant
            m.blendMode = .add
            m.writesToDepthBuffer = false
            m.isDoubleSided = true
            geo.materials = [m]
            n.geometry = geo
        }
        g.simdTransform = root.simdWorldTransform
        return g
    }
}
