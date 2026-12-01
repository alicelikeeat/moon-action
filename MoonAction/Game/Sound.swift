import AVFoundation
import AudioToolbox
import QuartzCore

/// Sound effects: recorded CC0 sounds — punches / kicks from the "37 hits/punches" pack (Independent.nu), swings from
/// "battle sound effects", big energy impacts from lentikula's spell impacts, energy / explosions / UI from Kenney
/// (see MoonAction/Sounds/CREDITS.txt); only the vanish stays synthesized.
enum SFX: CaseIterable {
    case hit, heavy, blast, beam, dodge, card, ko, charge, ui, explode, ultimate
    case whoosh, crack, thud, slap, zap, boom
    /// Element hit layers (synthesized for this game, shipped as sfx_el<Name>_<n>.wav).
    case elFire, elThunder, elVoid, elWind, elIce, elStar
}

/// Synthesized SFX through AVAudioEngine.
///
/// Sound design: every effect is built from layers the way recorded game SFX are — a short transient click, a
/// pitch-dropping body, a filtered-noise tail and (for impacts) a sub thump — using band-limited noise (RBJ biquad
/// filters on white / pink / brown noise), swept oscillators and soft saturation, at 44.1 kHz. Three variants of
/// each sound are generated and round-robined with a small random pitch, so repeats never sound machine-gunned.
///
/// Mix: voices (16, oldest stolen when all busy) → varispeed (per-card pitch) → bus → reverb (short room) →
/// dynamics processor (compression / limiting so stacked hits don't clip) → output.
@MainActor
final class Sound {
    static let shared = Sound()
    private let engine = AVAudioEngine()
    private var buffers: [SFX: [AVAudioPCMBuffer]] = [:]
    private var variant: [SFX: Int] = [:]
    private struct Voice {
        let player: AVAudioPlayerNode
        let speed: AVAudioUnitVarispeed
        var busyUntil: Double = 0
        var startedAt: Double = 0
    }
    private var voices: [Voice] = []
    private var running = false
    private struct Speaker {
        let player: AVAudioPlayerNode
        let speed: AVAudioUnitVarispeed
        var busyUntil: Double = 0
        var priority = 0
    }
    private var speakers: [Speaker] = []
    private var voCache: [String: AVAudioPCMBuffer] = [:]
    private var voFormat: AVAudioFormat?
    var voiceEnabled = true
    private var clock: Double { CACurrentMediaTime() }
    var enabled = true

    static let rate = 44_100
    static let variants = 3

    private init() {
        guard let format = AVAudioFormat(standardFormatWithSampleRate: Double(Sound.rate), channels: 1) else { return }
        for s in SFX.allCases {
            // Recorded sounds first (Kenney CC0 packs, bundled as sfx_<name>_<n>.wav); synthesis only where none ship.
            let recorded = Sound.loadRecorded(s, format: format)
            if !recorded.isEmpty {
                buffers[s] = recorded
                continue
            }
            var list: [AVAudioPCMBuffer] = []
            for v in 0..<Sound.variants {
                let samples = Sound.synth(s, variant: v)
                guard let buf = AVAudioPCMBuffer(pcmFormat: format, frameCapacity: AVAudioFrameCount(samples.count)),
                      let ch = buf.floatChannelData?[0] else { continue }
                let gain = Sound.volume(s)
                for (i, x) in samples.enumerated() { ch[i] = x * gain }
                buf.frameLength = AVAudioFrameCount(samples.count)
                list.append(buf)
            }
            buffers[s] = list
        }
        // Mix chain.
        let bus = AVAudioMixerNode()
        let reverb = AVAudioUnitReverb()
        reverb.loadFactoryPreset(.mediumRoom)
        reverb.wetDryMix = 14
        let dyn = AVAudioUnitEffect(audioComponentDescription: AudioComponentDescription(
            componentType: kAudioUnitType_Effect, componentSubType: kAudioUnitSubType_DynamicsProcessor,
            componentManufacturer: kAudioUnitManufacturer_Apple, componentFlags: 0, componentFlagsMask: 0))
        for n in [bus, reverb, dyn] as [AVAudioNode] { engine.attach(n) }
        let stereo = engine.mainMixerNode.outputFormat(forBus: 0)
        engine.connect(bus, to: reverb, format: stereo)
        engine.connect(reverb, to: dyn, format: stereo)
        engine.connect(dyn, to: engine.mainMixerNode, format: stereo)
        let au = dyn.audioUnit
        AudioUnitSetParameter(au, kDynamicsProcessorParam_Threshold, kAudioUnitScope_Global, 0, -14, 0)
        AudioUnitSetParameter(au, kDynamicsProcessorParam_HeadRoom, kAudioUnitScope_Global, 0, 6, 0)
        AudioUnitSetParameter(au, kDynamicsProcessorParam_AttackTime, kAudioUnitScope_Global, 0, 0.002, 0)
        AudioUnitSetParameter(au, kDynamicsProcessorParam_ReleaseTime, kAudioUnitScope_Global, 0, 0.09, 0)
        AudioUnitSetParameter(au, kDynamicsProcessorParam_OverallGain, kAudioUnitScope_Global, 0, 4, 0)
        for _ in 0..<16 {
            let p = AVAudioPlayerNode(), v = AVAudioUnitVarispeed()
            engine.attach(p)
            engine.attach(v)
            engine.connect(p, to: v, format: format)
            engine.connect(v, to: bus, format: format)
            voices.append(Voice(player: p, speed: v))
        }
        // Voice-over: one channel per fighter side plus the announcer, so a fighter never talks over herself.
        for _ in 0..<3 {
            let p = AVAudioPlayerNode(), v = AVAudioUnitVarispeed()
            engine.attach(p)
            engine.attach(v)
            engine.connect(p, to: v, format: format)
            engine.connect(v, to: bus, format: format)
            speakers.append(Speaker(player: p, speed: v))
        }
        voFormat = format
        try? AVAudioSession.sharedInstance().setCategory(.ambient, options: [.mixWithOthers])
        start()
        NotificationCenter.default.addObserver(forName: .AVAudioEngineConfigurationChange, object: engine, queue: .main) { _ in
            Task { @MainActor in Sound.shared.start() }
        }
    }

    /// Load `sfx_<name>_0…7.wav` from the bundle into PCM buffers in the voices' format (scaled by the mix volume).
    private static func loadRecorded(_ s: SFX, format: AVAudioFormat) -> [AVAudioPCMBuffer] {
        var out: [AVAudioPCMBuffer] = []
        let gain = recordedVolume(s)
        for i in 0..<8 {
            guard let url = Bundle.main.url(forResource: "sfx_\(s)_\(i)", withExtension: "wav"),
                  let file = try? AVAudioFile(forReading: url),
                  let src = AVAudioPCMBuffer(pcmFormat: file.processingFormat, frameCapacity: AVAudioFrameCount(file.length)),
                  (try? file.read(into: src)) != nil else { continue }
            // Files are 44.1 kHz mono; copy the first channel into the voices' format.
            guard let dst = AVAudioPCMBuffer(pcmFormat: format, frameCapacity: src.frameLength),
                  let a = src.floatChannelData?[0], let b = dst.floatChannelData?[0] else { continue }
            for k in 0..<Int(src.frameLength) { b[k] = a[k] * gain }
            dst.frameLength = src.frameLength
            out.append(dst)
        }
        return out
    }

    /// Mix balance for the recorded set (files are normalised to −1 dBFS).
    private static func recordedVolume(_ s: SFX) -> Float {
        switch s {
        case .ui, .card: return 0.3
        case .charge: return 0.35
        case .beam: return 0.5
        case .hit, .crack, .slap: return 0.6
        case .whoosh: return 0.42
        case .elFire, .elWind, .elIce, .elStar: return 0.42
        case .elThunder, .elVoid: return 0.34
        case .zap, .blast: return 0.45
        default: return 0.65
        }
    }

    func start() {
        guard !engine.isRunning else { running = true; return }
        engine.prepare()
        running = (try? engine.start()) != nil
    }

    static func play(_ s: SFX, pitch: Float = 1, volume: Float = 1) { shared.play(s, pitch: pitch, volume: volume) }

    /// `pitch` (0.5…2) shifts pitch and speed together; per-card signatures use it for their own voice.
    func play(_ s: SFX, pitch: Float = 1, volume: Float = 1) {
        guard enabled, let list = buffers[s], !list.isEmpty else { return }
        if !engine.isRunning { start() }
        guard running, !voices.isEmpty else { return }
        // Round-robin variant + a little random pitch so repeats differ.
        let i = (variant[s] ?? 0) % list.count
        variant[s] = i + 1
        let buf = list[i]
        let rate = max(0.5, min(2, pitch * Float.random(in: 0.97...1.03)))
        // A free voice, else steal the one that started longest ago (never cut a fresh sound).
        let now = clock
        let vi = voices.indices.first { voices[$0].busyUntil <= now }
            ?? voices.indices.min { voices[$0].startedAt < voices[$1].startedAt }!
        let v = voices[vi]
        v.speed.rate = rate
        v.player.volume = max(0, min(1, volume))
        v.player.stop()
        v.player.scheduleBuffer(buf, at: nil, options: [], completionHandler: nil)
        v.player.play()
        voices[vi].startedAt = now
        voices[vi].busyUntil = now + Double(buf.frameLength) / Double(Sound.rate) / Double(rate) + 0.05
    }

    private static func volume(_ s: SFX) -> Float {
        switch s {
        case .ui, .card: return 0.35
        case .whoosh, .dodge: return 0.4
        case .charge: return 0.35
        case .beam, .ultimate, .explode, .ko: return 0.6
        default: return 0.55
        }
    }

    // MARK: - DSP building blocks

    /// Deterministic noise source (variants differ by seed).
    private struct Noise {
        var s: UInt64
        var b0: Float = 0, b1: Float = 0, b2: Float = 0, brown: Float = 0
        init(seed: UInt64) { s = seed &* 0x9E3779B97F4A7C15 | 1 }
        mutating func white() -> Float {
            s ^= s << 13; s ^= s >> 7; s ^= s << 17
            return Float(Int64(bitPattern: s) % 1_000_000) / 1_000_000
        }
        /// Paul Kellet's economy pink filter.
        mutating func pink() -> Float {
            let w = white()
            b0 = 0.99765 * b0 + w * 0.0990460
            b1 = 0.96300 * b1 + w * 0.2965164
            b2 = 0.57000 * b2 + w * 1.0526913
            return (b0 + b1 + b2 + w * 0.1848) * 0.2
        }
        mutating func brownNoise() -> Float {
            brown = (brown + 0.02 * white()) / 1.02
            return brown * 3.5
        }
    }

    /// RBJ biquad with per-sample-updatable cutoff.
    private struct Biquad {
        enum Kind { case low, high, band }
        let kind: Kind
        var q: Float
        var b0: Float = 1, b1: Float = 0, b2: Float = 0, a1: Float = 0, a2: Float = 0
        var x1: Float = 0, x2: Float = 0, y1: Float = 0, y2: Float = 0

        init(_ kind: Kind, _ freq: Float, q: Float = 0.707) {
            self.kind = kind
            self.q = q
            set(freq)
        }

        mutating func set(_ freq: Float) {
            let f = max(20, min(Float(Sound.rate) * 0.45, freq))
            let w = 2 * Float.pi * f / Float(Sound.rate)
            let cw = cos(w), alpha = sin(w) / (2 * q)
            let a0 = 1 + alpha
            switch kind {
            case .low:
                b0 = (1 - cw) / 2 / a0; b1 = (1 - cw) / a0; b2 = b0
            case .high:
                b0 = (1 + cw) / 2 / a0; b1 = -(1 + cw) / a0; b2 = b0
            case .band:
                b0 = alpha / a0; b1 = 0; b2 = -alpha / a0
            }
            a1 = -2 * cw / a0
            a2 = (1 - alpha) / a0
        }

        mutating func run(_ x: Float) -> Float {
            let y = b0 * x + b1 * x1 + b2 * x2 - a1 * y1 - a2 * y2
            x2 = x1; x1 = x
            y2 = y1; y1 = y
            return y
        }
    }

    /// Phase-accumulating oscillator (so frequency sweeps stay continuous).
    private struct Osc {
        var phase: Float = 0
        mutating func sine(_ f: Float) -> Float {
            phase += f / Float(Sound.rate)
            phase -= floor(phase)
            return sin(2 * Float.pi * phase)
        }
        mutating func saw(_ f: Float) -> Float {
            phase += f / Float(Sound.rate)
            phase -= floor(phase)
            return 2 * phase - 1
        }
    }

    private static func expDecay(_ t: Float, _ tau: Float) -> Float { exp(-t / tau) }
    private static func attack(_ t: Float, _ a: Float) -> Float { min(1, t / max(1e-4, a)) }
    /// Exponential sweep from f0 to f1 with time constant tau.
    private static func sweep(_ t: Float, _ f0: Float, _ f1: Float, _ tau: Float) -> Float { f1 + (f0 - f1) * exp(-t / tau) }
    private static func sat(_ x: Float, _ drive: Float) -> Float { tanh(x * drive) / tanh(drive) }

    /// Render `dur` seconds with a per-sample closure; then trim DC, apply a 3 ms fade-in/out, normalise to −1 dBFS.
    private static func render(_ dur: Float, _ body: (Float, Int) -> Float) -> [Float] {
        let n = Int(dur * Float(rate))
        var out = [Float](repeating: 0, count: n)
        for i in 0..<n { out[i] = body(Float(i) / Float(rate), i) }
        var hp = Biquad(.high, 25)
        for i in 0..<n { out[i] = hp.run(out[i]) }
        let fade = min(n / 4, Int(0.003 * Float(rate)))
        for i in 0..<fade {
            let k = Float(i) / Float(max(1, fade))
            out[i] *= k
            out[n - 1 - i] *= k
        }
        let peak = out.reduce(Float(0)) { max($0, abs($1)) }
        if peak > 0 {
            let g: Float = 0.89 / peak
            for i in 0..<n { out[i] *= g }
        }
        return out
    }

    // MARK: - Sound design

    // swiftlint:disable:next function_body_length cyclomatic_complexity
    private static func synth(_ s: SFX, variant v: Int) -> [Float] {
        var nz = Noise(seed: UInt64(17 + v * 7919 + SFX.allCases.firstIndex(of: s)! * 104_729))
        let j: Float = 1 + Float(v - 1) * 0.06            // ±6 % variant detune
        var o1 = Osc(), o2 = Osc(), o3 = Osc()
        switch s {
        case .hit:
            // Light punch: click + short pitch-dropping body + slap of band noise.
            var bp = Biquad(.band, 1400 * j, q: 1.1), hp = Biquad(.high, 3000)
            return render(0.18) { t, _ in
                let click = hp.run(nz.white()) * expDecay(t, 0.004) * 0.9
                let body = o1.sine(sweep(t, 190 * j, 70, 0.035)) * expDecay(t, 0.05)
                let slap = bp.run(nz.white()) * expDecay(t, 0.028) * 1.6
                return sat(click + body * 0.9 + slap, 1.8)
            }
        case .heavy:
            // Heavy hit: crack + sub thump + crunchy low-passed noise body.
            var hp = Biquad(.high, 2500), lp = Biquad(.low, 1200), crunch = Biquad(.band, 2400 * j, q: 0.9)
            return render(0.5) { t, _ in
                let click = hp.run(nz.white()) * expDecay(t, 0.006)
                let sub = o1.sine(sweep(t, 120 * j, 42, 0.07)) * expDecay(t, 0.16) * 1.2
                lp.set(sweep(t, 1400, 180, 0.08))
                let body = lp.run(nz.white()) * expDecay(t, 0.13) * 1.4
                let cr = crunch.run(nz.white()) * expDecay(t, 0.022) * 1.2
                return sat(click + sub + body + cr, 2.4)
            }
        case .thud:
            // Body blow: deep, muffled.
            var lp = Biquad(.low, 450 * j)
            return render(0.32) { t, _ in
                let sub = o1.sine(sweep(t, 100 * j, 45, 0.05)) * expDecay(t, 0.1) * 1.2
                let body = lp.run(nz.brownNoise()) * expDecay(t, 0.07) * 1.3
                let click = nz.white() * expDecay(t, 0.0025) * 0.4
                return sat(sub + body + click, 1.6)
            }
        case .crack:
            // Knuckle snap: bright, very short.
            var hp = Biquad(.high, 2600 * j), bp = Biquad(.band, 1800 * j, q: 1.4)
            return render(0.15) { t, _ in
                let snap = hp.run(nz.white()) * expDecay(t, 0.011) * 1.2
                let ring = bp.run(nz.white()) * expDecay(t, 0.03)
                let knock = o1.sine(sweep(t, 320, 120, 0.02)) * expDecay(t, 0.03) * 0.5
                return sat(snap + ring + knock, 1.8)
            }
        case .slap:
            var bp = Biquad(.band, 1000 * j, q: 0.8), hp = Biquad(.high, 3200)
            return render(0.15) { t, _ in
                let body = bp.run(nz.white()) * expDecay(t, 0.03) * 1.5
                let top = hp.run(nz.white()) * expDecay(t, 0.01) * 0.8
                return sat(body + top, 1.5)
            }
        case .whoosh:
            // Swing: band noise whose centre rises then falls (passing air), bell envelope.
            var bp = Biquad(.band, 600, q: 1.6), lp = Biquad(.low, 3000)
            let dur: Float = 0.26
            return render(dur) { t, _ in
                let p = t / dur
                bp.set((450 + 2000 * sin(Float.pi * p)) * j)
                let env = pow(sin(Float.pi * min(1, p * 1.15)), 2)
                return lp.run(bp.run(nz.pink() * 3)) * env * 1.6
            }
        case .dodge:
            // Vanish: rising airy sweep that cuts off, with a faint shimmer.
            var hp = Biquad(.high, 800, q: 1.2)
            let dur: Float = 0.32
            return render(dur) { t, _ in
                let p = t / dur
                hp.set((700 + 5000 * p * p) * j)
                let env = p < 0.8 ? pow(p / 0.8, 1.5) : max(0, 1 - (p - 0.8) / 0.2)
                let air = hp.run(nz.white()) * env
                let shimmer = o1.sine(1200 + 2400 * p) * env * 0.12
                return air + shimmer
            }
        case .blast:
            // Ki shot: bright energy chirp through a closing low-pass + thump + hiss.
            var lp = Biquad(.low, 3000, q: 1.2), bp = Biquad(.band, 1600 * j, q: 1.0)
            return render(0.38) { t, _ in
                lp.set(sweep(t, 4000, 500, 0.08))
                let tone = lp.run(o1.saw(sweep(t, 760 * j, 170, 0.06)) * 0.6 + o2.saw(sweep(t, 765 * j, 172, 0.06)) * 0.4)
                let thump = o3.sine(sweep(t, 140, 60, 0.03)) * expDecay(t, 0.05) * 0.8
                let hiss = bp.run(nz.white()) * expDecay(t, 0.06) * 0.7
                return sat((tone * expDecay(t, 0.12) + thump + hiss) * attack(t, 0.003), 1.7)
            }
        case .zap:
            // Electric: chopped FM buzz + random crackle spikes.
            var hp = Biquad(.high, 2000)
            return render(0.32) { t, _ in
                let fm = o1.sine(1150 * j + 380 * o2.sine(57))
                let chop: Float = o3.sine(31) > -0.2 ? 1 : 0.25
                let spike: Float = nz.white() > 0.93 ? 1 : 0
                let crackle = hp.run(nz.white() * spike * 3)
                return sat((fm * 0.55 * chop + crackle * 0.6) * expDecay(t, 0.12) * attack(t, 0.002), 1.6)
            }
        case .boom:
            // Energy cannon: sub drop + closing noise + saw growl.
            var lp = Biquad(.low, 1200), lp2 = Biquad(.low, 900)
            return render(0.7) { t, _ in
                let sub = o1.sine(sweep(t, 80 * j, 34, 0.12)) * expDecay(t, 0.25) * 1.2
                lp.set(sweep(t, 1500, 160, 0.15))
                let roar = lp.run(nz.white()) * expDecay(t, 0.22) * 1.4
                let growl = lp2.run(o2.saw(sweep(t, 300 * j, 85, 0.1))) * expDecay(t, 0.18) * 0.6
                return sat(sub + roar + growl, 2.2)
            }
        case .explode:
            // Explosion: crack → sub hit → long brown rumble with crackles.
            var hp = Biquad(.high, 3000), lp = Biquad(.low, 600), pop = Biquad(.low, 2500)
            return render(1.3) { t, _ in
                let crack = hp.run(nz.white()) * expDecay(t, 0.008) * 1.2
                let sub = o1.sine(sweep(t, 64 * j, 28, 0.18)) * expDecay(t, 0.35) * 1.3
                lp.set(sweep(t, 700, 110, 0.4))
                let rumble = lp.run(nz.brownNoise()) * expDecay(t, 0.5) * 2.2
                let spike: Float = nz.white() > 0.985 ? 1 : 0
                let crackles = pop.run(nz.white() * spike * 2) * expDecay(t, 0.4)
                return sat(crack + sub + rumble + crackles, 2.0)
            }
        case .beam:
            // Beam: sustained detuned saw choir through a wobbling low-pass + high hiss; swell in, fade out.
            var lp = Biquad(.low, 1600, q: 1.4), hiss = Biquad(.band, 3200, q: 0.7)
            let dur: Float = 1.3
            return render(dur) { t, _ in
                let p = t / dur
                lp.set(1500 + 700 * sin(2 * Float.pi * 5.5 * t))
                let choir = lp.run(o1.saw(110 * j) + o2.saw(111.6 * j) + o3.saw(109.2 * j)) * 0.45
                let h = hiss.run(nz.white()) * 0.35
                let env = attack(t, 0.06) * (p > 0.75 ? max(0, (1 - p) / 0.25) : 1)
                return sat((choir + h) * env, 1.5)
            }
        case .ultimate:
            // Ultimate cut-in: rising riser (noise + harmonic chirp) into a bright crash.
            var hp = Biquad(.high, 500), crash = Biquad(.high, 2500)
            let dur: Float = 1.4
            return render(dur) { t, _ in
                let p = t / dur
                let rise = min(1, p / 0.7)
                hp.set(400 + 5000 * rise * rise)
                let riser = hp.run(nz.white()) * rise * 0.6
                let f = 180 + 700 * rise * rise
                let tone = (o1.sine(f * j) + o2.sine(f * 1.5 * j) * 0.5 + o3.sine(f * 2 * j) * 0.3) * rise * 0.45
                let hitT = max(0, t - 0.98)
                let hitEnv: Float = t >= 0.98 ? expDecay(hitT, 0.18) : 0
                let c = crash.run(nz.white()) * hitEnv * 1.3
                let out: Float = p < 0.7 ? riser + tone : (riser + tone) * max(0, 1 - (p - 0.7) / 0.05) + c
                return sat(out, 1.6)
            }
        case .charge:
            // Ki charge: saw rising through an opening low-pass + noise riser, fast tremolo.
            var lp = Biquad(.low, 400, q: 1.5), hp = Biquad(.high, 1500)
            let dur: Float = 0.65
            return render(dur) { t, _ in
                let p = t / dur
                lp.set(400 + 3200 * p)
                let tone = lp.run(o1.saw((110 + 330 * p) * j) + o2.saw((111 + 333 * p) * j)) * 0.5
                let air = hp.run(nz.white()) * p * 0.35
                let trem = 0.75 + 0.25 * o3.sine(18)
                return sat((tone + air) * trem * sin(Float.pi * min(1, p * 1.05)), 1.4)
            }
        case .ko:
            // KO: heavy impact + falling tone + rumble.
            var lp = Biquad(.low, 500), hp = Biquad(.high, 2500)
            return render(1.1) { t, _ in
                let click = hp.run(nz.white()) * expDecay(t, 0.008)
                let sub = o1.sine(sweep(t, 110, 36, 0.12)) * expDecay(t, 0.3) * 1.2
                let fall = o2.sine(sweep(t, 320 * j, 55, 0.35)) * expDecay(t, 0.45) * 0.5
                let rumble = lp.run(nz.brownNoise()) * expDecay(t, 0.4) * 1.6
                return sat(click + sub + fall + rumble, 1.8)
            }
        case .card:
            // Card: short glassy tick.
            return render(0.09) { t, _ in
                let tone = o1.sine(2400 * j) * 0.6 + o2.sine(3610 * j) * 0.35
                return (tone * expDecay(t, 0.018) + nz.white() * expDecay(t, 0.002) * 0.3)
            }
        case .ui:
            return render(0.12) { t, _ in
                (o1.sine(1180 * j) * 0.7 + o2.sine(1770 * j) * 0.3) * expDecay(t, 0.03) * attack(t, 0.002)
            }
        case .elFire, .elThunder, .elVoid, .elWind, .elIce, .elStar:
            // Always bundled as files (see elsfx in CREDITS); silent if missing.
            return render(0.02) { _, _ in 0 }
        }
    }

    // MARK: - Voice-over

    /// Load a bundled voice line `vo_<name>.wav` (cached).
    private func voBuffer(_ name: String) -> AVAudioPCMBuffer? {
        if let b = voCache[name] { return b }
        guard let format = voFormat, let url = Bundle.main.url(forResource: "vo_\(name)", withExtension: "wav"),
              let file = try? AVAudioFile(forReading: url),
              let src = AVAudioPCMBuffer(pcmFormat: file.processingFormat, frameCapacity: AVAudioFrameCount(file.length)),
              (try? file.read(into: src)) != nil,
              let dst = AVAudioPCMBuffer(pcmFormat: format, frameCapacity: src.frameLength),
              let a = src.floatChannelData?[0], let b = dst.floatChannelData?[0] else { return nil }
        for k in 0..<Int(src.frameLength) { b[k] = a[k] }
        dst.frameLength = src.frameLength
        voCache[name] = dst
        return dst
    }

    /// Speak `vo_<name>` on `channel` (0/1 = fighter sides, 2 = announcer). A line only cuts in over one of lower
    /// priority; otherwise it is dropped while the channel is talking. Returns whether it played.
    @discardableResult
    func speak(_ name: String, channel: Int, priority: Int, pitch: Float = 1, volume: Float = 1) -> Bool {
        guard enabled, voiceEnabled, speakers.indices.contains(channel), let buf = voBuffer(name) else { return false }
        if !engine.isRunning { start() }
        guard running else { return false }
        let now = clock
        let ch = speakers[channel]
        if ch.busyUntil > now && priority <= ch.priority { return false }
        let rate = max(0.7, min(1.4, pitch))
        ch.speed.rate = rate
        ch.player.volume = max(0, min(1, volume))
        ch.player.stop()
        ch.player.scheduleBuffer(buf, at: nil, options: [], completionHandler: nil)
        ch.player.play()
        speakers[channel].busyUntil = now + Double(buf.frameLength) / Double(Sound.rate) / Double(rate)
        speakers[channel].priority = priority
        return true
    }

    /// True while a fighter / announcer channel is still talking.
    func speaking(_ channel: Int) -> Bool { speakers.indices.contains(channel) && speakers[channel].busyUntil > clock }
}
