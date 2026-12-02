import XCTest
import simd
import UIKit
import SceneKit
@testable import MoonAction

@MainActor
final class AnimationTests: XCTestCase {
    private func angle(_ m: FighterModel, _ j: Joint) -> SIMD3<Float> { m.joints[j]!.simdEulerAngles }

    private func step(_ m: FighterModel, _ seconds: Double) {
        var t = 0.0
        while t < seconds { m.animatorTick(1.0 / 120); t += 1.0 / 120 }
    }

    func testStrikeReachesImpactPoseOnImpactFrame() {
        let m = FighterModel(def: Roster.kai)
        let clip = m.attack(0)                      // jab
        step(m, clip.impact)
        // Juice: the impact frame overshoots the authored pose (arm thrown slightly further), then settles back.
        let arm = angle(m, .shoulderL).x
        XCTAssertLessThanOrEqual(arm, -1.6, "arm fully extended (or further) at impact")
        XCTAssertGreaterThan(arm, -1.85, "overshoot stays controlled")
        XCTAssertEqual(angle(m, .elbowL).x, 0, accuracy: 0.12, "elbow straight, never hyper-extended")
        XCTAssertLessThanOrEqual(angle(m, .elbowL).x, 0.001)
        step(m, 0.07)
        XCTAssertEqual(angle(m, .shoulderL).x, -1.6, accuracy: 0.1, "settles back to the authored hold")
    }

    func testStrikeSettlesBackToGuard() {
        let m = FighterModel(def: Roster.kai)
        let clip = m.attack(1)                      // cross
        step(m, clip.duration + clip.blendOut + 0.4)
        for j in [Joint.shoulderR, .elbowR, .shoulderL] {
            XCTAssertEqual(angle(m, j).x, FighterModel.stancePose[j]!.x, accuracy: 0.12, "\(j) back in guard")
        }
        XCTAssertLessThan(abs(m.body.simdEulerAngles.y), 0.05)
    }

    func testSpinKickDoesNotUnwind() {
        let m = FighterModel(def: Roster.kai)
        let clip = Moves.spinKick
        m.play(clip)
        step(m, clip.duration + clip.blendOut + 0.3)
        XCTAssertLessThan(abs(m.body.simdEulerAngles.y), 0.05, "spin normalised to a whole turn")
    }

    func testZeroRateFreezesAnimation() {
        let m = FighterModel(def: Roster.kai)
        _ = m.attack(0)
        step(m, 0.03)
        let before = angle(m, .shoulderL)
        m.animRate = 0
        FighterModel.tickAll(0.2)
        XCTAssertEqual(angle(m, .shoulderL), before)
    }

    func testHitReactionMapping() {
        XCTAssertEqual(HitReact.of(Moves.jab), .head)
        XCTAssertEqual(HitReact.of(Moves.bodyBlow), .gut)
        XCTAssertEqual(HitReact.of(Moves.roundhouse), .spin)
        XCTAssertEqual(HitReact.of(Moves.lowSweep), .trip)
        // Inner hits answer the blow; the finisher decides the ending.
        XCTAssertEqual(HitReact.of(Moves.smash), .crumple)
        XCTAssertEqual(HitReact.of(Moves.uppercut), .lift)
        XCTAssertEqual(HitReact.of(Moves.sideKick), .stagger)
        XCTAssertEqual(HitReact.finisher(Moves.smash), .slam)
        XCTAssertEqual(HitReact.finisher(Moves.uppercut), .launch)
        XCTAssertEqual(HitReact.finisher(Moves.sideKick), .blowAway)
        XCTAssertEqual(HitReact.side(Moves.jab), -HitReact.side(Moves.cross), "lead and rear hands land from opposite sides")
    }

    /// Knockdowns keep the defender stunned long enough to get back up.
    func testKnockdownStunCoversGetUp() {
        let b = BattleScreen(playerIDs: ["kai", "luna", "rook"], enemyIDs: ["nyx", "blaze", "ivy"], enemyLevel: 1, stage: 1)
        b.ui.frame = CGRect(x: 0, y: 0, width: 390, height: 844)
        b.build()
        b.started = true
        b.damageVariance = { 1 }
        b.roll = { _ in false }
        XCTAssertTrue(b.applyHit(from: b.player, power: 0.05, stun: 0.4, knock: 1.5, heavy: false, aiDodge: 0, react: .trip))
        XCTAssertGreaterThanOrEqual(b.enemy.current.stunUntil - b.now, HitReact.trip.minStun - 1e-6)
        XCTAssertEqual(b.enemy.current.model.animatorClipName, "trip")
    }

    /// Roll-out: every style's strikes play as 30 fps versions — hand-keyed where one exists, otherwise densified
    /// with the impact pose and frame untouched (hits stay in sync with the engine).
    func testThirtyFrameRollout() {
        XCTAssertEqual(ThirtyFrame.of(Moves.jab).keys.count, Moves.kaiJab.keys.count, "jab uses the hand-keyed version")
        for style in FightStyle.allCases {
            for c in style.strikes + style.finishers where ThirtyFrame.handKeyed[c.name] == nil {
                let d = ThirtyFrame.of(c)
                XCTAssertEqual(d.impact, c.impact, "\(c.name) impact frame unchanged")
                XCTAssertGreaterThanOrEqual(d.keys.count, c.keys.count + 2, "\(c.name) densified")
                let times = d.keys.map(\.t)
                XCTAssertEqual(times, times.sorted(), "\(c.name) keys in order")
                if let k = d.keys.first(where: { abs($0.t - d.impact) < 1e-6 }), let o = c.keys.first(where: { abs($0.t - c.impact) < 1e-6 }) {
                    for (j, v) in o.pose { XCTAssertEqual(k.pose[j] ?? .zero, v, "\(c.name) \(j) impact pose kept") }
                } else {
                    XCTFail("\(c.name) impact key missing")
                }
            }
        }
    }

    /// Hair / cloth spring bones: every procedural fighter has some; a sudden move swings them, and they settle back.
    func testSpringBonesSwingAndSettle() {
        let models = Roster.all.map { FighterModel(def: $0) }.filter { !$0.isImported }
        // Close-cropped fighters with no cape / coat / scarf have nothing to swing; everyone else does.
        XCTAssertGreaterThanOrEqual(models.filter { $0.springBoneCount >= 2 }.count * 4, models.count * 3, "most fighters have spring bones")
        let m = models.max { $0.springBoneCount < $1.springBoneCount }!
        step(m, 0.2)
        XCTAssertLessThan(m.springSwing, 0.02, "at rest")
        // Dash: accelerate the whole fighter forward over a few frames.
        for k in 0..<8 {
            m.root.simdPosition += SIMD3(0, 0, 0.05 * Float(k))
            m.animatorTick(1.0 / 60)
        }
        XCTAssertGreaterThan(m.springSwing, 0.05, "hair / cloth trails the dash")
        step(m, 2.0)
        XCTAssertLessThan(m.springSwing, 0.03, "settles back")
    }

    /// Imported rigs: hair / skirt / cape / VRM spring bones are found by name (body bones and bust bones excluded).
    func testImportedSecondaryBonesDetected() {
        let root = SCNNode()
        func bone(_ name: String, _ parent: SCNNode) -> SCNNode {
            let n = SCNNode()
            n.name = name
            parent.addChildNode(n)
            return n
        }
        let hips = bone("mixamorig:Hips", root)
        let head = bone("mixamorig:Head", hips)
        let arm = bone("mixamorig:LeftArm", hips)
        let hair = bone("J_Sec_Hair1_01", head)
        let hair2 = bone("J_Sec_Hair2_01", hair)
        _ = bone("J_Sec_Hair_end", hair2)
        _ = bone("J_Sec_L_Bust1", hips)
        let skirt = bone("Skirt_Front", hips)
        let cape = bone("Cape.001", hips)
        let found = Retargeter.secondaryBones(in: root, excluding: [arm])
        let names = found.map { $0.node.name ?? "" }
        XCTAssertEqual(Set(names), Set([hair.name!, hair2.name!, skirt.name!, cape.name!]))
        XCTAssertEqual(names.firstIndex(of: hair.name!)! < names.firstIndex(of: hair2.name!)!, true, "parents first")
        XCTAssertTrue(found.first { $0.node === hair }!.hair)
        XCTAssertFalse(found.first { $0.node === skirt }!.hair)
    }

    /// Imported hands curl into a fist: fingers bend towards the palm (the side the thumb sits on), the rest pose is
    /// restored at 0.
    func testImportedFingersCurlIntoPalm() {
        let root = SCNNode()
        func bone(_ name: String, _ parent: SCNNode, _ p: SIMD3<Float>) -> SCNNode {
            let n = SCNNode()
            n.name = name
            n.simdPosition = p
            parent.addChildNode(n)
            return n
        }
        let hand = bone("mixamorig:RightHand", root, .zero)
        let mid1 = bone("mixamorig:RightHandMiddle1", hand, SIMD3(0, 0.1, 0))
        let mid2 = bone("mixamorig:RightHandMiddle2", mid1, SIMD3(0, 0.04, 0))
        _ = bone("mixamorig:RightHandMiddle3", mid2, SIMD3(0, 0.03, 0))
        let idx1 = bone("mixamorig:RightHandIndex1", hand, SIMD3(0.025, 0.1, 0))
        _ = bone("mixamorig:RightHandIndex2", idx1, SIMD3(0, 0.04, 0))
        _ = bone("mixamorig:RightHandPinky1", hand, SIMD3(-0.03, 0.09, 0))
        _ = bone("mixamorig:RightHandThumb1", hand, SIMD3(0.03, 0.03, 0.03))     // palm faces +z
        let rig = Retargeter.fingerRig(hand: hand, in: root)
        XCTAssertGreaterThanOrEqual(rig.count, 5)
        let tip = mid2.childNodes[0]
        let before = tip.simdConvertPosition(.zero, to: root)
        for f in rig { f.node.simdOrientation = simd_quatf(angle: f.fist, axis: f.axis) * f.rest }
        let after = tip.simdConvertPosition(.zero, to: root)
        XCTAssertGreaterThan(after.z, before.z + 0.03, "fingertip curls towards the palm")
        XCTAssertLessThan(after.y, before.y, "and down from straight")
        for f in rig { f.node.simdOrientation = f.rest }
        XCTAssertEqual(simd_distance(tip.simdConvertPosition(.zero, to: root), before), 0, accuracy: 1e-5)
    }
}
