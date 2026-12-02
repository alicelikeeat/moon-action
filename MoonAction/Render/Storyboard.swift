import simd

/// Shot lists (分镜) for specials and ultimates on the hero-lock camera, built around the fighter casting the move —
/// the way anime fighting games stage a super: a few deliberate held shots joined by hard cuts (never a camera
/// swinging between targets), each with a slow dolly inside it, then an ease back to the gameplay camera.
///
/// Special (≈ 1.5–2 s):
///   1. Power close-up — low ¾-front angle on the caster's face and chest, pushing in through the cut-in banner.
///   2. Over-the-shoulder aim — behind the caster's shoulder, the target framed ahead (skipped when there's no time).
///   3. Profile two-shot — side-on, both fighters in frame, tracking towards the target through the hits.
///   4. Impact — tight on the target's face as the last blow lands, a little Dutch tilt.
/// Ultimate (≈ 2.5–3 s):
///   1. Power-up orbit — worm's-eye view circling the caster as the aura explodes.
///   2. Crane — rising high and wide behind her: the scale of what's coming.
///   3. Profile two-shot — the rush, side-on.
///   4. Reaction — on the target taking the blows, Dutch tilt.
///   5. Finisher — low behind the caster as the final strike / beam fires at the target.
///   6. Aftermath — wide on the target as it explodes.
@MainActor
enum Storyboard {
    struct Shot {
        let index: Int
        let pos: SIMD3<Float>
        let look: SIMD3<Float>
        let fov: Float
        let dutch: Float
    }

    /// Seconds to ease back onto the hero lock after the last shot.
    static let returnTime: Double = 0.45
    /// How long the board keeps running after the last hit (aftermath / impact hold).
    static let tail: Double = 0.55

    private static func smooth(_ x: Float) -> Float { let u = max(0, min(1, x)); return u * u * (3 - 2 * u) }

    static func shot(_ c: BattleCameraController.Context) -> Shot? {
        guard let side = c.boardSide, let first = c.boardTimes.first, let last = c.boardTimes.last else { return nil }
        let t = c.now
        let start = c.trackStart
        guard t >= start, t < last + tail else { return nil }
        // Where the models really are (render offsets included), not the engine's slots.
        let a = c.attackerRoot ?? (side == 0 ? c.player : c.enemy)
        let d = c.defenderRoot ?? (side == 0 ? c.enemy : c.player)
        var fw = d - a
        fw.y = 0
        fw = simd_length(fw) > 1e-3 ? simd_normalize(fw) : (side == 0 ? SIMD3(0, 0, 1) : SIMD3(0, 0, -1))
        // Screen-right of the attacker's line; the shots keep to one side so cuts never cross the axis.
        var sd = SIMD3<Float>(fw.z, 0, -fw.x)
        // Film from the side that faces the arena centre: the other side can be up against the wall, where the
        // arena clamp would drag the camera off its mark (empty frames, a limb filling the lens).
        let midXZ = SIMD3<Float>((a.x + d.x) / 2, 0, (a.z + d.z) / 2)
        if simd_dot(sd, -midXZ) < 0 { sd = -sd }
        let ac = c.attackerChest.y > 0.1 ? c.attackerChest : a + SIMD3(0, 1.1, 0)
        let dc = c.defenderChest.y > 0.1 ? c.defenderChest : d + SIMD3(0, 1.1, 0)
        let gap = max(1.2, simd_length(SIMD2(d.x - a.x, d.z - a.z)))
        let mid = (a + d) / 2

        func u(_ from: Double, _ to: Double) -> Float { to > from ? smooth(Float((t - from) / (to - from))) : 1 }

        // Shot builders.
        func powerFront(_ i: Int, _ from: Double, _ to: Double) -> Shot {
            let k = u(from, to)
            // Mostly from the side (never past the target when they're close): ¾ front, pushing in.
            let pos = ac + fw * min(1.6, gap * 0.4) + sd * (3.0 - 0.6 * k) + SIMD3(0, -0.45 + 0.1 * k, 0)
            return Shot(index: i, pos: pos, look: ac + SIMD3(0, 0.05, 0), fov: 44 - 4 * k, dutch: -4)
        }
        func overShoulder(_ i: Int, _ from: Double, _ to: Double) -> Shot {
            let k = u(from, to)
            let pos = ac - fw * (3.0 - 0.3 * k) + sd * 1.3 + SIMD3(0, 0.7, 0)
            return Shot(index: i, pos: pos, look: dc + SIMD3(0, -0.1, 0), fov: 44 - 3 * k, dutch: 0)
        }
        // Two-shot. The screen is portrait (~23° across): side-on only fits both fighters when they're close; at
        // range, frame along their line instead — high ¾ behind the caster, the target ahead, dollying in.
        func profile(_ i: Int, _ from: Double, _ to: Double) -> Shot {
            let k = u(from, to)
            if gap < 3 {
                let out = max(5.0, 2.5 * (gap + 1.4))
                let pos = mid + sd * out + fw * (-0.4 + 0.8 * k) + SIMD3(0, 1.45, 0)
                return Shot(index: i, pos: pos, look: mid + fw * (0.3 * k) + SIMD3(0, 1.0, 0), fov: 48, dutch: 0)
            }
            let pos = a - fw * (3.4 - 1.0 * k) + sd * 1.7 + SIMD3(0, 2.3, 0)
            return Shot(index: i, pos: pos, look: a + (d - a) * 0.6 + SIMD3(0, 0.9, 0), fov: 50, dutch: 0)
        }
        func impact(_ i: Int, _ from: Double, _ to: Double) -> Shot {
            let k = u(from, to)
            // From the side of the target, slightly towards the attacker but never between them.
            let pos = dc + sd * (2.9 + 0.4 * k) - fw * min(0.7, gap * 0.3) + SIMD3(0, 0.1 - 0.15 * k, 0)
            return Shot(index: i, pos: pos, look: dc, fov: 42 + 4 * k, dutch: 7)
        }
        func orbit(_ i: Int, _ from: Double, _ to: Double) -> Shot {
            let k = u(from, to)
            let ang = 1.0 + 1.0 * k                        // side-front round to side-back (never through the target)
            let dir = fw * cos(ang) + sd * sin(ang)
            let pos = a + dir * 4.8 + SIMD3(0, 0.9, 0)
            return Shot(index: i, pos: pos, look: ac + SIMD3(0, -0.1, 0), fov: 48, dutch: -5)
        }
        func crane(_ i: Int, _ from: Double, _ to: Double) -> Shot {
            let k = u(from, to)
            let pos = a - fw * (3.2 + 0.8 * k) + sd * 2.2 + SIMD3(0, 2.6 + 2.4 * k, 0)
            return Shot(index: i, pos: pos, look: ac + fw * (1.2 + 1.2 * k), fov: 50, dutch: 0)
        }
        func finisher(_ i: Int, _ from: Double, _ to: Double) -> Shot {
            let k = u(from, to)
            let pos = a - fw * (2.8 + 0.4 * k) - sd * 1.3 + SIMD3(0, 0.9, 0)
            return Shot(index: i, pos: pos, look: dc + SIMD3(0, 0.1, 0), fov: 46 + 3 * k, dutch: 4)
        }
        func aftermath(_ i: Int, _ from: Double, _ to: Double) -> Shot {
            let k = u(from, to)
            let pos = d + sd * (3.4 + 0.8 * k) - fw * 2.2 + SIMD3(0, 1.3 + 0.4 * k, 0)
            return Shot(index: i, pos: pos, look: d + SIMD3(0, 0.9, 0), fov: 50, dutch: 0)
        }

        if c.boardUltimate {
            let times = c.boardTimes
            let n = times.count
            let powerEnd = min(first - 0.05, start + 0.8)
            let mid1 = times[min(n - 1, max(0, n / 2 - 1))]
            let finStart = n >= 3 ? times[n - 2] - 0.05 : last - 0.25
            if t < powerEnd { return orbit(0, start, powerEnd) }
            if t < first { return crane(1, powerEnd, first) }
            if t < mid1 { return profile(2, first, mid1) }
            if t < finStart { return impact(3, mid1, finStart) }
            if t < last { return finisher(4, finStart, last) }
            return aftermath(5, last, last + tail)
        }
        // Staged specials where the caster blinks round / leaps over the target (Nyx, Rook): no shot can sit near
        // her, so after the power close-up hold one high, wide, slowly orbiting shot centred on the target.
        if c.boardStaged {
            func arena(_ i: Int, _ from: Double, _ to: Double) -> Shot {
                let k = u(from, to)
                let ang = 0.9 + 0.5 * k
                let dir = -fw * cos(ang) + sd * sin(ang)
                let pos = d + dir * 6.2 + SIMD3(0, 3.4, 0)
                return Shot(index: i, pos: pos, look: d + SIMD3(0, 1.2, 0), fov: 52, dutch: 0)
            }
            let powerEnd = min(first - 0.05, start + 0.6)
            if t < powerEnd { return powerFront(0, start, powerEnd) }
            return arena(1, powerEnd, last + tail)
        }
        let aimStart = first - 0.28
        let hasAim = aimStart > start + 0.35
        let impactStart = max(first, last - 0.16)
        if t < (hasAim ? aimStart : first) { return powerFront(0, start, hasAim ? aimStart : first) }
        if hasAim, t < first { return overShoulder(1, aimStart, first) }
        if t < impactStart { return profile(2, first, impactStart) }
        return impact(3, impactStart, last + tail)
    }
}
