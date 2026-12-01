import QuartzCore
import BattleCore

/// English female voice-over for the fighters and the announcer (see Sounds/CREDITS.txt).
///
/// Spoken lines are per fighter (`vo_<fighterID>_<line>.wav`): each fighter has her own voice and script — intro,
/// tag-in, vanish taunt, power-up, her special's and ultimate's names, Rising Rush, finisher shouts, K.O. and victory
/// lines (generated with the Apache-2.0 Kokoro TTS model, written for this game). Wordless efforts and pain cries
/// are recorded CC0 performances (`vo_<0…2>_…`), one of three voices per fighter. Lines are throttled per side so
/// combos get a shout now and then, not on every blow.
@MainActor
enum VoiceLines {
    /// Priorities: a line cuts in only over a lower one on the same speaker.
    private enum P { static let effort = 1, hurt = 2, call = 3, big = 4, ko = 5 }

    struct Voice {
        let id: String      // fighter id: her own spoken lines
        let type: Int       // 0…2: which recorded voice does her efforts / pain cries
        let pitch: Float    // per-fighter offset for the shared recorded efforts
    }

    static func voice(for def: BattleCore.FighterDef) -> Voice {
        let i = FighterRoster.all.firstIndex { $0.id == def.id }
            ?? def.id.unicodeScalars.reduce(0) { $0 + Int($1.value) }
        let pitches: [Float] = [1.0, 1.06, 0.95]
        return Voice(id: def.id, type: i % 3, pitch: pitches[(i / 3) % 3])
    }

    private static var lastEffort: [Double] = [0, 0]
    private static var lastHurt: [Double] = [0, 0]
    private static var lastLine: [Double] = [0, 0]
    private static var now: Double { CACurrentMediaTime() }

    /// Both sides on the same recorded voice: nudge the opponent's pitch so the two don't sound identical.
    private static func pitch(_ v: Voice, side: Int, other: Voice?) -> Float {
        guard side == 1, let o = other, o.type == v.type, abs(o.pitch - v.pitch) < 0.04 else { return v.pitch }
        return v.pitch * 1.08
    }

    /// A recorded effort / pain sound in the fighter's assigned voice.
    private static func effort(_ line: String, _ v: Voice, side: Int, other: Voice?, priority: Int, volume: Float = 0.9) {
        Sound.shared.speak("\(v.type)_\(line)", channel: side, priority: priority,
                           pitch: pitch(v, side: side, other: other) * Float.random(in: 0.98...1.02), volume: volume * 0.8)
    }

    /// One of the fighter's own spoken lines (falls back to `fallback` effort if she has none).
    @discardableResult
    private static func line(_ key: String, _ v: Voice, side: Int, other: Voice?, priority: Int,
                             fallback: String? = nil, volume: Float = 1) -> Bool {
        if Sound.shared.speak("\(v.id)_\(key)", channel: side, priority: priority, volume: volume) {
            lastLine[side] = now
            return true
        }
        if let fallback { effort(fallback, v, side: side, other: other, priority: priority) }
        return false
    }

    /// Attack effort ("Hah!"): on a strike / rush start, at most every 0.7 s and not every time.
    static func attack(_ v: Voice, side: Int, other: Voice?, chance: Double = 0.65, strong: Bool = false) {
        guard now - lastEffort[side] > (strong ? 0.3 : 0.7), Double.random(in: 0...1) < (strong ? 1 : chance) else { return }
        lastEffort[side] = now
        effort("attack\(Int.random(in: 1...3))", v, side: side, other: other, priority: strong ? P.call : P.effort)
    }

    /// A card's finishing blow: sometimes a spoken finisher ("Take that!").
    static func finisher(_ v: Voice, side: Int, other: Voice?) {
        guard now - lastLine[side] > 3, Double.random(in: 0...1) < 0.45 else { return }
        lastEffort[side] = now
        line(Bool.random() ? "finish" : "finish2", v, side: side, other: other, priority: P.call)
    }

    /// Short exertion on a dash / jump.
    static func jump(_ v: Voice, side: Int, other: Voice?) {
        guard now - lastEffort[side] > 0.9, Double.random(in: 0...1) < 0.45 else { return }
        lastEffort[side] = now
        effort("jump\(Int.random(in: 1...3))", v, side: side, other: other, priority: P.effort, volume: 0.75)
    }

    /// Vanish: a taunt ("Too slow.") now and then, else a short effort.
    static func vanish(_ v: Voice, side: Int, other: Voice?) {
        if now - lastLine[side] > 4, Double.random(in: 0...1) < 0.6 {
            line("vanish", v, side: side, other: other, priority: P.call, fallback: "jump1")
        } else {
            jump(v, side: side, other: other)
        }
    }

    /// Pain cry on a heavy blow (finisher, launch, special hit).
    static func hurt(_ v: Voice, side: Int, other: Voice?, heavy: Bool) {
        guard now - lastHurt[side] > (heavy ? 0.45 : 0.9), heavy || Double.random(in: 0...1) < 0.35 else { return }
        lastHurt[side] = now
        effort("damaged\(Int.random(in: 1...3))", v, side: side, other: other, priority: P.hurt)
    }

    /// The special's / ultimate's name, shouted with the cut-in.
    static func special(_ v: Voice, side: Int, other: Voice?, ultimate: Bool) {
        line(ultimate ? "ult" : "special", v, side: side, other: other, priority: P.big, fallback: "attack3")
    }

    static func rush(_ v: Voice, side: Int, other: Voice?) {
        line("rush", v, side: side, other: other, priority: P.big, fallback: "attack3")
    }

    /// Powering up (support card).
    static func powerUp(_ v: Voice, side: Int, other: Voice?) {
        line("power", v, side: side, other: other, priority: P.call, fallback: "healed2")
    }

    static func ko(_ v: Voice, side: Int, other: Voice?) {
        if !line("ko", v, side: side, other: other, priority: P.ko) {
            Sound.shared.speak("\(v.type)_damaged\(Int.random(in: 1...3))", channel: side, priority: P.ko,
                               pitch: pitch(v, side: side, other: other) * 0.9, volume: 1)
        }
    }

    static func intro(_ v: Voice, side: Int) { line("intro", v, side: side, other: nil, priority: P.call) }
    static func tagIn(_ v: Voice, side: Int) { line("tag", v, side: side, other: nil, priority: P.big) }
    static func victory(_ v: Voice, side: Int) { line("win", v, side: side, other: nil, priority: P.ko) }

    // MARK: Announcer (Kenney female voice-over)

    static func announce(_ line: String, priority: Int = 3, volume: Float = 0.85) {
        Sound.shared.speak("ann_\(line)", channel: 2, priority: priority, volume: volume)
    }
}
