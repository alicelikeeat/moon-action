import QuartzCore
import BattleCore

/// English female voice-over for the fighters and the announcer (CC0 recordings, see Sounds/CREDITS.txt).
///
/// Three recorded voices (`vo_0_…`, `vo_1_…`, `vo_2_…`) are shared across the roster; each fighter gets one of them
/// plus her own small pitch offset so neighbours in the roster sound different, and her own shouted move names for
/// her special and ultimate. Lines are throttled per side so combos get a grunt now and then, not on every blow.
@MainActor
enum VoiceLines {
    /// Priorities: a line cuts in only over a lower one on the same speaker.
    private enum P { static let effort = 1, hurt = 2, call = 3, big = 4, ko = 5 }

    struct Voice {
        let type: Int       // 0…2: which recorded voice
        let pitch: Float    // per-fighter offset
        let special: String // shouted when the special fires
        let ultimate: String
    }

    /// (special, ultimate) move-name shouts per fighter; others fall back to their element.
    private static let shouts: [String: (String, String)] = [
        "kross": ("burn", "hellstorm"), "sephi": ("freeze", "blizzard"), "kai": ("fire", "hellstorm"),
        "nova": ("hex", "cyclone"), "lan": ("wind", "tornado"), "sera": ("aqua", "cyclone"),
        "nyx": ("curse", "corruption"), "rook": ("twister", "tornado"), "orion": ("ice", "blizzard"),
        "ivy": ("twister", "cyclone"),
    ]

    private static func elementShouts(_ e: BattleCore.Element) -> (String, String) {
        switch e {
        case .red: return ("fire", "hellstorm")
        case .yel: return ("hex", "cyclone")
        case .pur: return ("curse", "corruption")
        case .grn: return ("wind", "tornado")
        case .blu: return ("ice", "blizzard")
        case .lgt: return ("aqua", "cyclone")
        }
    }

    static func voice(for def: BattleCore.FighterDef) -> Voice {
        let i = FighterRoster.all.firstIndex { $0.id == def.id }
            ?? def.id.unicodeScalars.reduce(0) { $0 + Int($1.value) }
        let pitches: [Float] = [1.0, 1.06, 0.95]
        let s = shouts[def.id] ?? elementShouts(def.element)
        return Voice(type: i % 3, pitch: pitches[(i / 3) % 3], special: s.0, ultimate: s.1)
    }

    private static var lastEffort: [Double] = [0, 0]
    private static var lastHurt: [Double] = [0, 0]
    private static var now: Double { CACurrentMediaTime() }

    /// Both sides on the same recorded voice: nudge the opponent's pitch so the two don't sound identical.
    private static func pitch(_ v: Voice, side: Int, other: Voice?) -> Float {
        guard side == 1, let o = other, o.type == v.type, abs(o.pitch - v.pitch) < 0.04 else { return v.pitch }
        return v.pitch * 1.08
    }

    private static func say(_ line: String, _ v: Voice, side: Int, other: Voice?, priority: Int, volume: Float = 0.9) {
        Sound.shared.speak("\(v.type)_\(line)", channel: side, priority: priority,
                           pitch: pitch(v, side: side, other: other) * Float.random(in: 0.98...1.02), volume: volume * 0.8)
    }

    /// Attack effort ("Hah!"): on a strike / rush start, at most every 0.7 s and not every time.
    static func attack(_ v: Voice, side: Int, other: Voice?, chance: Double = 0.65, strong: Bool = false) {
        guard now - lastEffort[side] > (strong ? 0.3 : 0.7), Double.random(in: 0...1) < (strong ? 1 : chance) else { return }
        lastEffort[side] = now
        say("attack\(Int.random(in: 1...3))", v, side: side, other: other, priority: strong ? P.call : P.effort)
    }

    /// Short exertion on a dash / vanish / jump.
    static func jump(_ v: Voice, side: Int, other: Voice?) {
        guard now - lastEffort[side] > 0.9, Double.random(in: 0...1) < 0.45 else { return }
        lastEffort[side] = now
        say("jump\(Int.random(in: 1...3))", v, side: side, other: other, priority: P.effort, volume: 0.75)
    }

    /// Pain cry on a heavy blow (finisher, launch, special hit).
    static func hurt(_ v: Voice, side: Int, other: Voice?, heavy: Bool) {
        guard now - lastHurt[side] > (heavy ? 0.45 : 0.9), heavy || Double.random(in: 0...1) < 0.35 else { return }
        lastHurt[side] = now
        say("damaged\(Int.random(in: 1...3))", v, side: side, other: other, priority: P.hurt)
    }

    /// Move name shouted with the cut-in.
    static func special(_ v: Voice, side: Int, other: Voice?, ultimate: Bool) {
        say(ultimate ? v.ultimate : v.special, v, side: side, other: other, priority: P.big, volume: 1)
    }

    /// Powering up (support card / transformation).
    static func powerUp(_ v: Voice, side: Int, other: Voice?) {
        say("healed2", v, side: side, other: other, priority: P.call)
    }

    static func ko(_ v: Voice, side: Int, other: Voice?) {
        Sound.shared.speak("\(v.type)_damaged\(Int.random(in: 1...3))", channel: side, priority: P.ko,
                           pitch: pitch(v, side: side, other: other) * 0.9, volume: 1)
    }

    // MARK: Announcer (Kenney female voice-over)

    static func announce(_ line: String, priority: Int = 3, volume: Float = 0.85) {
        Sound.shared.speak("ann_\(line)", channel: 2, priority: priority, volume: volume)
    }
}
