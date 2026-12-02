import UIKit
import SceneKit
import SwiftUI
import simd
import BattleCore

/// Battle driven by the pure BattleCore engine. This screen only renders (SceneKit 3D models,
/// keyframe moves, effects, camera), plays sound / haptics, maps gestures to engine inputs and
/// shows the SwiftUI HUD. All rules live in BattleCore.
final class CoreBattleScreen: Screen {
    private var engine: BattleEngine
    private var ai: AIController
    private var autoAI: AIController
    private let difficulty: Difficulty
    private let hud = CoreHUDModel()
    private var hosts: [UIViewController] = []
    private var pauseHost: UIViewController?

    private var arena: Arena!
    private let fx = SCNNode()
    private var models: [[FighterModel]] = [[], []]
    private var visuals: [[FighterDef]] = [[], []]
    private var shown = [0, 0]
    private var lateral: [Float] = [0, 0]
    private var wasCharging = [false, false]
    private var seenAction: [Double] = [-1, -1]
    private var hitClips: [[Int: Clip]] = [[:], [:]]
    private var currentSig: [CardSig?] = [nil, nil]
    private struct Pending { let at: Double; let side: Int; let start: Double?; let fn: () -> Void }
    private var pending: [Pending] = []

    private var realTime: Double = 0
    private var hitStop: Double = 0
    private var pvSlowUntil: Double = 0
    /// Hit-stop shake of the struck fighter (render-only): side, direction of the blow, amplitude (m).
    private var shakeSide: Int?
    /// Melee contact (render-only): how far the attacker has closed in so fists actually reach the body. The rules
    /// keep fighters 1.6 m apart (centre to centre) while a fist + lunge reaches ~0.85 m — blows visibly stopped short.
    private var contactIn: [Float] = [0, 0]
    /// Render centre of the pair. The rules only know the distance between the fighters; splitting every change
    /// 50/50 made a dash cover half the way while the opponent slid in without moving its legs (and knockbacks
    /// dragged the attacker back). Distance changes are now given to whoever moves: the dasher closes the whole
    /// gap, the knocked-back fighter flies the whole way; the centre drifts back home when nobody is moving.
    private var center: Float = 0
    private var lastVisualGap: Float = -1
    /// Entrance offset (render): a tagged-in rush fighter dashes in from behind.
    private var enterBack: [Float] = [0, 0]
    static let contactGap: Float = 1.0
    /// Full-screen impact frame (brief white flash on blows, stronger on finishers / specials).
    private let impactFlash = UIView()
    /// Demo "contact": frozen on the first blow, measuring fist → body.
    private var demoFrozen = false
    private let demoLabel = UILabel()
    private var shakeDir = SIMD3<Float>(0, 0, 1)
    private var shakeAmp: Float = 0
    /// Special camera track in progress (side, end of the cut-in, last hit; engine time).
    private var trackSide: Int?
    private var trackStart: Double = 0
    /// Ki-blast projectiles in flight per side (oldest first), so a cancelled shot can be blown up mid-air.
    private var shotNodes: [[SCNNode]] = [[], []]
    /// Camera zone with hysteresis: the rig changes zone only after the engine zone has held for a moment and never
    /// during / right after a special (knockbacks change zones constantly; the view should not breathe with each).
    private var camZone = 1
    private var camZoneCandidate = 1
    private var camZoneSince: Double = 0
    private var trackLastHit: Double = 0
    private var trackTimes: [Double] = []
    private var trackUltimate = false
    private var slowUntil: Double = 0
    private let cam = BattleCameraController()
    private var comboW: Float = 0
    private var guardW: Float = 0
    private var finished = false
    private var paralysisUntil: [Double] = [0, 0]
    private var rushUntil: [Double] = [0, 0]
    /// Render-only height above the arena (Rook's meteor leap, Nyx's dive); eases toward `liftTarget`.
    private var lift: [Float] = [0, 0]
    private var liftTarget: [Float] = [0, 0]
    private var liftRate: [Float] = [6, 6]
    private var liftUntil: [Double] = [0, 0]
    /// Nyx's phantom rush: until this time the fighter is placed around the opponent at `blinkAngle`.
    private var blinkUntil: [Double] = [0, 0]
    private var blinkAngle: [Float] = [0, 0]
    /// Render-only momentum: + pushes a fighter back (defender) / − steps it in; decays every frame.
    private var push: [Float] = [0, 0]
    /// Finisher knockback flight (render-only, on top of the engine's gap): launch time, overshoot distance, arc height.
    private var knockStart: [Double] = [-10, -10]
    private var knockDist: [Float] = [0, 0]
    private var knockHeight: [Float] = [0, 0]
    private var knockSkidDone = [true, true]
    /// Cap on how much a blow / shot clip may be sped up to fit between hits. With the strike rhythm (8–12 frames
    /// between blows) most clips now play at 1.0–1.1×; the cap only guards long kicks so their wind-up never collapses
    /// to a couple of frames (which read as twitchy).
    static let maxClipSpeed = 1.5
    /// Card lunge (前冲): every card opens with a forward lunge (render-only offset) unless the engine dashes in.
    private var lungeStart: [Double] = [-10, -10]
    private var lungeDist: [Float] = [0, 0]
    private var lungeQueued: [ArtsCard?] = [nil, nil]
    /// Procedural lean (whole model, pivoting at the hips): pitch from forward speed, roll from sideways speed; flight
    /// windows force the style's flight tilt. Smoothed so the body leans into a move and settles after it.
    private var leanPrev: [SIMD3<Float>?] = [nil, nil]
    private var leanVel: [SIMD3<Float>] = [.zero, .zero]
    private var leanPitch: [Float] = [0, 0]
    private var leanRoll: [Float] = [0, 0]
    private var flightUntil: [Double] = [0, 0]
    private var flightTilt: [Float] = [0, 0]
    private var shotCount = [0, 0]
    private let speedLineView = SpeedLinesView()
    private var gesture = ArenaGesture()
    private var liveTouches: [Int: UITouch] = [:]
    private var warnUntil: Double = 0
    private let warnLabel = UILabel()
    private let warnEdge = UIView()
    private let letterTop = UIView()
    private let letterBottom = UIView()
    private var letterTopH: NSLayoutConstraint?
    private var letterBottomH: NSLayoutConstraint?
    private var letterboxOn = false
    private let flashView = UIView()
    private let warnHint = UILabel()
    private let comboLabel = UILabel()
    private var shownCombo = 0
    private var shownScale = 100
    private let callouts = UIStackView()
    private var resignObserver: NSObjectProtocol?

    init(player: [String] = ["sera", "kai", "lan"], enemy: [String] = ["nova", "kross", "sephi"],
         difficulty: Difficulty = .standard, seed: UInt64 = UInt64.random(in: 1...UInt64.max)) {
        let p = player.compactMap { FighterRoster.byID($0) }
        let profile = difficulty.profile()
        // The AI tier sets the enemy team's order (counter-pick) and stats (level / gear equivalent).
        let e = profile.ordered(enemy.compactMap { FighterRoster.byID($0) }, against: p.first)
        let foes = e.isEmpty ? [FighterRoster.nova] : e
        engine = BattleEngine(player: p.isEmpty ? [FighterRoster.sera] : p, enemy: foes,
                              startZone: .mid, seed: seed, enemyStats: profile.scaled(foes.map { FinalStats($0.benchmark) }))
        engine.hitstopEnabled = true
        arenaIndex = Int(seed % UInt64(Arena.themes.count))
        self.difficulty = difficulty
        ai = AIController(side: 1, difficulty: difficulty)
        autoAI = AIController(side: 0, difficulty: .standard)
        progression = false
        super.init()
    }

    /// Battle from the progression save: levels, stars, Z abilities, leader bonuses and equipment apply.
    init(playerLoadouts: [FighterLoadout], enemyLoadouts: [FighterLoadout], difficulty: Difficulty, seed: UInt64, progression: Bool) {
        let p = playerLoadouts.isEmpty ? [FighterLoadout(def: FighterRoster.sera)] : playerLoadouts
        var e = enemyLoadouts.isEmpty ? [FighterLoadout(def: FighterRoster.nova)] : enemyLoadouts
        let profile = difficulty.profile()
        let order = profile.ordered(e.map(\.def), against: p.first?.def)
        e = order.compactMap { d in e.first { $0.def.id == d.id } }
        engine = BattleEngine(player: p.map(\.def), enemy: e.map(\.def), startZone: .mid, seed: seed,
                              playerStats: TeamBuild.finalStats(team: p), enemyStats: profile.scaled(TeamBuild.finalStats(team: e)))
        engine.hitstopEnabled = true
        arenaIndex = Int(seed % UInt64(Arena.themes.count))
        self.difficulty = difficulty
        ai = AIController(side: 1, difficulty: difficulty)
        autoAI = AIController(side: 0, difficulty: .standard)
        self.progression = progression
        super.init()
    }

    private let progression: Bool
    /// Stage for this battle (varies with the battle seed; demos can force one).
    private let arenaIndex: Int
    private var legendary = false
    /// UL intro: real seconds left of the 2.5 s entrance (engine frozen meanwhile).
    private var introLeft: Double = 0
    /// Demo "sp-<id>" / "sp-<id>-ult" (CI screenshots): the player's lead fires its special / ultimate once.
    private var demoSpecialPlayed = false

    // MARK: - Build

    override func build() {
        arena = Arena(theme: Demo.arenaOverride ?? arenaIndex)
        scene = arena.scene
        pointOfView = arena.camera
        if let cam = arena.camera.camera {
            cam.fieldOfView = CGFloat(BattleCameraController.FOV.neutral)
            // HDR bloom only on over-exposed light (energy cores, sparks, effect-lit highlights), not on bright
            // clothing; slight motion blur on fast moves and shakes.
            cam.bloomIntensity = 0.7
            cam.bloomThreshold = 1.8
            cam.bloomBlurRadius = 10
            cam.motionBlurIntensity = 0.22
        }
        arena.world.addChildNode(fx)
        for s in 0..<2 {
            for f in engine.sides[s].team {
                let v = CoreVisuals.visual(f.def)
                visuals[s].append(v)
                let fm = FighterModel(def: v)
                // Chibi model (big head) is shrunk in battle so it never blocks the view of the opponent.
                if let k = Self.battleScale[v.id] { fm.root.simdScale *= k }
                models[s].append(fm)
            }
            arena.world.addChildNode(models[s][0].root)
        }
        placeModels(dt: 1)
        snapCamera()

        hud.onPlay = { [weak self] slot in
            guard let self else { return }
            // During a Rising Rush the hand doubles as the 4-way pick / guess.
            if let r = self.engine.rush {
                if r.attacker == 0 && !r.landed { self.input(.rushPick(slot)) } else if r.attacker == 1 && r.landed { self.input(.rushGuess(slot)) }
                return
            }
            self.input(.play(slot))
        }
        hud.onRush = { [weak self] in self?.input(.risingRush) }
        hud.onAbility = { [weak self] in self?.input(.mainAbility) }
        hud.onUltimate = { [weak self] in self?.input(.ultimate) }
        hud.onSwitch = { [weak self] i in self?.input(.switchTo(i)) }
        hud.onHaptics = { [weak self] in
            Haptics.enabled.toggle()
            self?.hud.haptics = Haptics.enabled
            Haptics.select()
        }
        hud.onPause = { [weak self] in self?.setPaused(true) }
        hud.onResume = { [weak self] in self?.setPaused(false) }
        hud.onQuit = { [weak self] in self?.go(HomeScreen()) }
        hud.onAuto = { [weak self] in
            guard let self else { return }
            self.hud.auto.toggle()
            self.gesture.reset()
        }
        if Demo.mode == "core" || Demo.mode == "wave2" { hud.auto = true }
        hud.sync(engine)
        addHUD(CoreTopHUD(m: hud), top: true)
        addHUD(CoreBottomHUD(m: hud), top: false)
        let clashHost = UIHostingController(rootView: CoreClashOverlay(m: hud))
        clashHost.view.backgroundColor = .clear
        clashHost.view.isUserInteractionEnabled = false
        clashHost.view.translatesAutoresizingMaskIntoConstraints = false
        host?.addChild(clashHost)
        ui.addSubview(clashHost.view)
        clashHost.didMove(toParent: host)
        NSLayoutConstraint.activate([
            clashHost.view.leadingAnchor.constraint(equalTo: safe.leadingAnchor),
            clashHost.view.trailingAnchor.constraint(equalTo: safe.trailingAnchor),
            clashHost.view.centerYAnchor.constraint(equalTo: safe.centerYAnchor, constant: -40),
        ])
        hosts.append(clashHost)
        let rushHost = UIHostingController(rootView: CoreRushOverlay(m: hud))
        rushHost.view.backgroundColor = .clear
        rushHost.sizingOptions = .intrinsicContentSize
        rushHost.view.translatesAutoresizingMaskIntoConstraints = false
        host?.addChild(rushHost)
        ui.addSubview(rushHost.view)
        rushHost.didMove(toParent: host)
        NSLayoutConstraint.activate([
            rushHost.view.leadingAnchor.constraint(equalTo: safe.leadingAnchor),
            rushHost.view.trailingAnchor.constraint(equalTo: safe.trailingAnchor),
            rushHost.view.centerYAnchor.constraint(equalTo: safe.centerYAnchor, constant: -30),
        ])
        hosts.append(rushHost)
        // Cinematic letterbox bars + white flash for clashes, Rising Rush and finishers.
        for bar in [letterTop, letterBottom] {
            bar.backgroundColor = .black
            bar.isUserInteractionEnabled = false
            bar.translatesAutoresizingMaskIntoConstraints = false
            ui.addSubview(bar)
        }
        letterTopH = letterTop.heightAnchor.constraint(equalToConstant: 0)
        letterBottomH = letterBottom.heightAnchor.constraint(equalToConstant: 0)
        NSLayoutConstraint.activate([
            letterTop.leadingAnchor.constraint(equalTo: ui.leadingAnchor), letterTop.trailingAnchor.constraint(equalTo: ui.trailingAnchor),
            letterTop.topAnchor.constraint(equalTo: ui.topAnchor), letterTopH!,
            letterBottom.leadingAnchor.constraint(equalTo: ui.leadingAnchor), letterBottom.trailingAnchor.constraint(equalTo: ui.trailingAnchor),
            letterBottom.bottomAnchor.constraint(equalTo: ui.bottomAnchor), letterBottomH!,
        ])
        flashView.backgroundColor = .white
        flashView.alpha = 0
        flashView.isUserInteractionEnabled = false
        flashView.translatesAutoresizingMaskIntoConstraints = false
        ui.addSubview(flashView)
        pin(flashView, edges: ui)

        comboLabel.textAlignment = .right
        comboLabel.numberOfLines = 2
        comboLabel.alpha = 0
        comboLabel.isUserInteractionEnabled = false
        comboLabel.translatesAutoresizingMaskIntoConstraints = false
        ui.addSubview(comboLabel)
        callouts.axis = .vertical
        callouts.spacing = 4
        callouts.alignment = .leading
        callouts.isUserInteractionEnabled = false
        callouts.translatesAutoresizingMaskIntoConstraints = false
        ui.addSubview(callouts)
        NSLayoutConstraint.activate([
            comboLabel.trailingAnchor.constraint(equalTo: safe.trailingAnchor, constant: -14),
            comboLabel.centerYAnchor.constraint(equalTo: safe.centerYAnchor, constant: -70),
            callouts.leadingAnchor.constraint(equalTo: safe.leadingAnchor, constant: 12),
            callouts.topAnchor.constraint(equalTo: safe.topAnchor, constant: 132),
        ])

        warnLabel.text = "!"
        warnLabel.font = .systemFont(ofSize: 58, weight: .black)
        warnLabel.textColor = UIColor(hex: 0xFF5A4A)
        warnLabel.layer.shadowColor = UIColor.black.cgColor
        warnLabel.layer.shadowOpacity = 0.8
        warnLabel.layer.shadowRadius = 3
        warnLabel.sizeToFit()
        warnLabel.isHidden = true
        warnLabel.isUserInteractionEnabled = false
        ui.addSubview(warnLabel)
        // Incoming-attack alert: pulsing red screen edges + what to do.
        warnEdge.isUserInteractionEnabled = false
        warnEdge.layer.borderColor = UIColor(hex: 0xFF3B30).cgColor
        warnEdge.layer.borderWidth = 9
        warnEdge.alpha = 0
        warnEdge.translatesAutoresizingMaskIntoConstraints = false
        ui.insertSubview(warnEdge, at: 0)
        pin(warnEdge, edges: ui)
        warnHint.font = Glass.font(15, .bold)
        warnHint.textColor = .white
        warnHint.textAlignment = .center
        warnHint.layer.shadowColor = UIColor.black.cgColor
        warnHint.layer.shadowOpacity = 0.9
        warnHint.layer.shadowRadius = 3
        warnHint.isHidden = true
        warnHint.isUserInteractionEnabled = false
        ui.addSubview(warnHint)

        resignObserver = NotificationCenter.default.addObserver(forName: UIApplication.willResignActiveNotification,
                                                                object: nil, queue: .main) { [weak self] _ in
            Task { @MainActor in self?.setPaused(true) }
        }
        startIntroIfUL()
        if introLeft <= 0 { banner(L10n.isZH ? "中距离开局" : "MID RANGE", size: 16) }
        // Announcer: "Ready… Go!" as the fight opens (after the UL entrance when there is one).
        let lead = max(0, introLeft)
        let lead0 = vo(0)
        realDelay(lead + 0.1) { VoiceLines.intro(lead0, side: 0) }
        realDelay(lead + 1.6) { VoiceLines.announce("go", priority: 4) }
    }

    private func addHUD<V: View>(_ view: V, top: Bool) {
        let hc = UIHostingController(rootView: view)
        hc.view.backgroundColor = .clear
        hc.sizingOptions = .intrinsicContentSize
        hc.view.translatesAutoresizingMaskIntoConstraints = false
        host?.addChild(hc)
        ui.addSubview(hc.view)
        hc.didMove(toParent: host)
        NSLayoutConstraint.activate([
            hc.view.leadingAnchor.constraint(equalTo: safe.leadingAnchor),
            hc.view.trailingAnchor.constraint(equalTo: safe.trailingAnchor),
            top ? hc.view.topAnchor.constraint(equalTo: safe.topAnchor, constant: 4)
                : hc.view.bottomAnchor.constraint(equalTo: safe.bottomAnchor, constant: -4),
        ])
        hosts.append(hc)
    }

    override func willDisappear() {
        for h in hosts + [pauseHost].compactMap({ $0 }) {
            h.willMove(toParent: nil)
            h.view.removeFromSuperview()
            h.removeFromParent()
        }
        hosts = []
        Haptics.charge(false)
        if let o = resignObserver { NotificationCenter.default.removeObserver(o) }
    }

    private func setPaused(_ p: Bool) {
        guard hud.paused != p, !finished else { return }
        hud.paused = p
        if p { Haptics.charge(false) }
        gesture.reset()
        if p {
            let hc = UIHostingController(rootView: CorePauseOverlay(m: hud))
            hc.view.backgroundColor = .clear
            hc.view.frame = ui.bounds
            hc.view.autoresizingMask = [.flexibleWidth, .flexibleHeight]
            host?.addChild(hc)
            ui.addSubview(hc.view)
            hc.didMove(toParent: host)
            pauseHost = hc
        } else if let hc = pauseHost {
            hc.willMove(toParent: nil)
            hc.view.removeFromSuperview()
            hc.removeFromParent()
            pauseHost = nil
        }
        setRates(p ? 0 : 1)
    }

    // MARK: - Loop

    override func update(dt: Double) {
        if hud.paused {
            // Live preview while adjusting the custom view in the pause menu.
            updateCamera(dt: Float(dt))
            return
        }
        realTime += dt
        if introLeft > 0 {
            introLeft -= dt
            updateIntro(dt: dt)
            return
        }
        if demoFrozen {
            setRates(0)
            updateCamera(dt: Float(dt))
            return
        }
        if hitStop > 0 {
            hitStop -= dt
            setRates(0)
            updateCamera(dt: Float(dt))
            return
        }
        // Perfect vanish: a short 0.3× beat; staged specials: the longer slow motion.
        let scale = (realTime < pvSlowUntil ? engine.feel.perfectVanishTimeScale : (realTime < slowUntil ? Self.slowRate : 1.0))
            * cam.trackTimeScale
        var ev = engine.advance(dt * scale)
        // Hit stop is owned by BattleCore: while it runs the fighters' animation freezes, effects / camera keep going.
        setRates(engine.hitstop.active ? 0 : scale)
        // Special demos (CI screenshots): the opponent stands still so the special plays out unbroken.
        // Stage demos too: nobody attacks, the screenshot shows the stage itself.
        let staged = (Demo.mode?.hasPrefix("sp-") ?? false) || (Demo.mode?.hasPrefix("fly-") ?? false) || Demo.mode == "contact"
        if !staged && Demo.arenaOverride == nil { ai.update(&engine, &ev) }
        if hud.auto { autoAI.update(&engine, &ev) }
        if !hud.auto, let a = gesture.tick(time: realTime, location: { [weak self] id in self?.liveTouches[id]?.location(in: self?.ui) }) {
            perform(a)
        }
        handle(ev)
        demoSpecial()
        scheduleNewActions()
        runPending()
        tickRushFlurry()
        updateLetterbox()
        syncCharging()
        placeModels(dt: engine.hitstop.active ? 0 : Float(dt))   // positions freeze with the hit stop
        updateCamera(dt: Float(dt))
        updateWarning()
        updateCombo()
        hud.sync(engine)
    }

    /// Big right-edge combo counter (DBL style): pops on every hit, fades when the combo ends.
    private func updateCombo() {
        let mine = engine.sides[0].comboHits, theirs = engine.sides[1].comboHits
        let n = max(mine, theirs)
        let attacker = mine >= theirs ? 0 : 1
        // Combo damage scaling of the card currently landing (100 → 95 → 85 → 75 → 65 → 50 %).
        let cards = max(1, engine.sides[attacker].comboCards)
        // Card-order table × hit-count falloff (after 10 hits −2.5 % per hit): ≈ 5 % by the 99th hit.
        let total = CombatMath.comboTotal(cardIndex: cards, comboHit: max(1, engine.sides[attacker].comboHits))
        let scale = max(1, Int((total * 100).rounded()))
        guard n != shownCombo || scale != shownScale else { return }
        shownScale = scale
        let grew = n > shownCombo
        shownCombo = n
        if n < 2 {
            UIView.animate(withDuration: 0.35, delay: 0.25) { self.comboLabel.alpha = 0 }
            return
        }
        let color = mine >= theirs ? Theme.accent : Theme.hpEnemy
        let t = NSMutableAttributedString(string: "\(n)", attributes: [
            .font: UIFont.italic(46, .black), .foregroundColor: color,
            .strokeColor: UIColor.black, .strokeWidth: -3,
        ])
        t.append(NSAttributedString(string: " " + (L10n.isZH ? "连击" : "Combo"), attributes: [
            .font: UIFont.italic(15, .heavy), .foregroundColor: UIColor.white,
            .strokeColor: UIColor.black, .strokeWidth: -3,
        ]))
        // Second line: current damage scaling, colored from white (100 %) to red (50 %).
        let k = CGFloat(100 - scale) / 70
        t.append(NSAttributedString(string: "\n" + (L10n.isZH ? "伤害修正 " : "DMG ") + "\(scale)%", attributes: [
            .font: UIFont.italic(14, .heavy), .foregroundColor: UIColor.white.blend(UIColor(hex: 0xFF5A4A), min(1, k)),
            .strokeColor: UIColor.black, .strokeWidth: -3,
        ]))
        comboLabel.attributedText = t
        comboLabel.alpha = 1
        if grew {
            comboLabel.transform = CGAffineTransform(scaleX: 1.35, y: 1.35)
            UIView.animate(withDuration: 0.16) { self.comboLabel.transform = .identity }
        }
    }

    /// Stacked status callouts on the upper left (Ki recovery, BLOCK, cover change, …).
    private func callout(_ text: String, color: UIColor, symbol: String? = nil) {
        let l = UILabel()
        let t = NSMutableAttributedString()
        if let symbol, let img = UIImage(systemName: symbol)?.withTintColor(color, renderingMode: .alwaysOriginal) {
            let a = NSTextAttachment(image: img)
            a.bounds = CGRect(x: 0, y: -2, width: 13, height: 13)
            t.append(NSAttributedString(attachment: a))
            t.append(NSAttributedString(string: " "))
        }
        t.append(NSAttributedString(string: text, attributes: [.font: UIFont.systemFont(ofSize: 12, weight: .bold), .foregroundColor: UIColor.white]))
        l.attributedText = t
        let box = UIView()
        box.backgroundColor = UIColor.black.withAlphaComponent(0.45)
        box.layer.cornerRadius = 4
        box.layer.borderColor = color.withAlphaComponent(0.8).cgColor
        box.layer.borderWidth = 1
        l.translatesAutoresizingMaskIntoConstraints = false
        box.addSubview(l)
        NSLayoutConstraint.activate([
            l.leadingAnchor.constraint(equalTo: box.leadingAnchor, constant: 8),
            l.trailingAnchor.constraint(equalTo: box.trailingAnchor, constant: -8),
            l.topAnchor.constraint(equalTo: box.topAnchor, constant: 3),
            l.bottomAnchor.constraint(equalTo: box.bottomAnchor, constant: -3),
        ])
        if callouts.arrangedSubviews.count >= 4 { callouts.arrangedSubviews.first?.removeFromSuperview() }
        callouts.addArrangedSubview(box)
        box.alpha = 0
        box.transform = CGAffineTransform(translationX: -20, y: 0)
        UIView.animate(withDuration: 0.15) {
            box.alpha = 1
            box.transform = .identity
        }
        UIView.animate(withDuration: 0.3, delay: 1.6, options: [], animations: { box.alpha = 0 }) { _ in box.removeFromSuperview() }
    }

    private func demoSpecial() {
        if Demo.mode == "contact", !demoSpecialPlayed, engine.time > 0.1 {
            demoSpecialPlayed = true
            engine.moveGap(to: 1.6, over: 0.05)
            if let card = engine.sides[0].current.def.deck.first(where: { $0.kind == .strike }) {
                engine.sides[0].ki = BattleCore.Tune.kiMax
                engine.setHand(side: 0, slot: 0, card: card)
                input(.play(0))
            }
            return
        }
        if let mode = Demo.mode, mode.hasPrefix("fly-"), !demoSpecialPlayed, engine.time > 0.1,
           let n = Int(mode.dropFirst(4)), let style = FightStyle(rawValue: n) {
            demoSpecialPlayed = true
            for s in 0..<2 {
                model(s).play(style.flight)
                flightUntil[s] = engine.time + 1000
                flightTilt[s] = style.flightPitch
            }
            return
        }
        guard let mode = Demo.mode, mode.hasPrefix("sp-"), !demoSpecialPlayed, engine.time > 0.1,
              engine.sides[0].current.action == nil, engine.sides[1].current.action == nil else { return }
        demoSpecialPlayed = true
        let def = engine.sides[0].current.def
        guard let card = mode.hasSuffix("-ult") ? def.ultimate : def.deck.first(where: { $0.kind == .special }) else { return }
        engine.sides[0].ki = BattleCore.Tune.kiMax
        engine.setHand(side: 0, slot: 0, card: card)
        input(.play(0))
    }

    /// Tests / demos: let the AI play the player's side.
    func setAuto(_ on: Bool) { hud.auto = on }
    var isFinished: Bool { finished }
    var engineState: BattleEngine { engine }

    private func setRates(_ r: Double) {
        for side in models { for m in side { m.animRate = r } }
    }

    private func input(_ i: BattleCore.Input) {
        guard !hud.paused, !finished else { return }
        var ev: [BattleEvent] = []
        if engine.apply(i, side: 0, events: &ev) {
            if case .play = i { Haptics.light.impactOccurred() }
        }
        handle(ev)
        scheduleNewActions()
        hud.sync(engine)
    }

    // MARK: - Scheduling animations from engine actions

    private func model(_ s: Int) -> FighterModel { models[s][shown[s]] }
    private func visual(_ s: Int) -> FighterDef { visuals[s][engine.sides[s].active] }

    private func scheduleNewActions() {
        for s in 0..<2 {
            guard let act = engine.sides[s].current.action, act.start != seenAction[s] else { continue }
            seenAction[s] = act.start
            let m = model(s)
            let def = visual(s)
            let sig = act.card.map { Signatures.of(cardID: $0.id, def) } ?? Signatures.basic(def)
            currentSig[s] = sig
            hitClips[s] = [:]
            switch act.kind {
            case .special, .ultimate:
                let ult = act.kind == .ultimate
                let first = act.times.first ?? engine.time
                // Ultimates: their own staged sequence for every character (style only flavours the finisher).
                if ult {
                    scheduleUltimate(s, act: act, sig: sig)
                    break
                }
                switch Self.specialStyle[engine.sides[s].current.def.id] ?? .beam {
                case .beam: break
                case .rush: scheduleRushSpecial(s, act: act, sig: sig, ultimate: ult)
                case .phantom: schedulePhantomSpecial(s, act: act, sig: sig, ultimate: ult)
                case .meteor: scheduleMeteorSpecial(s, act: act, sig: sig, ultimate: ult)
                case .starRain: scheduleStarRainSpecial(s, act: act, ultimate: ult)
                case .bloom: scheduleBloomSpecial(s, act: act, ultimate: ult)
                }
                if (Self.specialStyle[engine.sides[s].current.def.id] ?? .beam) != .beam { break }
                // Beam special: step back and sink, hands cupped at the hip around crackling energy → thrust + recoil → beam.
                m.play(Moves.kiChargeBig)
                m.setAura(3)
                let orb = VFX.chargeIn(color: def.aura, radius: ult ? 1.8 : 1.3)
                m.fistR.addChildNode(orb)
                let chargeTime = max(0.1, first - engine.time)
                orb.runAction(.scale(to: ult ? 1.8 : 1.4, duration: chargeTime))
                // The gathering energy lights the fighter; an ultimate lifts the rocks around them.
                FXLight.follow(orb, in: fx, color: FXLight.hot(def.aura), intensity: ult ? 1400 : 800, range: ult ? 5 : 3.5,
                               duration: chargeTime, pulse: 0.3)
                let rocks = ult ? BeamFX.levitate(around: m.root.simdWorldPosition, count: 14, duration: chargeTime, color: def.aura, in: fx) : []
                let duration = (act.times.last ?? first) - first + 0.3
                let mid = engine.time + max(0, first - engine.time) * 0.45
                pending.append(Pending(at: engine.time + 0.02, side: s, start: act.start) { [weak self] in self?.groundShock(s, big: false) })
                pending.append(Pending(at: mid, side: s, start: act.start) { [weak self] in
                    self?.groundShock(s, big: true)
                    self?.cam.shake = max(self?.cam.shake ?? 0, 0.04)
                    Sound.play(.charge, pitch: 1.25)
                })
                // Crackle around the gathering energy while it charges.
                for k in 0..<4 {
                    let at = engine.time + max(0.05, first - engine.time) * (0.25 + 0.18 * Double(k))
                    pending.append(Pending(at: at, side: s, start: act.start) { [weak self] in
                        guard let self else { return }
                        VFX.impact(at: m.handWorld, color: def.aura.lighter(0.4), heavy: false, in: self.fx, scale: 0.6)
                    })
                }
                pending.append(Pending(at: first - 0.06, side: s, start: act.start) { [weak self] in
                    guard let self else { return }
                    orb.removeFromParentNode()
                    BeamFX.blastAway(rocks, from: m.root.simdWorldPosition, forward: m.root.simdWorldFront)
                    self.fireBeam(s, duration: duration, ultimate: ult)
                    // Release kicks up the ground under the fighter.
                    let p = m.root.simdWorldPosition
                    self.groundShock(s, big: true)
                    VFX.dust(at: p + SIMD3(0, 0.1, 0), scale: 1.3, in: self.fx)
                    FXDebris.rocks(at: p, count: 8, speed: 4, color: UIColor(white: 0.45, alpha: 1), in: self.fx)
                    self.cam.fovPunch(5)
                })
                // Interrupted: drop the rocks.
                pending.append(Pending(at: first + 0.05, side: s, start: nil) {
                    let stray = rocks.filter { $0.action(forKey: "levitate") != nil }
                    if !stray.isEmpty { BeamFX.blastAway(stray, from: m.root.simdWorldPosition, forward: SIMD3(0, 0, 0)) }
                })
                pending.append(Pending(at: first + duration + 0.2, side: s, start: nil) { orb.removeFromParentNode() })
            default:
                if act.isProjectile {
                    let n = act.times.count
                    for (i, t) in act.times.enumerated() {
                        // Blast cards: alternate right / left hand volleys, a two-handed heavy shot to finish.
                        let clip: Clip = act.kind == .blast && n > 1
                            ? (i == n - 1 ? Moves.shotBig : (i % 2 == 0 ? Moves.shotR : Moves.shotL))
                            : sig.shot
                        let gapToPrev = i > 0 ? t - act.times[i - 1] : 1
                        let speed = min(Self.maxClipSpeed, max(1, clip.impact / max(0.06, gapToPrev * 0.9)))
                        pending.append(Pending(at: t - clip.impact / speed, side: s, start: act.start) { _ = m.shoot(clip, speed: speed) })
                    }
                } else {
                    let n = act.times.count
                    for (i, t) in act.times.enumerated() {
                        let clip = (i == n - 1 && n > 2 && act.kind == .strike) ? sig.finisher : sig.strikes[i % sig.strikes.count]
                        hitClips[s][i] = clip
                        let last = i == n - 1
                        // Rush hits come every ~0.1 s: speed each clip up so its wind-up fits between hits
                        // (the previous strike always reaches its contact pose before the next one starts).
                        let gapToPrev = i > 0 ? t - act.times[i - 1] : 1
                        let speed = min(Self.maxClipSpeed, max(1, clip.impact / max(0.06, gapToPrev * 0.9)))
                        let strike = act.kind == .strike
                        pending.append(Pending(at: t - clip.impact / speed, side: s, start: act.start) { [weak self] in
                            // Mid-rush relocation (DBL-style): vanish to the other side before hit 4.
                            if strike, i == 3, n >= 6, let self {
                                let side: Float = self.lateral[s] >= 0 ? -1 : 1
                                self.teleport(s, k: 0.5) { [weak self] in self?.lateral[s] = side * 0.9 }
                            }
                            m.play(clip, speed: speed)
                            Sound.play(.whoosh, pitch: sig.pitch * (last ? 0.85 : 1.1))
                        })
                        if strike {
                            // Impact frame: swing smear + both fighters drift with the blow (momentum).
                            pending.append(Pending(at: t, side: s, start: act.start) { [weak self] in
                                guard let self else { return }
                                let fw = m.root.simdWorldFront
                                let roll: Float = i % 2 == 0 ? 0.5 : -2.3
                                // The rush builds: every hit's smear, shove and shake a little bigger than the last.
                                let build = Float(i) / Float(max(1, n - 1))
                                VFX.swingArc(at: m.chestWorld + fw * 0.55, forward: fw, color: def.aura,
                                             size: last ? 2.3 : 1.15 + 0.5 * build, roll: last ? 1.4 : roll, in: self.fx)
                                self.push[1 - s] += last ? 0.45 : 0.08 + 0.06 * build
                                self.push[s] += last ? 0.15 : 0.08
                                self.cam.shake = max(self.cam.shake, last ? 0.1 : 0.02 + 0.03 * build)
                                if i == n - 2 { self.hitStop = max(self.hitStop, 0.05) }   // a beat before the finisher
                            })
                        }
                    }
                }
            }
        }
    }

    private func runPending() {
        guard !pending.isEmpty else { return }
        let now = engine.time
        // Callbacks may schedule more (e.g. a teleport's arrival): take the list, then keep anything they added.
        let due = pending
        pending = []
        var keep: [Pending] = []
        for p in due {
            if p.at > now { keep.append(p); continue }
            if let start = p.start, engine.sides[p.side].current.action?.start != start { continue }   // interrupted
            p.fn()
        }
        pending = keep + pending
    }

    /// Per-model battle scale (visual only): the imported chibi model is drawn smaller.
    static let battleScale: [String: Float] = ["luna": 0.72]

    /// Game speed during slow motion (legendary finish, Nyx's phantom flurry).
    static let slowRate = 0.35

    /// How each fighter's special / ultimate is staged (anyone not listed fires a beam).
    enum SpecialStyle { case beam, rush, phantom, meteor, starRain, bloom }
    static let specialStyle: [String: SpecialStyle] = [
        "kross": .rush, "kai": .rush, "lan": .rush,
        "nyx": .phantom, "rook": .meteor, "orion": .starRain, "ivy": .bloom,
    ]

    /// Ultimate sequence (every character): power-up roar → dash + rush blows → launching uppercut → teleport above and
    /// hammer them into the ground → jump back, charge and finish in the fighter's own style → slow-mo explosion.
    /// Phases follow the engine's ultimate timeline (hits land on the matching beats); the camera holds one wide shot.
    private func scheduleUltimate(_ s: Int, act: BattleCore.Action, sig: CardSig) {
        let m = model(s), d = 1 - s, dm = model(d)
        let def = visual(s)
        let c = def.aura
        let style = Self.specialStyle[engine.sides[s].current.def.id] ?? .beam
        guard let first = act.times.first, let last = act.times.last else { return }
        let rel = act.times.map { $0 - first }
        let launch = rel.firstIndex { $0 >= 0.5 } ?? max(0, rel.count / 2)
        let air = rel.indices.filter { rel[$0] >= 0.7 && rel[$0] < 1.2 }
        let fin = rel.indices.filter { rel[$0] >= 1.2 }
        let end = last + 0.6
        // One stable wide shot for the whole sequence.
        wideCamUntil = max(wideCamUntil, realTime + (end - engine.time) / (realTime < slowUntil ? Self.slowRate : 1) + 0.6)
        let start = act.start

        // 1. Power-up: crouch with crossed arms, then explode open in a roar; aura, pillar, rising rocks, darkened sky.
        m.play(Moves.ultPowerUp)
        m.setAura(3)
        dimScreen(0.35, hold: max(0.3, first - engine.time + 0.4))
        let rocks = BeamFX.levitate(around: m.root.simdWorldPosition, count: 16, duration: max(0.3, first - engine.time),
                                    color: c, in: fx)
        let burstAt = engine.time + max(0.1, (first - engine.time) * 0.5)
        pending.append(Pending(at: burstAt, side: s, start: start) { [weak self] in
            guard let self else { return }
            let p = m.root.simdWorldPosition
            VFX.pillar(at: p, color: c, in: self.fx)
            self.groundShock(s, big: true)
            FXLight.flash(in: self.fx, at: p + SIMD3(0, 1.4, 0), color: FXLight.hot(c), intensity: 2400, range: 8, duration: 0.6)
            self.impactFrame(0.14)
            self.cam.shake = max(self.cam.shake, 0.12)
            Sound.play(.boom, pitch: 0.9, volume: 0.8)
        })

        // 2. Dash in and rush blows.
        pending.append(Pending(at: first - 0.16, side: s, start: start) { [weak self] in
            guard let self else { return }
            BeamFX.blastAway(rocks, from: m.root.simdWorldPosition, forward: m.root.simdWorldFront)
            self.rushUntil[s] = max(self.rushUntil[s], (act.times[launch]) + 0.15)
            self.dashAura(s, duration: 0.16)
            m.play(FightStyle.of(m.def).burst)
            Sound.play(.whoosh, pitch: 0.8)
        })
        let blows = [Moves.ultRushBlow] + sig.strikes
        for i in 0..<launch {
            let t = act.times[i]
            let clip = blows[i % blows.count]
            pending.append(Pending(at: t - clip.impact, side: s, start: start) { m.play(clip) })
            pending.append(Pending(at: t, side: s, start: start) { [weak self] in
                guard let self else { return }
                let fw = m.root.simdWorldFront
                VFX.swingArc(at: m.chestWorld + fw * 0.55, forward: fw, color: c, size: 2.0, roll: i % 2 == 0 ? 0.5 : -2.3, in: self.fx)
                self.cam.shake = max(self.cam.shake, 0.06)
            })
        }

        // 3. Launching uppercut: the target is thrown into the air.
        let tl = act.times[launch]
        pending.append(Pending(at: tl - 0.16, side: s, start: start) { m.play(Moves.ultLaunch) })
        pending.append(Pending(at: tl, side: s, start: start) { [weak self] in
            guard let self else { return }
            self.liftTarget[d] = 3.4; self.liftRate[d] = 9; self.liftUntil[d] = (air.last.map { act.times[$0] } ?? tl) + 0.02
            self.liftTarget[s] = 1.2; self.liftRate[s] = 8; self.liftUntil[s] = tl + 0.2
            VFX.pillar(at: dm.root.simdWorldPosition, color: c, in: self.fx)
            Sound.play(.heavy, pitch: 0.9)
        })

        // 4. Teleport above and hammer them down.
        if let a0 = air.first {
            pending.append(Pending(at: act.times[a0] - 0.2, side: s, start: start) { [weak self] in
                guard let self else { return }
                Teleport.departFX(m, color: c, in: self.fx)
                self.liftTarget[s] = 4.3; self.liftRate[s] = 30; self.liftUntil[s] = (air.last.map { act.times[$0] } ?? tl) + 0.05
                realDelay(0.06) { [weak self] in
                    guard let self else { return }
                    Teleport.arriveFX(m, color: c, in: self.fx)
                    m.play(Moves.hook)
                }
            })
            for (k, i) in air.enumerated() {
                let t = act.times[i]
                let slam = k == air.count - 1
                if slam {
                    pending.append(Pending(at: t - 0.18, side: s, start: start) { m.play(Moves.ultAirSmash) })
                }
                pending.append(Pending(at: t, side: s, start: start) { [weak self] in
                    guard let self else { return }
                    VFX.impact(at: dm.chestWorld, color: c, heavy: slam, in: self.fx, scale: slam ? 1.8 : 1.2)
                    guard slam else { return }
                    // Slammed: the target drops into the ground — crater, rocks, shock.
                    self.liftTarget[d] = 0; self.liftRate[d] = 22
                    self.liftTarget[s] = 0; self.liftRate[s] = 6
                    realDelay(0.14) { [weak self] in
                        guard let self else { return }
                        let g = dm.root.simdWorldPosition
                        VFX.explosion(at: g + SIMD3(0, 0.3, 0), color: c, in: self.fx)
                        FXDebris.rocks(at: g, count: 14, speed: 6, color: UIColor(white: 0.42, alpha: 1), in: self.fx)
                        FXDebris.scorch(at: g, size: 3.2, in: self.fx)
                        self.groundShock(d, big: true)
                        self.cam.shake = max(self.cam.shake, 0.2)
                        Haptics.hitstop(3)
                        Sound.play(.explode, pitch: 0.9)
                    }
                })
            }
        }

        // 5. Jump back, charge, and finish in the fighter's own style.
        if let f0 = fin.first {
            let tf = act.times[f0]
            pending.append(Pending(at: tf - 0.5, side: s, start: start) { [weak self] in
                guard let self else { return }
                self.rushUntil[s] = 0
                m.play(Moves.ultFinisherCharge)
                let orb = VFX.chargeIn(color: c, radius: 1.6)
                m.fistR.addChildNode(orb)
                orb.runAction(.sequence([.scale(to: 1.8, duration: 0.45), .removeFromParentNode()]))
                FXLight.follow(orb, in: self.fx, color: FXLight.hot(c), intensity: 1800, range: 6, duration: 0.45, pulse: 0.35)
                Sound.play(.charge, pitch: 0.9)
            })
            pending.append(Pending(at: tf - 0.05, side: s, start: start) { [weak self] in
                guard let self else { return }
                let target = dm.root.simdWorldPosition
                switch style {
                case .beam:
                    self.fireBeam(s, duration: (last - tf) + 0.4, ultimate: true)
                    m.play(Moves.ultFinisherFire)
                case .rush, .phantom:
                    self.rushUntil[s] = last + 0.1
                    self.dashAura(s, duration: 0.12)
                    m.play(Moves.flyingPunch)
                case .meteor:
                    self.rushUntil[s] = last + 0.1
                    m.play(Moves.ultAirSmash)
                case .starRain, .bloom:
                    m.play(Moves.ultFinisherFire)
                    for k in 0..<6 {
                        realDelay(0.05 * Double(k)) { [weak self] in
                            guard let self else { return }
                            let off = SIMD3<Float>(Float.random(in: -1...1), 0, Float.random(in: -1...1))
                            VFX.pillar(at: target + off, color: c, in: self.fx)
                        }
                    }
                }
            })
            // Final hit: slow motion, giant explosion, light pillar.
            pending.append(Pending(at: last, side: s, start: start) { [weak self] in
                guard let self else { return }
                self.slowUntil = max(self.slowUntil, self.realTime + 0.7)
                let p = dm.chestWorld
                VFX.explosion(at: p, color: c, in: self.fx)
                realDelay(0.12) { [weak self] in
                    guard let self else { return }
                    VFX.explosion(at: p + SIMD3(0.4, 0.5, 0), color: c.lighter(0.3), in: self.fx)
                    VFX.pillar(at: dm.root.simdWorldPosition, color: c, in: self.fx)
                }
                FXLight.flash(in: self.fx, at: p, color: FXLight.hot(c), intensity: 3000, range: 10, duration: 0.8)
                self.cam.shake = max(self.cam.shake, 0.22)
                Sound.play(.explode, pitch: 0.8)
            })
        }
        // Clean-up after the sequence (also when interrupted).
        pending.append(Pending(at: end, side: s, start: nil) { [weak self] in
            m.setAura(0)
            self?.liftTarget[s] = 0
            self?.liftTarget[d] = 0
            self?.rushUntil[s] = 0
        })
    }

    /// Darken the whole screen for a moment (ultimate power-up).
    private func dimScreen(_ alpha: CGFloat, hold: Double) {
        let v = UIView(frame: ui.bounds)
        v.backgroundColor = .black
        v.alpha = 0
        v.isUserInteractionEnabled = false
        ui.insertSubview(v, at: 0)
        UIView.animate(withDuration: 0.2) { v.alpha = alpha } completion: { _ in
            UIView.animate(withDuration: 0.35, delay: hold) { v.alpha = 0 } completion: { _ in v.removeFromSuperview() }
        }
    }

    private func fireBeam(_ s: Int, duration: Double, ultimate: Bool = false) {
        let m = model(s)
        let t = model(1 - s)
        m.play(Moves.specialFire)
        let start = m.handWorld
        let target = t.chestWorld
        let dir = simd_normalize(target - start)
        let len = simd_length(target - start) + 2
        let radius: Float = ultimate ? 0.62 : 0.44
        let beam = VFX.beam(color: visual(s).aura, radius: radius, length: len)
        beam.simdPosition = start
        beam.simdOrientation = simd_quatf(from: SIMD3(0, 1, 0), to: dir)
        beam.simdScale = SIMD3(0.2, 0.01, 0.2)
        fx.addChildNode(beam)
        // Shoots out fast, overshoots in width, then pulses while it holds.
        beam.runAction(.sequence([
            .customAction(duration: 0.12) { n, e in
                let x = Float(e / 0.12)
                n.simdScale = SIMD3(0.2 + 1.15 * x, x, 0.2 + 1.15 * x)
            },
            .customAction(duration: 0.1) { n, e in
                let w = 1.35 - 0.35 * Float(e / 0.1)
                n.simdScale = SIMD3(w, 1, w)
            },
            .repeat(.sequence([.scale(to: 1.08, duration: 0.05), .scale(to: 0.96, duration: 0.05)]), count: max(1, Int(duration / 0.1))),
            .group([.fadeOut(duration: 0.22), .scale(to: 0.1, duration: 0.22)]),
            .removeFromParentNode(),
        ]))
        // Light at both ends for as long as it fires (lights the shooter's face and the target), and the contact
        // point sprays sparks and smoke the whole time.
        let color = visual(s).aura
        // Shockwave rings race down the beam, motes spiral along it, the ground under it is torn up.
        BeamFX.travelRings(from: start, to: target, radius: radius, color: color, count: ultimate ? 4 : 2, in: fx)
        BeamFX.spiral(from: start, to: target, radius: radius, color: color, duration: duration, in: fx)
        BeamFX.groundWake(from: start, to: target, color: color, duration: duration, in: fx)
        if ultimate { beam.addChildNode(BeamFX.sheath(radius: radius, length: len, color: color)) }
        FXLight.follow(beam, in: fx, color: FXLight.hot(color), intensity: ultimate ? 1800 : 1300, range: 4.5, duration: duration)
        let contact = SCNNode()
        contact.simdPosition = target
        fx.addChildNode(contact)
        FXLight.follow(contact, in: fx, color: FXLight.hot(color), intensity: ultimate ? 2600 : 1900, range: 6, duration: duration)
        contact.runAction(.sequence([
            .repeat(.sequence([
                .run { [weak self] node in
                    guard let self else { return }
                    let p = self.model(1 - s).chestWorld
                    node.simdPosition = p
                    VFX.directional(at: p, dir: SIMD3(-dir.x, 0.35, -dir.z), color: color, heavy: true, in: self.fx, scale: 0.8)
                },
                .wait(duration: 0.07),
            ]), count: max(1, Int(duration / 0.07))),
            .run { [weak self] node in
                guard let self else { return }
                VFX.smokePuff(at: node.simdPosition, size: 0.9, in: self.fx)
            },
            .wait(duration: 0.3),
            .removeFromParentNode(),
        ]))
        // Muzzle burst + recoil dust.
        VFX.impact(at: start, color: visual(s).aura, heavy: true, in: fx, dir: dir, scale: 1.2)
        VFX.dust(at: m.root.simdWorldPosition + SIMD3(0, 0.1, 0), scale: 1.0, in: fx)
        realDelay(duration) { [weak self] in
            guard let self else { return }
            VFX.explosion(at: self.model(1 - s).chestWorld, color: self.visual(s).aura, in: self.fx)
            self.cam.shake = max(self.cam.shake, ultimate ? 0.12 : 0.08)
            Sound.play(.explode)
            guard ultimate else { return }
            // Ultimate: a second, bigger blast a beat later and a pillar of light.
            realDelay(0.22) { [weak self] in
                guard let self else { return }
                let p = self.model(1 - s).chestWorld
                VFX.explosion(at: p + SIMD3(0, 0.4, 0), color: color, in: self.fx)
                VFX.pillar(at: self.model(1 - s).root.simdWorldPosition, color: color, in: self.fx)
                self.cam.shake = max(self.cam.shake, 0.14)
                Sound.play(.boom)
            }
        }
        Sound.play(.beam)
        cam.shake = max(cam.shake, ultimate ? 0.1 : 0.07)
        if Haptics.enabled { Haptics.heavy.impactOccurred() }
    }

    /// Cinematic bars slide in for clashes / Rising Rush, out afterwards.
    private func updateLetterbox() {
        let on = engine.clash != nil || engine.rush != nil || realTime < rushCamUntil
        guard on != letterboxOn else { return }
        letterboxOn = on
        letterTopH?.constant = on ? 70 : 0
        letterBottomH?.constant = on ? 70 : 0
        UIView.animate(withDuration: 0.25) { self.ui.layoutIfNeeded() }
    }

    /// Full-screen white flash (detonations, finishers).
    private func whiteFlash(_ strength: CGFloat = 0.85) {
        flashView.alpha = strength
        UIView.animate(withDuration: 0.35, delay: 0.05, options: .curveEaseOut) { self.flashView.alpha = 0 }
    }

    // MARK: - Strike clash show

    private var clashOrb: SCNNode?

    /// Both fighters brace with fists locked; an energy sphere grows at the contact point with repeating shock rings.
    private func startClashShow() {
        banner(L10n.isZH ? "炸裂冲击！" : "CLASH!", size: 32, color: Theme.accent)
        for s in 0..<2 {
            let m = model(s)
            m.play(Moves.clashBrace)
            m.setAura(3)
        }
        let center = (model(0).chestWorld + model(1).chestWorld) / 2
        let orb = SCNNode(geometry: SCNSphere(radius: 0.35))
        orb.geometry?.materials = [VFX.beamMaterial(UIColor(hex: 0xFFE08A), intensity: 2.6)]
        orb.simdPosition = center
        orb.simdScale = SIMD3(repeating: 0.2)
        fx.addChildNode(orb)
        orb.runAction(.scale(to: 1.0, duration: 0.3))
        orb.runAction(.repeatForever(.sequence([.scale(by: 1.12, duration: 0.07), .scale(by: 1 / 1.12, duration: 0.07)])), forKey: "pulse")
        // Shock rings pumping out of the collision.
        orb.runAction(.repeatForever(.sequence([.wait(duration: 0.28), .run { [weak self] n in
            Task { @MainActor in
                guard let self else { return }
                let ring = SCNNode(geometry: SCNTorus(ringRadius: 0.5, pipeRadius: 0.03))
                ring.geometry?.materials = [Toon.energy(UIColor(hex: 0xFFF2C0), alpha: 0.9)]
                ring.simdPosition = n.simdPosition
                ring.simdOrientation = simd_quatf(angle: .pi / 2, axis: SIMD3(0, 0, 1))
                self.fx.addChildNode(ring)
                ring.runAction(.sequence([.group([.scale(to: 3.0, duration: 0.3), .fadeOut(duration: 0.3)]), .removeFromParentNode()]))
                self.cam.shake = max(self.cam.shake, 0.03)
            }
        }])), forKey: "rings")
        clashOrb = orb
        speedLines(3.0)
        whiteFlash(0.5)
        cam.shake = max(cam.shake, 0.12)
        Sound.play(.heavy, pitch: 0.8)
        if Haptics.enabled { Haptics.heavy.impactOccurred() }
    }

    /// The sphere detonates; the winner drives through with a finisher and the loser is blown away.
    private func endClashShow(winner: Int?) {
        if let orb = clashOrb {
            VFX.explosion(at: orb.simdPosition, color: UIColor(hex: 0xFFE08A), in: fx)
            orb.removeAllActions()
            orb.runAction(.sequence([.group([.scale(to: 2.4, duration: 0.15), .fadeOut(duration: 0.15)]), .removeFromParentNode()]))
        }
        clashOrb = nil
        whiteFlash()
        for s in 0..<2 { model(s).setAura(0) }
        hitStop = max(hitStop, 0.14)
        cam.shake = max(cam.shake, 0.16)
        Sound.play(.explode)
        if let w = winner {
            model(w).play(Moves.uppercut)
            model(1 - w).react(.launch, heavy: true)
        } else {
            for s in 0..<2 { model(s).play(Moves.backflip) }
        }
    }

    // MARK: - Rising Rush show

    private var rushFlurryUntil: Double = -1
    private var rushFlurrySide = 0
    private var rushNextHit: Double = 0
    private var rushHitN = 0
    private var rushCamUntil: Double = 0
    /// Staged-special wide shot (meteor drop, phantom flurry) until this real time.
    private var wideCamUntil: Double = 0

    /// While the defender guesses, the attacker keeps pummelling (visual only): fast strikes, smears, sparks.
    private func startRushFlurry(attacker a: Int, until: Double) {
        rushFlurrySide = a
        rushFlurryUntil = until
        rushNextHit = engine.time
        rushHitN = 0
        rushUntil[a] = until + 0.2
        cam.shake = max(cam.shake, 0.08)
        if a == 1 { banner(L10n.isZH ? "猜中对手的卡就能弹反！" : "Guess the card to parry!", size: 16, color: Theme.accent) }
    }

    private func stopRushFlurry() { rushFlurryUntil = -1 }

    private func tickRushFlurry() {
        guard engine.time < rushFlurryUntil, engine.time >= rushNextHit else { return }
        let a = rushFlurrySide, d = 1 - a
        let m = model(a)
        let pool = Moves.string + Moves.finishers
        let clip = pool[rushHitN % pool.count]
        rushHitN += 1
        rushNextHit = engine.time + 0.16
        m.play(clip, speed: max(1, clip.impact / 0.12))
        realDelay(0.12) { [weak self] in
            guard let self else { return }
            let dm = self.model(d)
            dm.react(self.rushHitN % 3 == 0 ? .spin : .head, heavy: false)
            let fw = m.root.simdWorldFront
            VFX.swingArc(at: m.chestWorld + fw * 0.55, forward: fw, color: self.visual(a).aura, size: 1.5,
                         roll: self.rushHitN % 2 == 0 ? 0.5 : -2.3, in: self.fx)
            VFX.impact(at: dm.chestWorld, color: self.visual(a).aura, heavy: self.rushHitN % 4 == 0, in: self.fx, scale: 0.8)
            Sound.play(.hit, pitch: 0.9 + Float(self.rushHitN % 3) * 0.1)
            self.cam.shake = max(self.cam.shake, 0.03)
        }
    }

    /// Finale: the attacker's two teammates appear beside them and all three fire together.
    private func rushFinale(_ s: Int) {
        let d = 1 - s
        rushCamUntil = realTime + 2.2
        slowUntil = realTime + 1.6
        banner(L10n.isZH ? "升龙冲击 · 合体终结" : "RISING RUSH · TEAM FINISH", size: 24, color: Theme.accent)
        let lead = model(s)
        lead.setAura(3)
        var shooters: [FighterModel] = [lead]
        let mates = models[s].indices.filter { $0 != shown[s] }
        for (k, i) in mates.enumerated() {
            let mm = models[s][i]
            guard !engine.sides[s].team[i].isKO else { continue }
            mm.revive()
            mm.root.opacity = 0
            arena.world.addChildNode(mm.root)
            let side: Float = k == 0 ? -1.3 : 1.3
            mm.root.simdPosition = lead.root.simdWorldPosition + SIMD3(side, 0, -0.6)
            mm.root.simdOrientation = lead.root.simdWorldOrientation
            mm.root.runAction(.fadeIn(duration: 0.15))
            mm.afterimage(in: fx)
            mm.play(Moves.specialCharge)
            mm.setAura(3)
            shooters.append(mm)
        }
        lead.play(Moves.specialCharge)
        speedLines(1.4)
        Sound.play(.charge, pitch: 1.1)
        realDelay(0.55) { [weak self] in
            guard let self else { return }
            let target = self.model(d).chestWorld
            for (k, m) in shooters.enumerated() {
                m.play(Moves.specialFire)
                let start = m.handWorld
                let dir = simd_normalize(target - start)
                let beam = VFX.beam(color: k == 0 ? self.visual(s).aura : m.def.look.aura, radius: 0.38, length: simd_length(target - start) + 1)
                beam.simdPosition = start
                beam.simdOrientation = simd_quatf(from: SIMD3(0, 1, 0), to: dir)
                self.fx.addChildNode(beam)
                beam.runAction(.sequence([.wait(duration: 0.7), .fadeOut(duration: 0.2), .removeFromParentNode()]))
            }
            Sound.play(.beam)
            self.cam.shake = max(self.cam.shake, 0.12)
        }
        realDelay(1.25) { [weak self] in
            guard let self else { return }
            VFX.explosion(at: self.model(d).chestWorld, color: self.visual(s).aura, in: self.fx)
            self.whiteFlash()
            self.model(d).react(.launch, heavy: true)
            self.hitStop = max(self.hitStop, 0.22)
            self.cam.shake = max(self.cam.shake, 0.25)
            Sound.play(.explode)
            if Haptics.enabled { Haptics.heavy.impactOccurred() }
            for m in shooters.dropFirst() {
                m.setAura(0)
                m.root.runAction(.sequence([.wait(duration: 0.3), .fadeOut(duration: 0.25), .removeFromParentNode(), .run { $0.opacity = 1 }]))
            }
            lead.setAura(0)
        }
    }

    /// Two expanding shock rings on the ground under a charging fighter.
    private func groundShock(_ s: Int, big: Bool) {
        let m = model(s)
        let ring = SCNNode(geometry: SCNTorus(ringRadius: big ? 0.9 : 0.6, pipeRadius: 0.03))
        ring.geometry?.materials = [Toon.energy(visual(s).aura.lighter(0.4), alpha: 0.9)]
        ring.simdPosition = m.root.simdWorldPosition + SIMD3(0, 0.05, 0)
        fx.addChildNode(ring)
        ring.runAction(.sequence([.group([.scale(to: big ? 3.2 : 2.4, duration: 0.35), .fadeOut(duration: 0.35)]), .removeFromParentNode()]))
        VFX.dust(at: m.root.simdWorldPosition + SIMD3(0, 0.1, 0), scale: big ? 1.1 : 0.7, in: fx)
    }

    /// Rush special: power-up, vanish-dash into the opponent, a blurred flurry (one strike per engine hit, sped up,
    /// afterimages every other hit) and a launching finisher with an explosion.
    private func scheduleRushSpecial(_ s: Int, act: BattleCore.Action, sig: CardSig, ultimate: Bool) {
        let m = model(s)
        let def = visual(s)
        m.play(Moves.specialCharge)
        m.setAura(3)
        groundShock(s, big: ultimate)
        let first = act.times.first ?? engine.time
        // Close in visually just before the first hit (render-only lunge; rules keep their distance).
        pending.append(Pending(at: first - 0.14, side: s, start: act.start) { [weak self] in
            guard let self else { return }
            m.afterimage(in: self.fx)
            self.ghostTrail(m)
            self.rushUntil[s] = self.engine.time + (act.times.last ?? first) - first + 0.45
            VFX.dashBurst(at: m.root.simdWorldPosition, forward: m.root.simdWorldFront, color: def.aura, in: self.fx)
            Sound.play(.dodge, pitch: 0.9)
        })
        let n = act.times.count
        let pool = sig.strikes + Moves.string
        for (i, t) in act.times.enumerated() {
            let last = i == n - 1
            let clip = last ? (ultimate ? Moves.smash : Moves.uppercut) : pool[i % pool.count]
            hitClips[s][i] = clip
            let gap = i > 0 ? t - act.times[i - 1] : 0.15
            let speed = max(1, clip.impact / max(0.05, gap * 0.85))
            pending.append(Pending(at: t - clip.impact / speed, side: s, start: act.start) { [weak self] in
                m.play(clip, speed: speed)
                if i % 2 == 1, let self { m.afterimage(in: self.fx) }
                Sound.play(.whoosh, pitch: last ? 0.8 : 1.25)
            })
        }
        pending.append(Pending(at: (act.times.last ?? first) + 0.02, side: s, start: act.start) { [weak self] in
            guard let self else { return }
            VFX.explosion(at: self.model(1 - s).chestWorld, color: def.aura, in: self.fx)
            self.cam.shake = max(self.cam.shake, ultimate ? 0.12 : 0.09)
            self.hitStop = max(self.hitStop, 0.1)
            Sound.play(.explode)
        })
    }

    // MARK: - Teleport (瞬移)

    /// Teleport fighter `s`: departs now, `move` repositions it while it's gone, then it springs in (see `Teleport`).
    /// `k` < 1 compresses the beats for fast rushes. The arrival always runs (even if the action is interrupted), so a
    /// fighter can never be left invisible.
    private func teleport(_ s: Int, k: Double = 1, move: @escaping () -> Void) {
        let m = model(s)
        let color = visual(s).aura
        let from = m.chestWorld
        // Body animations are SceneKit actions (real time): stretch them while the game runs in slow motion.
        let real = realTime < slowUntil ? 1 / Self.slowRate : 1
        Teleport.departFX(m, color: color, in: fx)
        m.teleportOut(duration: Teleport.outTime * k * real)
        pending.append(Pending(at: engine.time + Teleport.leadTime * k, side: s, start: nil) { [weak self] in
            guard let self else { return }
            move()
            self.placeModels(dt: 0)
            Teleport.trail(from: from, to: m.chestWorld, color: color, in: self.fx)
            Teleport.arriveFX(m, color: color, in: self.fx)
            m.teleportIn(duration: Teleport.inTime * k * (self.realTime < self.slowUntil ? 1 / Self.slowRate : 1))
            self.cam.shake = max(self.cam.shake, 0.035)
            if s == 0, Haptics.enabled { Haptics.light.impactOccurred() }
        })
    }

    // MARK: - Wave-2 specials

    /// Nyx — phantom rush: she blinks around the opponent between hits (side, other side, behind, …), each strike from
    /// a new angle with a vanish streak at both ends, and finishes with a heel drop from above.
    private func schedulePhantomSpecial(_ s: Int, act: BattleCore.Action, sig: CardSig, ultimate: Bool) {
        let m = model(s)
        let def = visual(s)
        m.play(Moves.specialCharge)
        m.setAura(3)
        groundShock(s, big: ultimate)
        let first = act.times.first ?? engine.time
        let end = (act.times.last ?? first) + 0.3
        let n = act.times.count
        let angles: [Float] = [1.6, -1.6, 3.1, 0.8, -2.4, 2.4, -0.8, 0.4]
        let pool = sig.strikes + Moves.string
        // Special hits come every 0.07 s: the flurry plays in slow motion so every teleport reads.
        let lastT = act.times.last ?? first
        pending.append(Pending(at: first - 0.25, side: s, start: act.start) { [weak self] in
            guard let self else { return }
            self.slowUntil = max(self.slowUntil, self.realTime + (lastT - first + 0.45) / Self.slowRate)
            self.wideCamUntil = max(self.wideCamUntil, self.slowUntil + 0.3)
        })
        var blinkCount = 0
        for (i, t) in act.times.enumerated() {
            let last = i == n - 1
            let clip = last ? Moves.heelDrop : pool[i % pool.count]
            hitClips[s][i] = clip
            let gap = i > 0 ? t - act.times[i - 1] : 0.25
            // Teleports: into the first blow (from home, during the startup), every third blow, and the finisher
            // (from above). Mid-flurry ones leave right as the previous blow lands — hit, vanish, reappear, hit.
            let blink = i == 0 || last || i % 3 == 0
            var windUp = min(clip.impact, gap * 0.8)
            if blink {
                let k: Double = i == 0 ? 1 : 0.45
                let departAt = i == 0 ? t - 0.06 - Teleport.leadTime - 0.02 : act.times[i - 1] + 0.005
                if i > 0 { windUp = max(0.012, t - (departAt + Teleport.leadTime * k)) } else { windUp = 0.06 }
                let angle = last ? Float(0.15) : angles[blinkCount % angles.count]
                blinkCount += 1
                pending.append(Pending(at: departAt, side: s, start: act.start) { [weak self] in
                    guard let self else { return }
                    self.teleport(s, k: k) {
                        self.blinkUntil[s] = max(self.engine.time + 0.2, end)
                        self.blinkAngle[s] = angle
                        if last {
                            // Reappear high above for the falling heel drop.
                            self.lift[s] = 1.7
                            self.liftTarget[s] = 0
                            self.liftRate[s] = 14
                            self.liftUntil[s] = end
                        }
                    }
                })
            }
            let speed = max(1, clip.impact / max(0.012, windUp))
            pending.append(Pending(at: t - clip.impact / speed, side: s, start: act.start) {
                m.play(clip, speed: speed)
                Sound.play(.whoosh, pitch: last ? 0.85 : 1.3)
            })
            pending.append(Pending(at: t, side: s, start: act.start) { [weak self] in
                guard let self else { return }
                let fw = m.root.simdWorldFront
                VFX.swingArc(at: m.chestWorld + fw * 0.55, forward: fw, color: def.aura, size: last ? 2.2 : 1.3,
                             roll: i % 2 == 0 ? 0.5 : -2.3, in: self.fx)
                self.cam.shake = max(self.cam.shake, last ? 0.1 : 0.03)
            })
        }
        pending.append(Pending(at: (act.times.last ?? first) + 0.02, side: s, start: act.start) { [weak self] in
            guard let self else { return }
            VFX.explosion(at: self.model(1 - s).chestWorld, color: def.aura, in: self.fx)
            self.hitStop = max(self.hitStop, 0.1)
            Sound.play(.explode)
        })
        // Teleport home when it's over (also after an interruption).
        pending.append(Pending(at: end, side: s, start: nil) { [weak self] in
            guard let self, self.blinkUntil[s] > 0 else { return }
            self.blinkUntil[s] = self.engine.time + Teleport.leadTime + 0.05
            self.teleport(s, k: 0.9) { self.blinkUntil[s] = 0 }
        })
    }

    /// Rook — meteor drop: charge, leap out of the arena, dive back down fist-first onto the opponent (crater, shock
    /// rings, debris), then hammer them into the ground; the last blow is a double-handed smash.
    private func scheduleMeteorSpecial(_ s: Int, act: BattleCore.Action, sig: CardSig, ultimate: Bool) {
        let m = model(s)
        let def = visual(s)
        m.play(Moves.specialCharge)
        m.setAura(3)
        groundShock(s, big: true)
        let first = act.times.first ?? engine.time
        let end = (act.times.last ?? first) + 0.4
        let n = act.times.count
        let leapAt = engine.time + max(0.05, (first - engine.time) * 0.3)
        pending.append(Pending(at: leapAt, side: s, start: act.start) { [weak self] in
            guard let self else { return }
            let base = m.root.simdWorldPosition
            VFX.pillar(at: base, color: def.aura, in: self.fx)
            VFX.dust(at: base + SIMD3(0, 0.1, 0), scale: 1.4, in: self.fx)
            m.play(Moves.uppercut)
            self.wideCamUntil = max(self.wideCamUntil, self.realTime + (end - self.engine.time) + 0.2)
            self.liftTarget[s] = ultimate ? 13 : 10
            self.liftRate[s] = 5
            self.liftUntil[s] = end
            self.cam.shake = max(self.cam.shake, 0.06)
            Sound.play(.whoosh, pitch: 0.6)
        })
        // Dive: close in over the opponent and fall fast, fist glowing.
        let fist = VFX.chargeIn(color: def.aura, radius: 0.6)
        pending.append(Pending(at: first - 0.3, side: s, start: act.start) { [weak self] in
            guard let self else { return }
            self.rushUntil[s] = end
            self.liftTarget[s] = 0
            self.liftRate[s] = 9
            m.play(Moves.meteorDive)
            m.fistR.addChildNode(fist)
            Sound.play(.whoosh, pitch: 0.5)
        })
        let pool = sig.strikes
        for (i, t) in act.times.enumerated() {
            let last = i == n - 1
            let clip = i == 0 ? Moves.craterPunch : (last ? Moves.smash : pool[i % pool.count])
            hitClips[s][i] = clip
            let gap = i > 0 ? t - act.times[i - 1] : 0.3
            let speed = max(1, clip.impact / max(0.05, gap * 0.85))
            if i > 0 {
                pending.append(Pending(at: t - clip.impact / speed, side: s, start: act.start) {
                    m.play(clip, speed: speed)
                    Sound.play(.whoosh, pitch: last ? 0.7 : 1.0)
                })
            }
            pending.append(Pending(at: t, side: s, start: act.start) { [weak self] in
                guard let self else { return }
                let ground = self.model(1 - s).root.simdWorldPosition
                if i == 0 {
                    // Landing: snap to the ground, crater + double shock ring + debris.
                    self.lift[s] = 0
                    m.play(Moves.craterPunch)
                    fist.removeFromParentNode()
                    self.groundShock(s, big: true)
                    self.groundShock(1 - s, big: true)
                    VFX.explosion(at: ground + SIMD3(0, 0.3, 0), color: def.aura, in: self.fx)
                    VFX.dust(at: ground + SIMD3(0, 0.1, 0), scale: 1.6, in: self.fx)
                    self.cam.shake = max(self.cam.shake, ultimate ? 0.16 : 0.13)
                    self.hitStop = max(self.hitStop, 0.09)
                    Sound.play(.boom)
                } else {
                    VFX.dust(at: ground + SIMD3(0, 0.1, 0), scale: last ? 1.3 : 0.6, in: self.fx)
                    self.cam.shake = max(self.cam.shake, last ? 0.12 : 0.04)
                }
            })
        }
        pending.append(Pending(at: (act.times.last ?? first) + 0.02, side: s, start: act.start) { [weak self] in
            guard let self else { return }
            VFX.explosion(at: self.model(1 - s).chestWorld, color: def.aura, in: self.fx)
            self.hitStop = max(self.hitStop, 0.1)
            Sound.play(.explode)
        })
        pending.append(Pending(at: end, side: s, start: nil) { fist.removeFromParentNode() })
    }

    /// Orion — star rain: an arm raised to the sky calls a ring of light lances above the opponent; on the
    /// command each lance dives onto them (one per hit), and a giant lance finishes.
    private func scheduleStarRainSpecial(_ s: Int, act: BattleCore.Action, ultimate: Bool) {
        let m = model(s)
        let def = visual(s)
        m.play(Moves.skySummon)
        m.setAura(3)
        groundShock(s, big: ultimate)
        Sound.play(.charge, pitch: 1.1)
        let first = act.times.first ?? engine.time
        let n = max(1, act.times.count)
        let center = model(1 - s).root.simdWorldPosition
        var lances: [SCNNode] = []
        for i in 0..<n {
            let last = i == n - 1
            let r: Float = last ? (ultimate ? 0.42 : 0.32) : 0.09
            let len: Float = last ? 4.2 : 2.2
            let lance = VFX.beam(color: def.aura, radius: r, length: len)
            let a = Float(i) / Float(max(1, n - 1)) * 2 * .pi
            let ring: Float = last ? 0 : 2.2
            lance.simdPosition = center + SIMD3(cos(a) * ring, 8.5 + len, sin(a) * ring)
            // Point at the opponent from the start (the beam extends along +Y of its holder).
            let d = simd_normalize(center + SIMD3(0, 1.3, 0) - lance.simdPosition)
            lance.simdOrientation = simd_quatf(from: SIMD3(0, 1, 0), to: d)
            lance.opacity = 0
            lance.simdScale = SIMD3(repeating: 0.3)
            fx.addChildNode(lance)
            lance.runAction(.sequence([.wait(duration: Double(i) * 0.05),
                                       .group([.fadeIn(duration: 0.25), .scale(to: 1, duration: 0.25)])]))
            lances.append(lance)
        }
        let lanceNodes = lances
        pending.append(Pending(at: first - 0.3, side: s, start: act.start) {
            m.play(Moves.skyCommand)
            Sound.play(.zap, pitch: 0.8)
        })
        for (i, t) in act.times.enumerated() where i < lanceNodes.count {
            let last = i == n - 1
            let lance = lanceNodes[i]
            let fall = last ? 0.22 : 0.16
            pending.append(Pending(at: t - fall, side: s, start: act.start) { [weak self] in
                guard let self else { return }
                var target = self.model(1 - s).chestWorld
                if !last { target += SIMD3(Float.random(in: -0.25...0.25), Float.random(in: -0.3...0.2), Float.random(in: -0.25...0.25)) }
                let d = simd_normalize(target - lance.simdPosition)
                let len: Float = last ? 4.2 : 2.2
                lance.removeAllActions()
                lance.opacity = 1
                lance.simdScale = SIMD3(repeating: 1)
                lance.simdOrientation = simd_quatf(from: SIMD3(0, 1, 0), to: d)
                let end = target - d * len
                lance.runAction(.move(to: SCNVector3(end.x, end.y, end.z), duration: fall))
            })
            pending.append(Pending(at: t, side: s, start: act.start) { [weak self] in
                guard let self else { return }
                let p = self.model(1 - s).chestWorld
                VFX.impact(at: p, color: def.aura, heavy: last, in: self.fx, dir: SIMD3(0, -1, 0), scale: last ? 1.4 : 0.8)
                lance.runAction(.sequence([.group([.fadeOut(duration: 0.15), .scale(to: 0.2, duration: 0.15)]), .removeFromParentNode()]))
                self.cam.shake = max(self.cam.shake, last ? 0.12 : 0.03)
                if last {
                    VFX.pillar(at: self.model(1 - s).root.simdWorldPosition, color: def.aura, in: self.fx)
                    VFX.explosion(at: p, color: def.aura, in: self.fx)
                    self.hitStop = max(self.hitStop, 0.1)
                    Sound.play(.explode)
                } else {
                    Sound.play(.zap, pitch: 1.2 + 0.05 * Float(i))
                }
            })
        }
        // Clean up lances that never fell (interrupted).
        pending.append(Pending(at: (act.times.last ?? first) + 0.5, side: s, start: nil) {
            for l in lanceNodes { l.removeFromParentNode() }
        })
    }

    /// Ivy — bloom sphere: both arms overhead gather a swelling sphere of light and petals, then she hurls it; it
    /// engulfs the opponent (one burst per hit) and blooms into an explosion.
    private func scheduleBloomSpecial(_ s: Int, act: BattleCore.Action, ultimate: Bool) {
        let m = model(s)
        let def = visual(s)
        m.play(Moves.sphereLift)
        m.setAura(3)
        groundShock(s, big: ultimate)
        Sound.play(.charge, pitch: 0.9)
        let first = act.times.first ?? engine.time
        let travel = 0.32
        let sphere = SCNNode()
        sphere.addChildNode(VFX.projectile(color: def.aura, radius: 0.55))
        sphere.addChildNode(VFX.chargeIn(color: def.aura, radius: 1.1))
        sphere.simdPosition = m.root.simdWorldPosition + SIMD3(0, 2.9 * m.def.look.height, 0)
        sphere.simdScale = SIMD3(repeating: 0.2)
        fx.addChildNode(sphere)
        FXLight.follow(sphere, in: fx, color: FXLight.hot(def.aura), intensity: ultimate ? 2200 : 1600, range: 5.5,
                       duration: (act.times.last ?? first) - engine.time + 0.1, pulse: 0.25)
        let grow = max(0.2, first - engine.time - travel)
        sphere.runAction(.scale(to: ultimate ? 2.6 : 1.9, duration: grow))
        pending.append(Pending(at: first - travel, side: s, start: act.start) { [weak self] in
            guard let self else { return }
            m.play(Moves.sphereThrow)
            let target = self.model(1 - s).chestWorld
            sphere.removeAllActions()
            sphere.runAction(.move(to: SCNVector3(target.x, target.y, target.z), duration: travel))
            Sound.play(.whoosh, pitch: 0.6)
        })
        let n = act.times.count
        for (i, t) in act.times.enumerated() {
            let last = i == n - 1
            pending.append(Pending(at: t, side: s, start: act.start) { [weak self] in
                guard let self else { return }
                let p = self.model(1 - s).chestWorld
                sphere.simdPosition = p
                sphere.runAction(.sequence([.scale(by: 1.12, duration: 0.04), .scale(by: 1 / 1.12, duration: 0.06)]))
                VFX.impact(at: p + SIMD3(Float.random(in: -0.4...0.4), Float.random(in: -0.4...0.4), Float.random(in: -0.4...0.4)),
                           color: def.aura, heavy: last, in: self.fx, scale: 0.7)
                self.cam.shake = max(self.cam.shake, last ? 0.12 : 0.02)
                if last {
                    VFX.explosion(at: p, color: def.aura, in: self.fx)
                    VFX.pillar(at: self.model(1 - s).root.simdWorldPosition, color: def.aura, in: self.fx)
                    sphere.runAction(.sequence([.group([.scale(to: 0.1, duration: 0.2), .fadeOut(duration: 0.2)]), .removeFromParentNode()]))
                    self.hitStop = max(self.hitStop, 0.1)
                    Sound.play(.explode)
                }
            })
        }
        pending.append(Pending(at: (act.times.last ?? first) + 0.5, side: s, start: nil) { sphere.removeFromParentNode() })
    }

    // MARK: - Engine events → presentation

    private func handle(_ events: [BattleEvent]) {
        for e in events { handle(e) }
        // A card that did not dash in (blast / special / support, or a strike already in range) still opens with a lunge.
        for s in 0..<2 {
            if let card = lungeQueued[s] { startLunge(s, card: card) }
            lungeQueued[s] = nil
        }
    }

    private func startLunge(_ s: Int, card: ArtsCard) {
        let m = model(s)
        let style = FightStyle.of(m.def)
        switch card.kind {
        case .strike: lungeDist[s] = 0.55
        case .blast: lungeDist[s] = 0.85
        case .special: lungeDist[s] = 0.9
        case .ultimate: lungeDist[s] = 1.2
        case .support: lungeDist[s] = 0.5
        }
        lungeStart[s] = engine.time
        flightUntil[s] = engine.time + 0.2
        flightTilt[s] = style.flightPitch * 0.55
        // Specials / ultimates / supports stage their own body animation; strikes and blasts snap into the style's lunge
        // pose (their first blow / shot takes over from it).
        if card.kind == .strike || card.kind == .blast { m.play(style.forwardLunge) }
        dashAura(s, duration: 0.2)
        Sound.play(.whoosh, pitch: 1.15)
    }

    /// Forward lunge offset: snap out (0.1 s), hold, ease back by 0.55 s.
    private func lungeOffset(_ s: Int) -> Float {
        let t = Float(engine.time - lungeStart[s])
        guard t >= 0, t < 0.55 else { return 0 }
        if t < 0.1 { let u = t / 0.1; return lungeDist[s] * (1 - (1 - u) * (1 - u)) }
        if t < 0.25 { return lungeDist[s] }
        let v = (t - 0.25) / 0.3
        return lungeDist[s] * (1 - v * v * (3 - 2 * v))
    }

    /// The voice of the fighter currently out on side `s`.
    private func vo(_ s: Int) -> VoiceLines.Voice { VoiceLines.voice(for: engine.sides[s].current.def) }

    private func handle(_ e: BattleEvent) {
        switch e {
        case .cardPlayed(let s, let card, _):
            lungeQueued[s] = card
            switch card.kind {
            case .strike: VoiceLines.attack(vo(s), side: s, other: vo(1 - s))
            case .blast: VoiceLines.attack(vo(s), side: s, other: vo(1 - s), chance: 0.35)
            default: break
            }
            if s == 0 { Sound.play(.card) } else {
                callout((L10n.isZH ? "对手 · " : "Foe · ") + CoreVisuals.cardName(card), color: CoreVisuals.kindColor(card.kind),
                        symbol: CoreVisuals.kindSymbol(card.kind))
            }
        case .dash(let s, let duration):
            // Chase dash (the card's dash in, e.g. after a knockback): burst out of a shock ring wrapped in aura.
            // Long chase: the style's burst (coil → launch → held flight pose); short ones: the lunge pose.
            lungeQueued[s] = nil
            let m = model(s)
            let style = FightStyle.of(m.def)
            m.play(duration >= 0.16 ? style.burst : style.forwardLunge)
            ghostTrail(s)
            flightUntil[s] = engine.time + duration + 0.04
            flightTilt[s] = duration >= 0.16 ? style.flightPitch : style.flightPitch * 0.7
            dashAura(s, duration: duration)
            if s == 0 {
                cam.dashPulse(now: engine.time, duration: duration)
                speedLines(duration + 0.15)
            }
            Sound.play(.dodge)
            Sound.play(.charge, pitch: 1.6)
            VoiceLines.jump(vo(s), side: s, other: vo(1 - s))
        case .shotsCancelled(let s, let meet):
            // Two blasts met mid-air: the enemy's oldest shot bursts against ours.
            let m = model(s), o = model(1 - s)
            VFX.muzzle(at: m.handWorld, color: visual(s).aura, size: 0.8 * camScale(m.handWorld), in: fx)
            shotNodes[1 - s].removeAll { $0.parent == nil }
            var p = m.chestWorld + (o.chestWorld - m.chestWorld) * Float(meet)
            if !shotNodes[1 - s].isEmpty {
                let n = shotNodes[1 - s].removeFirst()
                p = n.presentation.simdWorldPosition
                n.removeAllActions()
                n.removeFromParentNode()
            }
            VFX.impact(at: p, color: visual(s).aura.lighter(0.3), heavy: true, in: fx, scale: camScale(p) * 1.2)
            VFX.smokePuff(at: p, size: 0.6, in: fx)
            Sound.play(.blast, pitch: 0.8, volume: 0.8)
            cam.shake = max(cam.shake, 0.04)
        case .superClash(let w, let byHand, let scores):
            // Big moves released together: one goes through.
            let mid = (model(0).chestWorld + model(1).chestWorld) / 2
            VFX.explosion(at: mid, color: UIColor.white, in: fx)
            impactFrame(0.2)
            cam.shake = max(cam.shake, 0.15)
            hitStop = max(hitStop, 0.15)
            let how = byHand
                ? (L10n.isZH ? "手牌比拼 \(scores[0]) : \(scores[1])" : "HAND CHECK \(scores[0]) : \(scores[1])")
                : (L10n.isZH ? "随机判定" : "RANDOM")
            callout((L10n.isZH ? "必杀对撞 · " : "CLASH OF MOVES · ") + how + (w == 0 ? (L10n.isZH ? " · 我方胜" : " · YOU WIN") : (L10n.isZH ? " · 对手胜" : " · FOE WINS")),
                    color: w == 0 ? Theme.accent : Theme.hpEnemy, symbol: "bolt.trianglebadge.exclamationmark.fill")
            Sound.play(.explode, pitch: 1.1)
            Haptics.hitstop(3)
            model(1 - w).setAura(0)
        case .shotFired(let s, let travel, let big):
            shot(from: s, travel: travel, big: big)
        case .hit(let h):
            hit(h)
        case .warning(let s, let lead):
            if s == 0 {
                warnUntil = engine.time + lead + 0.1
                Sound.play(.ui, pitch: 1.8)
                Haptics.light.impactOccurred()
            }
        case .vanished(let s):
            let m = model(s)
            if s == 0 { cam.vanishCut(cameraContext(), vanisher: m.root.simdWorldPosition) }
            // Cyan vanish vortex around the fighter.
            let ring = SCNNode(geometry: SCNTorus(ringRadius: 0.7, pipeRadius: 0.035))
            ring.geometry?.materials = [Toon.energy(UIColor(hex: 0x7FE8FF), alpha: 0.85)]
            ring.simdPosition = m.root.simdWorldPosition + SIMD3(0, 1.1, 0)
            ring.simdEulerAngles = SIMD3(0.35, 0, 0)
            fx.addChildNode(ring)
            ring.runAction(.sequence([.group([.scale(to: 2.0, duration: 0.28), .rotateBy(x: 0, y: 3, z: 0, duration: 0.28),
                                              .fadeOut(duration: 0.28)]), .removeFromParentNode()]))
            // Teleport out of the line of attack to the side.
            let side: Float = lateral[s] >= 0 ? -1 : 1
            teleport(s, k: 0.85) { [weak self] in self?.lateral[s] = side * 1.5 }
            popup(L10n.isZH ? "瞬身！" : "VANISH!", over: s, color: Theme.energy, size: 20)
            Sound.play(.dodge)
            VoiceLines.vanish(vo(s), side: s, other: vo(1 - s))
            if s == 0 { Haptics.heavy.impactOccurred(intensity: 0.6) }
        case .whiff(let s):
            model(s).play(Moves.stepBack)
            popup(L10n.isZH ? "落空" : "MISS", over: s, color: Theme.text2, size: 15)
        case .sidestep(let s, let dir):
            lateral[s] += Float(dir) * 0.9
            model(s).sidestep(Float(dir))
            ghostTrail(s, count: 2)
            Sound.play(.dodge, pitch: 1.3)
        case .support(let s, let effect):
            let m = model(s)
            // Power-up: coil, then flex with a light pillar, ground ring and burst.
            m.play(Moves.powerUp)
            m.setAura(3)
            realDelay(0.9) { m.setAura(0) }
            realDelay(0.12) { [weak self] in
                guard let self else { return }
                VFX.pillar(at: m.root.simdWorldPosition, color: self.visual(s).aura, in: self.fx)
                self.groundShock(s, big: true)
                m.impactStretch()
                self.cam.shake = max(self.cam.shake, 0.04)
            }
            callout((s == 0 ? "" : (L10n.isZH ? "对手 · " : "Foe · ")) + supportText(effect), color: Theme.effect, symbol: "arrow.up.circle.fill")
            Sound.play(.charge)
            VoiceLines.powerUp(vo(s), side: s, other: vo(1 - s))
        case .armorBreak(let s):
            callout(L10n.isZH ? "霸体 · 无视气弹" : "SUPER ARMOR", color: Theme.accent, symbol: "shield.fill")
            Sound.play(.crack, pitch: 0.7)
        case .countered(let s):
            popup(L10n.isZH ? "防反！" : "COUNTER!", over: s, color: Theme.special, size: 22)
            callout(L10n.isZH ? "防反成功 · 对手冻结" : "COUNTER · FROZEN", color: Theme.special, symbol: "snowflake")
            model(1 - s).react(.head, heavy: false)
            Sound.play(.heavy, pitch: 1.2)
            hitStop = 0.12
        case .shieldBlocked(let s):
            callout(s == 0 ? "BLOCK" : (L10n.isZH ? "对手护盾 BLOCK" : "Foe BLOCK"), color: UIColor(hex: 0x6FC3FF), symbol: "shield.lefthalf.filled")
        case .cinematic(let s, let card):
            // Cut-in banner first (the engine holds the move's startup for it), then the move's own animation.
            let ult = card.kind == .ultimate
            let kindName = ult ? (L10n.isZH ? "究极技" : "ULTIMATE") : (L10n.isZH ? "必杀技" : "SPECIAL")
            let left = ult ? (L10n.isZH ? " · 剩余 \(engine.ultimatesLeft(side: s)) 次" : " · \(engine.ultimatesLeft(side: s)) left") : ""
            cutIn(side: s, title: CoreVisuals.cardName(card), subtitle: kindName + left,
                  color: CoreVisuals.kindColor(card.kind), hold: ult ? 0.7 : 0.45, ultimate: ult)
            Sound.play(ult ? .ultimate : .charge)
            // The fighter shouts her move's name with the banner.
            let v = vo(s), o = vo(1 - s)
            realDelay(0.12) { VoiceLines.special(v, side: s, other: o, ultimate: ult) }
            if s == 0 { Haptics.rigid.impactOccurred() }
        case .ko(let s, _):
            model(s).ko()
            Sound.play(.ko)
            VoiceLines.ko(vo(s), side: s, other: vo(1 - s))
            // One fighter left on a team: the announcer calls the final round.
            if !engine.sides[s].allKO, engine.sides[s].team.filter({ !$0.isKO }).count == 1 {
                realDelay(1.5) { VoiceLines.announce("final_round") }
            }
            hitStop = 0.2
            slowUntil = realTime + 0.9
            banner(L10n.isZH ? "击倒！" : "K.O.", size: 34, color: Theme.hpEnemy)
        case .tenacity(let s):
            popup(L10n.isZH ? "坚韧！" : "TENACITY!", over: s, color: Theme.accent, size: 20)
        case .switched(let s, let to):
            let incoming = VoiceLines.voice(for: engine.sides[s].team[to].def)
            realDelay(1.0) { [weak self] in
                self?.showMember(s, to)
                VoiceLines.tagIn(incoming, side: s)
            }
        case .tagged(let s, let to, let cover, let special):
            showMember(s, to, cover: cover)
            VoiceLines.tagIn(VoiceLines.voice(for: engine.sides[s].team[to].def), side: s)
            if cover {
                callout(special ? (L10n.isZH ? "特殊援护！对手被击退 · SPECIAL COVER" : "SPECIAL COVER!")
                                : (L10n.isZH ? "援护换人 · COVER CHANGE" : "COVER CHANGE"),
                        color: special ? Theme.accent : Theme.energy, symbol: "person.2.fill")
                if s == 0 { Haptics.medium.impactOccurred() }
                if special { cam.shake = max(cam.shake, 0.12) }
            }
        case .battleOver(let w):
            finish(winner: w)
        case .comboEnded(let s, let hits):
            if s == 0 && hits >= 4 { popup(L10n.f("core.comboTotal", hits), over: 1, color: Theme.accent, size: 18, rise: 1.6) }
        case .stepped(let s, let forward, let duration):
            let m = model(s)
            if forward {
                m.play(m.forwardDashClip)
                VFX.dashBurst(at: m.root.simdWorldPosition, forward: m.root.simdWorldFront, color: visual(s).aura, in: fx)
                dashAura(s, duration: duration)
                if s == 0 {
                    cam.dashPulse(now: engine.time, duration: duration)
                    speedLines(duration + 0.1)
                }
            } else {
                m.play(Moves.backDash)
                VFX.dust(at: m.root.simdWorldPosition + SIMD3(0, 0.1, 0), scale: 0.5, in: fx)
            }
            Sound.play(.dodge, pitch: forward ? 1.1 : 0.9)
        case .knockedDown(let s):
            // Combo over: land on the back and stay down for a beat (invulnerable in the rules).
            let m = model(s)
            m.play(Moves.downLand)
            realDelay(0.1) { [weak self] in
                guard let self else { return }
                VFX.dust(at: m.root.simdWorldPosition + SIMD3(0, 0.1, 0), scale: 1.0, in: self.fx)
                Sound.play(.thud, pitch: 0.85, volume: 0.7)
                self.cam.shake = max(self.cam.shake, 0.03)
            }
        case .recovered(let s):
            // Back up: sit up, plant a knee, rise into guard.
            model(s).play(Moves.getUp)
            Sound.play(.dodge, pitch: 0.9, volume: 0.6)
        case .stunApplied(let s, let duration):
            stunStars(s, duration: duration)
            popup(L10n.isZH ? "眩晕" : "STUN", over: s, color: Theme.accent, size: 18)
        case .paralyzed(let s, let duration):
            paralysisUntil[s] = engine.time + duration
            popup(L10n.isZH ? "麻痹" : "PARALYZED", over: s, color: UIColor(hex: 0xF2E15C), size: 18)
        case .paralysisJolt(let s):
            let m = model(s)
            m.react(.head, heavy: false)
            VFX.impact(at: m.chestWorld, color: UIColor(hex: 0xF2E15C), heavy: false, in: fx, dir: SIMD3(0, 1, 0), scale: 0.6)
            Sound.play(.crack, pitch: 1.6)
        case .gaugeTriggered(let s, let type):
            let m = model(s)
            let foe = s == 0 ? "" : (L10n.isZH ? "对手 · " : "Foe · ")
            // Unique gauge: cut-in banner, then the gauge's own animation.
            let left = engine.gaugeTriggersLeft(side: s)
            let sub = (L10n.isZH ? "特殊量表 · 剩余 \(left)/3" : "UNIQUE GAUGE · \(left)/3 left")
            let base = m.root.simdWorldPosition
            switch type {
            case .attack:
                let c = UIColor(hex: 0xFF7340)
                cutIn(side: s, title: foe + (L10n.isZH ? "攻击爆发" : "ATTACK BURST"),
                      subtitle: sub + (L10n.isZH ? " · +40 气 · 伤害+25%" : " · +40 KI · +25% DMG"), color: c, hold: 0.45)
                // Flaring power-up: crouch-roar, flame aura, pillar, ground shock.
                m.play(Moves.powerUp)
                m.setAura(3)
                realDelay(1.4) { m.setAura(0) }
                VFX.pillar(at: base, color: c, in: fx)
                groundShock(s, big: true)
                FXLight.flash(in: fx, at: base + SIMD3(0, 1.2, 0), color: FXLight.hot(c), intensity: 1600, range: 6, duration: 0.5)
                cam.fovPunch(4)
                Sound.play(.boom, pitch: 1.2, volume: 0.7)
            case .counter:
                let c = UIColor(hex: 0xC49BFF)
                cutIn(side: s, title: foe + (L10n.isZH ? "受击反制" : "COUNTER"), subtitle: sub, color: c, hold: 0.35)
                // Catch the blow and answer with a rising strike: the attacker is launched.
                m.play(Moves.uppercut)
                model(1 - s).react(.launch, heavy: true)
                VFX.impact(at: model(1 - s).chestWorld, color: c, heavy: true, in: fx, scale: 1.4)
                groundShock(s, big: true)
                hitStop = max(hitStop, 0.12)
                cam.shake = max(cam.shake, 0.12)
                Sound.play(.heavy)
            case .release:
                let c = UIColor(hex: 0x66C0FF)
                cutIn(side: s, title: foe + (L10n.isZH ? "形态解放" : "OVERLOAD FORM"),
                      subtitle: sub + (L10n.isZH ? " · 伤害+30%" : " · +30% DMG"), color: c, hold: 0.6, ultimate: true)
                // Transformation: a brief slow beat, power-up roar, energy explosion and a lasting glow.
                m.play(Moves.powerUp)
                slowUntil = max(slowUntil, realTime + 0.5)
                realDelay(0.25) { [weak self] in
                    guard let self else { return }
                    VFX.explosion(at: m.chestWorld, color: c, in: self.fx)
                    VFX.pillar(at: base, color: c, in: self.fx)
                    m.setPowered(true)
                    self.cam.shake = max(self.cam.shake, 0.12)
                    Haptics.hitstop(3)
                }
                Sound.play(.ultimate, pitch: 1.1)
            case .autoEvade:
                break
            }
            Sound.play(.charge)
        case .autoEvaded(let s):
            cutIn(side: s, title: (s == 0 ? "" : (L10n.isZH ? "对手 · " : "Foe · ")) + (L10n.isZH ? "自动闪避" : "AUTO EVADE"),
                  subtitle: L10n.isZH ? "特殊量表 · 剩余 \(engine.gaugeTriggersLeft(side: s))/3" : "UNIQUE GAUGE · \(engine.gaugeTriggersLeft(side: s))/3 left",
                  color: UIColor(hex: 0xBFD8FF), hold: 0.3)
            let m = model(s)
            m.afterimage(in: fx)
            ghostTrail(m)
            lateral[s] = (lateral[s] >= 0 ? -1 : 1) * 1.3
            popup(L10n.isZH ? "自动闪避" : "AUTO EVADE", over: s, color: UIColor(hex: 0xDDE6FF), size: 18)
            Sound.play(.dodge)
        case .clashStarted:
            startClashShow()
        case .clashLocked(let s, let score):
            popup("\(score)", over: s, color: s == 0 ? Theme.accent : Theme.hpEnemy, size: 22)
            Sound.play(.ui, pitch: 1.2)
            model(s).impactStretch()
        case .clashResolved(let w, let scores):
            endClashShow(winner: w)
            if let w {
                banner((w == 0 ? (L10n.isZH ? "拼招胜利 " : "CLASH WON ") : (L10n.isZH ? "拼招落败 " : "CLASH LOST ")) + "\(scores[0]) : \(scores[1])",
                       size: 22, color: w == 0 ? Theme.accent : Theme.hpEnemy)
            } else {
                banner(L10n.isZH ? "拼招平手" : "CLASH DRAW", size: 22)
            }
        case .rushStarted(let s):
            banner(L10n.isZH ? "升龙冲击！" : "RISING RUSH!", size: 30, color: Theme.accent)
            VoiceLines.rush(vo(s), side: s, other: vo(1 - s))
            let m = model(s)
            m.setAura(3)
            m.play(Moves.powerUp)
            VFX.pillar(at: m.root.simdWorldPosition, color: visual(s).aura, in: fx)
            groundShock(s, big: true)
            realDelay(0.35) { [weak self] in
                guard let self else { return }
                m.afterimage(in: self.fx)
                self.ghostTrail(m)
                self.rushUntil[s] = self.engine.time + 0.5
                m.play(Moves.flyingKick)
                Sound.play(.dodge, pitch: 0.8)
            }
            Sound.play(.charge)
        case .rushMissed(let s):
            model(s).setAura(0)
            popup(L10n.isZH ? "落空" : "MISS", over: s, color: Theme.text2, size: 16)
        case .rushGuessing(let d, let until):
            startRushFlurry(attacker: 1 - d, until: until)
        case .rushParried(let s):
            stopRushFlurry()
            let a = 1 - s
            model(a).setAura(0)
            // Read correctly: the defender catches the rush and hurls the attacker away.
            model(s).play(Moves.coverGuard)
            realDelay(0.12) { [weak self] in
                guard let self else { return }
                self.model(s).play(Moves.doublePalm)
                self.model(a).react(.launch, heavy: true)
                VFX.impact(at: self.model(a).chestWorld, color: Theme.energy, heavy: true, in: self.fx)
                self.cam.shake = max(self.cam.shake, 0.12)
                Sound.play(.heavy)
            }
            banner(L10n.isZH ? "看破！升龙被弹反" : "READ! RUSH PARRIED", size: 24, color: Theme.energy)
        case .rushFinish(let s):
            stopRushFlurry()
            rushFinale(s)
        case .interrupted(let s, let by):
            let what: String
            switch by {
            case .basic: what = L10n.isZH ? "点拳打断！" : "TAP INTERRUPT!"
            case .strike: what = L10n.isZH ? "拳卡打断！" : "STRIKE INTERRUPT!"
            case .blast: what = L10n.isZH ? "射击打断！" : "BLAST INTERRUPT!"
            default: what = L10n.isZH ? "打断！" : "INTERRUPT!"
            }
            popup(what, over: s, color: Theme.accent, size: 20)
            callout((s == 0 ? (L10n.isZH ? "你被打断" : "You were interrupted") : (L10n.isZH ? "打断对手出招" : "Interrupted the foe")),
                    color: s == 0 ? Theme.hpEnemy : Theme.accent, symbol: "hand.raised.fill")
            hitStop = max(hitStop, 0.08)
            Sound.play(.crack, pitch: 1.3)
        case .mainAbility(let s):
            let m = model(s)
            m.setAura(3)
            m.play(Moves.charge)
            realDelay(1.0) { m.setAura(0) }
            callout((s == 0 ? "" : (L10n.isZH ? "对手 · " : "Foe · ")) + (L10n.isZH ? "主能力发动！" : "MAIN ABILITY!"),
                    color: Theme.accent, symbol: "star.circle.fill")
            Sound.play(.charge)
            if s == 0 { Haptics.medium.impactOccurred() }
        case .legendaryFinish(let s):
            legendaryFinish(s)
        case .comboRoute(let s, let route):
            guard s == 0 else { break }
            switch route {
            case .sideStep:
                callout(L10n.isZH ? "侧滑连 · +8 气 · 闪避+10%" : "SIDE-STEP COMBO · +8 KI", color: Theme.energy, symbol: "arrow.left.and.right")
            case .chargeStep:
                callout(L10n.isZH ? "聚气连 · +15 气" : "CHARGE-STEP COMBO · +15 KI", color: Theme.accent, symbol: "bolt.fill")
            }
            Sound.play(.ui, pitch: 1.5)
            Haptics.light.impactOccurred()
        case .comboDropped(let s):
            popup(L10n.isZH ? "连击中断" : "COMBO DROPPED", over: 1 - s, color: Theme.text2, size: 16)
        case .inputBuffered:
            if Haptics.enabled { Haptics.light.impactOccurred(intensity: 0.4) }
        case .vanishReward(let side, let ki, let heal, let counter):
            // Rewards readout over the vanisher: Ki / HP regained and the counter gauge.
            var parts = ["+\(Int(ki)) " + (L10n.isZH ? "气" : "KI")]
            let maxHP = engine.sides[side].current.maxHP
            if heal > 0, maxHP > 0 { parts.append("+\(Int((heal / maxHP * 100).rounded()))% HP") }
            if counter >= 3 { parts.append(L10n.isZH ? "反击就绪" : "COUNTER READY") }
            popup(parts.joined(separator: "  "), over: side, color: UIColor(hex: 0x8FE3FF), size: 14, rise: 1.2)
        case .vanishCounter(let side):
            callout(side == 0 ? (L10n.isZH ? "瞬移反击！" : "VANISH COUNTER!") : (L10n.isZH ? "对手 · 瞬移反击" : "Foe · VANISH COUNTER"),
                    color: UIColor(hex: 0x8FE3FF), symbol: "bolt.horizontal.fill")
            ghostTrail(side, count: 3)
            Sound.play(.crack, pitch: 0.9)
            if side == 0 { Haptics.hitstop(3) }
        case .ultimateCount(let side, let n, let scale):
            if scale < 1 {
                popup((L10n.isZH ? "第 \(n) 次究极 · 伤害减半" : "ULTIMATE #\(n) · HALF DAMAGE"), over: side,
                      color: UIColor(hex: 0xC9A8FF), size: 15, rise: 1.4)
            }
        case .ultimateGranted(let side):
            // A teammate fell: the survivors gain an ultimate charge.
            let n = engine.ultimatesLeft(side: side)
            callout((side == 0 ? "" : (L10n.isZH ? "对手 · " : "Foe · ")) + (L10n.isZH ? "究极 +1 · 剩余 \(n) 次" : "ULTIMATE +1 · \(n) left"),
                    color: CoreVisuals.kindColor(.ultimate), symbol: "flame.fill")
            if side == 0 { realDelay(2.6) { VoiceLines.announce("power_up", priority: 2) } }
        case .rushDodged(let side, _):
            popup(L10n.isZH ? "闪过升龙！3 秒无法瞬移" : "RUSH DODGED! NO VANISH 3s", over: side, color: Theme.accent, size: 18)
            Sound.play(.dodge, pitch: 0.8)
        case .inputQueued:
            if Haptics.enabled { Haptics.light.impactOccurred(intensity: 0.3) }
        case .hitstop(let level, _):
            // Haptics on the stop's first frame, by tier.
            Haptics.hitstop(level.rawValue)
        case .perfectVanish(let s):
            pvSlowUntil = realTime + engine.feel.perfectVanishSlow
            popup(L10n.isZH ? "完美瞬身！" : "PERFECT!", over: s, color: Theme.accent, size: 24)
            if s == 0 { Haptics.hitstop(3) }
        case .zoneChanged, .handChanged, .swing:
            break
        }
    }

    private static let grouped: NumberFormatter = {
        let f = NumberFormatter()
        f.numberStyle = .decimal
        return f
    }()

    /// UL entrance: 2.5 s orbit around the lead with an aura burst before the fight starts.
    private func startIntroIfUL() {
        guard engine.sides[0].current.def.rarity == .ul, Demo.mode != "core" else { return }
        introLeft = 2.5
        let m = model(0)
        m.setAura(3)
        m.play(Moves.charge)
        banner("ULTRA · " + CoreVisuals.name(engine.sides[0].current.def), size: 24, color: UIColor(hex: 0xF27BFF))
        Sound.play(.charge)
        if Haptics.enabled { Haptics.heavy.impactOccurred() }
        realDelay(1.4) { [weak self] in
            guard let self else { return }
            VFX.explosion(at: m.chestWorld, color: UIColor(hex: 0xF27BFF), in: self.fx)
            self.cam.shake = max(self.cam.shake, 0.12)
        }
        realDelay(2.5) { m.setAura(0); m.stance() }
    }

    private func updateIntro(dt: Double) {
        let t = Float(2.5 - introLeft) / 2.5
        let p = worldPos(0)
        // Start in front of the fighter (facing +z toward the opponent), sweep round to the over-the-shoulder side.
        let a = Float.pi * (0.15 + 0.85 * t)
        let r: Float = 3.8 - 0.8 * t
        arena.camera.simdPosition = p + SIMD3(-sin(a) * r, 1.3 + 0.4 * t, cos(a) * r)
        arena.camera.simdLook(at: model(0).chestWorld, up: SIMD3(0, 1, 0), localFront: SIMD3(0, 0, -1))
        arena.camera.camera?.fieldOfView = 44
        placeModels(dt: engine.hitstop.active ? 0 : Float(dt))   // positions freeze with the hit stop
        if introLeft <= 0 { snapCamera() }
    }

    /// LL / UL ultimate KO on the last opponent: slow motion, gold flash and the LEGENDARY FINISH badge.
    private func legendaryFinish(_ s: Int) {
        if s == 0 { legendary = true }
        slowUntil = realTime + 2.2
        hitStop = max(hitStop, 0.35)
        cam.shake = max(cam.shake, 0.3)
        VFX.explosion(at: model(1 - s).chestWorld, color: Theme.accent, in: fx)
        realDelay(0.5) { [weak self] in
            self?.banner("LEGENDARY FINISH", size: 34, color: Theme.accent)
        }
        if Haptics.enabled { Haptics.heavy.impactOccurred() }
    }

    // MARK: - Phase 2 juice

    /// Three fading translucent copies left behind on a vanish.
    private func ghostTrail(_ m: FighterModel) {
        // Pooled afterimages (no per-call clones).
        for i in 0..<3 {
            realDelay(0.04 * Double(i)) { [weak self] in
                guard let self else { return }
                m.afterimage(in: self.fx)
            }
        }
    }

    private func armorRipple(_ m: FighterModel) {
        let ring = SCNNode(geometry: SCNTorus(ringRadius: 0.6, pipeRadius: 0.02))
        ring.geometry?.materials = [Toon.energy(UIColor.white, alpha: 0.9)]
        ring.simdPosition = m.chestWorld
        ring.simdOrientation = m.root.simdWorldOrientation * simd_quatf(angle: .pi / 2, axis: SIMD3(1, 0, 0))
        fx.addChildNode(ring)
        ring.runAction(.sequence([.group([.scale(to: 1.8, duration: 0.2), .fadeOut(duration: 0.2)]), .removeFromParentNode()]))
    }

    /// Spinning star ring above the head while stunned.
    private func stunStars(_ s: Int, duration: Double) {
        let m = model(s)
        let holder = SCNNode()
        holder.simdPosition = SIMD3(0, 2.25 * m.def.look.height, 0)
        for i in 0..<5 {
            let star = SCNNode(geometry: SCNSphere(radius: 0.05))
            star.geometry?.materials = [Toon.energy(UIColor(hex: 0xFFE27A), alpha: 1)]
            let a = Float(i) / 5 * 2 * .pi
            star.simdPosition = SIMD3(cos(a) * 0.3, 0, sin(a) * 0.3)
            holder.addChildNode(star)
        }
        holder.runAction(.repeatForever(.rotateBy(x: 0, y: 2 * .pi, z: 0, duration: 0.8)))
        holder.runAction(.sequence([.wait(duration: duration), .fadeOut(duration: 0.2), .removeFromParentNode()]))
        m.root.addChildNode(holder)
    }

    private func impactFrame(_ alpha: CGFloat) {
        guard alpha > 0, let v = host?.scnView else { return }
        if impactFlash.superview == nil {
            impactFlash.frame = v.bounds
            impactFlash.autoresizingMask = [.flexibleWidth, .flexibleHeight]
            impactFlash.isUserInteractionEnabled = false
            impactFlash.backgroundColor = .white
            impactFlash.alpha = 0
            v.addSubview(impactFlash)
        }
        impactFlash.layer.removeAllAnimations()
        impactFlash.alpha = alpha
        UIView.animate(withDuration: 0.09, delay: 0.016, options: [.curveEaseOut, .beginFromCurrentState]) { self.impactFlash.alpha = 0 }
    }

    /// Demo "contact" (CI): freeze on the first blow and print how far the nearer fist is from the defender's body.
    private func freezeForContactDemo() {
        demoFrozen = true
        let am = model(0), dm = model(1)
        let body = dm.chestWorld - SIMD3(0, 0.25 * dm.def.look.height, 0)
        let dist = min(simd_length(am.handWorld - body), simd_length(am.handLWorld - body))
        let centre = abs(worldPos(0).z - worldPos(1).z)
        demoLabel.text = String(format: "fist→body %.2f m · centres %.2f m · rule gap %.2f m", dist, centre, engine.gap)
        demoLabel.textColor = .yellow
        demoLabel.font = .monospacedSystemFont(ofSize: 13, weight: .bold)
        demoLabel.backgroundColor = UIColor(white: 0, alpha: 0.6)
        demoLabel.textAlignment = .center
        demoLabel.frame = CGRect(x: 10, y: 120, width: ui.bounds.width - 20, height: 28)
        ui.addSubview(demoLabel)
    }

    private func speedLines(_ duration: Double) {
        guard let v = host?.scnView else { return }
        if speedLineView.superview == nil {
            speedLineView.frame = v.bounds
            speedLineView.autoresizingMask = [.flexibleWidth, .flexibleHeight]
            speedLineView.isUserInteractionEnabled = false
            v.addSubview(speedLineView)
        }
        speedLineView.flash(duration)
    }

    private func supportText(_ e: SupportEffect) -> String {
        switch e {
        case .kiCharge: return L10n.isZH ? "火焰充能" : "KI CHARGE"
        case .shield: return L10n.isZH ? "护盾" : "SHIELD"
        case .vanishRefill: return L10n.isZH ? "闪避回复" : "VANISH UP"
        case .teamHeal: return L10n.isZH ? "全队回复" : "TEAM HEAL"
        case .freezeCounter: return L10n.isZH ? "防反架势" : "COUNTER STANCE"
        case .kiBurst: return L10n.isZH ? "气功爆发" : "KI BURST"
        case .kiCoverNull: return L10n.isZH ? "协防封锁" : "COVER NULL"
        case .gravityBind: return L10n.isZH ? "重力束缚" : "GRAVITY BIND"
        }
    }

    private func hit(_ h: HitInfo) {
        let a = h.attacker, d = 1 - a
        let dm = model(d)
        // Each blow gets the reaction that answers it (jab → head snaps from that side, hook → twisted round, body blow →
        // doubled over, uppercut → lifted, axe kick → crumpled, push → staggered), growing with the string.
        let blow = hitClips[a][h.hitIndex]
        let react: HitReact
        switch h.kind {
        case .strike, .basic: react = blow.map { h.heavy ? HitReact.finisher($0) : HitReact.of($0) } ?? .head
        case .blast: react = .blast
        case .special, .ultimate: react = .launch
        }
        let blowSide: Float = blow.map { HitReact.side($0) } ?? 0
        let k: Float = 0.85 + 0.35 * min(1, Float(engine.sides[a].comboHits) / 8)
        switch h.stun {
        case .none:
            // Super armor: no flinch, white flash and a shield ripple.
            dm.flash()
            armorRipple(dm)
        case .light:
            dm.react(react == .gut ? .gut : .head, heavy: false, dir: blowSide, k: 0.8)
        case .combo:
            dm.react(react, heavy: false, dir: blowSide, k: k)
        case .heavy, .stun, .jolt, .down:
            dm.react(react, heavy: h.heavy, dir: blowSide, k: k)
        }
        let p = dm.chestWorld + SIMD3(0, 0.1, 0)
        let am = model(a)
        var dir = p - am.chestWorld
        dir.y = 0
        dir = simd_length(dir) > 1e-3 ? simd_normalize(dir) + SIMD3(0, 0.15, 0) : SIMD3(0, 0.15, 1)
        let sparkScale: CGFloat = h.heavy ? 1.5 : (h.kind == .strike ? 1.25 : 1)
        VFX.impact(at: p, color: visual(a).aura, heavy: h.heavy || h.crit, in: fx, dir: dir, scale: camScale(p) * sparkScale)
        // The attacker's element signature on top (flame / lightning / void / wind / ice / starlight) with its sound layer.
        let element = engine.sides[a].current.def.element
        if h.kind != .blast || h.heavy {
            ElementFX.hit(element, at: p, dir: dir, heavy: h.heavy || h.crit, in: fx, scale: camScale(p))
        }
        Sound.play(ElementFX.sound(element), pitch: Float.random(in: 0.94...1.06),
                   volume: h.heavy ? 0.9 : (h.kind == .blast ? 0.35 : 0.55))
        // Impact frame: a one-frame white flash (anime "hit frame"), plus speed lines on finishers.
        // Specials already flood the screen with light: only their last hit flashes (and gently); a flash on every
        // special hit stacked into white-outs.
        let special = h.kind == .special || h.kind == .ultimate
        impactFrame(special ? (h.heavy ? 0.16 : 0) : (h.heavy ? 0.2 : (h.kind == .strike ? 0.08 : 0)))
        if h.heavy { speedLines(0.12) }
        if Demo.mode == "contact", a == 0, !demoFrozen { freezeForContactDemo() }
        let sig = currentSig[a]
        switch h.kind {
        case .strike, .basic:
            Sound.play(h.heavy ? (sig?.heavyImpact ?? .heavy) : (sig?.impact ?? .hit), pitch: sig?.pitch ?? 1)
            // Body layer: a low thump under every strike blow (weight), stronger on the finisher.
            if h.kind == .strike { Sound.play(.thud, pitch: h.heavy ? 0.8 : 0.95, volume: h.heavy ? 0.9 : 0.55) }
        default: Sound.play(h.heavy ? .heavy : .hit)
        }
        if h.heavy && h.kind == .strike { VoiceLines.finisher(vo(a), side: a, other: vo(d)) }
        // The defender cries out on heavy blows (finishers, launches, big moves); now and then on combo hits.
        if h.stun != .none {
            VoiceLines.hurt(vo(d), side: d, other: vo(a), heavy: h.heavy || special)
        }
        // Damage number: ADV (orange-gold, large) / RES (grey-blue, small) / CRIT!
        var text = Self.grouped.string(from: NSNumber(value: Int(h.damage))) ?? "\(Int(h.damage))"
        var color = UIColor.white
        var size: CGFloat = h.heavy ? 20 : 16
        switch h.matchup {
        case .advantage:
            color = UIColor(hex: 0xFFB347)
            size += 4
            if h.heavy { text += " ADV" }
        case .disadvantage:
            color = UIColor(hex: 0x9FB4D0)
            size -= 2
            if h.heavy { text += " RES" }
        case .neutral: break
        }
        if h.crit {
            text += " CRIT!"
            color = Theme.accent
        }
        popup(text, at: p + SIMD3(Float.random(in: -0.3...0.3), 0.5, 0), color: color, size: size)
        // Directional impulse along the blow (not random noise), and a FOV punch on heavy hits.
        cam.impulse(SIMD3(dir.x, h.heavy ? -0.3 : -0.15, dir.z),
                    strength: h.heavy ? 0.3 : (h.kind == .basic ? 0.07 : 0.13) + (h.crit ? 0.05 : 0))
        if h.heavy {
            cam.fovPunch(BattleCameraController.Feel.heavyPunch)
        } else if h.kind == .strike {
            cam.fovPunch(-1.8)          // a small "push-in" on every blow
        }
        // Defender shake during the hit stop (the fighting-game "it connected" signal).
        shakeSide = d
        shakeDir = simd_length(SIMD3(dir.x, 0, dir.z)) > 1e-3 ? simd_normalize(SIMD3(dir.x, 0, dir.z)) : SIMD3(0, 0, 1)
        shakeAmp = h.heavy ? 0.09 : (h.kind == .strike ? 0.06 : 0.035)
        // Blown away: the finisher launches the defender back in an arc with a streak trail; feet dig in on landing.
        if h.heavy, h.stun == .heavy, h.kind != .basic {
            let big = h.kind == .special || h.kind == .ultimate
            knockStart[d] = engine.time
            knockDist[d] = big ? 2.4 : (h.kind == .blast ? 1.0 : 1.4)
            knockHeight[d] = big ? 1.0 : (h.kind == .blast ? 0.3 : 0.55)
            knockSkidDone[d] = false
            DashFX.flyTrail(on: dm.root, height: dm.def.look.height, color: visual(a).aura, duration: Self.knockFly)
            VFX.dashBurst(at: dm.root.simdWorldPosition, forward: -dir, color: UIColor.white, in: fx)
        }
        // Ground bounce (special finisher): dust burst where they land.
        if h.reaction == .groundBounce {
            realDelay(0.3) { [weak self] in
                guard let self else { return }
                VFX.dust(at: dm.root.simdWorldPosition + SIMD3(0, 0.1, 0), scale: 1.2, in: self.fx)
                DashFX.skid(at: dm.root.simdWorldPosition, back: SIMD3(0, 0, a == 0 ? 1 : -1), in: self.fx)
            }
        }
    }

    /// Ghost trail: `count` pooled afterimages a few frames apart (dash, side-step, vanish).
    private func ghostTrail(_ s: Int, count: Int = 3) {
        let m = model(s)
        for i in 0..<count {
            realDelay(0.045 * Double(i)) { [weak self] in
                guard let self else { return }
                m.afterimage(in: self.fx)
            }
        }
    }

    private func shot(from s: Int, travel: Double, big: Bool) {
        let m = model(s)
        let t = model(1 - s)
        let start = m.handWorld
        let n = VFX.projectile(color: visual(s).aura, radius: big ? 0.32 : 0.2)
        n.simdPosition = start
        n.scale = SCNVector3(0.3, 0.3, 0.3)
        fx.addChildNode(n)
        shotNodes[s].append(n)
        shotNodes[s].removeAll { $0.parent == nil }
        VFX.muzzle(at: start, color: visual(s).aura, size: 0.8 * camScale(start), in: fx)
        let end = t.chestWorld + SIMD3(0, 0.1, 0)
        // Homing ki blast: curves out to alternating sides and homes in (bezier), heavy shots fly straight.
        shotCount[s] += 1
        let sideSign: Float = shotCount[s] % 2 == 0 ? 1 : -1
        var fw = end - start
        fw.y = 0
        let sideVec = simd_length(fw) > 1e-3 ? simd_normalize(SIMD3(fw.z, 0, -fw.x)) : SIMD3(1, 0, 0)
        let ctrl = (start + end) / 2 + sideVec * (big ? 0 : sideSign * 1.1) + SIMD3(0, big ? 0.2 : 0.6, 0)
        let dur = max(0.05, travel)
        n.runAction(.scale(to: 1, duration: 0.12))
        n.runAction(.customAction(duration: dur) { node, e in
            let u = Float(e / dur)
            let a = start * ((1 - u) * (1 - u)) + ctrl * (2 * (1 - u) * u) + end * (u * u)
            node.simdPosition = a
        })
        n.runAction(.sequence([.wait(duration: max(0.05, travel) + 0.02), .removeFromParentNode()]))
        if big || shotCount[s] % 2 == 0 {
            FXLight.follow(n, in: fx, color: FXLight.hot(visual(s).aura), intensity: big ? 900 : 450, range: big ? 3.2 : 2.2, duration: dur)
        }
        if let sig = currentSig[s] { Sound.play(sig.fire, pitch: sig.pitch) } else { Sound.play(.blast) }
    }

    private func showMember(_ s: Int, _ i: Int, cover: Bool = false) {
        guard i != shown[s], i < models[s].count else { return }
        let old = models[s][shown[s]]
        let oldDef = visuals[s][shown[s]]
        if engine.sides[s].team[shown[s]].isKO {
            old.root.runAction(.sequence([.wait(duration: 0.12), .fadeOut(duration: 0.22), .removeFromParentNode(), .run { $0.opacity = 1 }]))
        } else {
            // Tag out: a super jump away in a column of aura (not a fade).
            old.play(cover ? Moves.backflip : Moves.powerUp)
            let base = old.root.simdWorldPosition
            VFX.pillar(at: base, color: oldDef.aura, in: fx)
            DashFX.flyTrail(on: old.root, height: old.def.look.height, color: oldDef.aura, duration: 0.35)
            let up = SCNAction.moveBy(x: 0, y: 9, z: CGFloat(s == 0 ? -2 : 2), duration: 0.4)
            up.timingMode = .easeIn
            old.root.runAction(.sequence([.wait(duration: cover ? 0.05 : 0.15), up, .removeFromParentNode(),
                                          .run { $0.opacity = 1 }]))
        }
        shown[s] = i
        let n = models[s][i]
        n.revive()
        arena.world.addChildNode(n.root)
        seenAction[s] = -1
        wasCharging[s] = false
        placeModels(dt: 1)
        if cover {
            // Cover change: cut in with an afterimage and block with crossed arms.
            n.play(Moves.coverGuard)
            n.afterimage(in: fx)
            Sound.play(.slap, pitch: 0.8)
        } else {
            tagEntrance(s, n)
        }
        banner(CoreVisuals.name(engine.sides[s].current.def), size: 18)
    }

    /// Each fighter's own entrance, keyed to their signature special: meteor drops from the sky, phantom blinks in,
    /// star rain descends in sparkles, bloom floats down in petals, rush fighters dash in from behind, beam fighters
    /// power up in a pillar of aura.
    private func tagEntrance(_ s: Int, _ n: FighterModel) {
        let def = n.def
        let color = visual(s).aura
        switch Self.specialStyle[def.id] ?? .beam {
        case .meteor:
            lift[s] = 9; liftTarget[s] = 0; liftRate[s] = 7; liftUntil[s] = engine.time
            n.play(Moves.tagDrop)
            realDelay(0.28) { [weak self] in
                guard let self else { return }
                let p = n.root.simdWorldPosition
                VFX.explosion(at: p + SIMD3(0, 0.2, 0), color: color, in: self.fx)
                FXDebris.rocks(at: p, count: 10, speed: 5, color: UIColor(white: 0.45, alpha: 1), in: self.fx)
                self.cam.shake = max(self.cam.shake, 0.1)
                Sound.play(.boom, pitch: 1.1, volume: 0.8)
            }
        case .phantom:
            Teleport.arriveFX(n, color: color, in: fx)
            n.teleportIn(duration: Teleport.inTime)
            n.afterimage(in: fx)
            Sound.play(.dodge, pitch: 0.8)
        case .starRain:
            lift[s] = 4.5; liftTarget[s] = 0; liftRate[s] = 2.6; liftUntil[s] = engine.time
            n.play(FightStyle.of(def).flight)
            DashFX.flyTrail(on: n.root, height: def.look.height, color: UIColor(hex: 0xFFF3C0), duration: 0.7)
            realDelay(0.75) { [weak self] in
                guard let self else { return }
                n.play(Moves.tagDrop)
                VFX.dust(at: n.root.simdWorldPosition + SIMD3(0, 0.1, 0), scale: 0.7, in: self.fx)
            }
            Sound.play(.charge, pitch: 1.4, volume: 0.6)
        case .bloom:
            lift[s] = 3; liftTarget[s] = 0; liftRate[s] = 2.2; liftUntil[s] = engine.time
            n.play(Moves.powerUp)
            DashFX.flyTrail(on: n.root, height: def.look.height, color: UIColor(hex: 0xFFB7D5), duration: 0.8)
            Sound.play(.ui, pitch: 0.7, volume: 0.6)
        case .rush:
            enterBack[s] = 5
            let style = FightStyle.of(def)
            n.play(style.burst)
            flightUntil[s] = engine.time + 0.35
            flightTilt[s] = style.flightPitch
            dashAura(s, duration: 0.35)
            Sound.play(.whoosh, pitch: 0.9)
        case .beam:
            n.play(Moves.powerUp)
            n.setAura(3)
            realDelay(0.9) { n.setAura(0) }
            VFX.pillar(at: n.root.simdWorldPosition, color: color, in: fx)
            groundShock(s, big: true)
            Sound.play(.charge)
        }
    }

    private func finish(winner: Int?) {
        guard !finished else { return }
        finished = true
        let won = winner == 0
        realDelay(0.5) { VoiceLines.announce(won ? "you_win" : (winner == nil ? "its_a_tie" : "you_lose"), priority: 5) }
        if let w = winner {
            let champ = vo(w)
            realDelay(1.7) { VoiceLines.victory(champ, side: w) }
        }
        banner(won ? (L10n.isZH ? "胜利" : "VICTORY") : (winner == nil ? (L10n.isZH ? "平局" : "DRAW") : (L10n.isZH ? "战败" : "DEFEAT")),
               size: 40, color: won ? Theme.accent : Theme.hpEnemy)
        if won { model(0).victory() }
        let ids = visuals[0].map(\.id)
        if progression {
            let lf = legendary, dmg = Int(engine.sides[0].damageDealt)
            realDelay(lf ? 3.4 : 2.6) { [weak self] in self?.go(CoreResultScreen(won: won, legendary: lf, damage: dmg)) }
            return
        }
        realDelay(2.6) { [weak self] in self?.go(ResultScreen(won: won, teamIDs: ids, stage: Save.shared.data.stage)) }
    }

    // MARK: - Placement / charging / camera

    private func syncCharging() {
        for s in 0..<2 {
            let charging = engine.sides[s].current.phase == .charging
            guard charging != wasCharging[s] else { continue }
            wasCharging[s] = charging
            let m = model(s)
            if charging {
                m.charge()
                m.setAura(2)
            } else {
                m.stance()
                m.setAura(0)
            }
            if s == 0 { Haptics.charge(charging) }
        }
    }

    /// On-screen distance is compressed (DBL keeps both fighters large); rules use the real gap.
    private var visualGap: Float { 1.6 + max(0, Float(engine.gap) - 1.6) * 0.58 }

    /// Knockback flight timing: airborne for `knockFly`, then a slide / air-recovery back over `knockSettle`.
    static let knockFly = 0.32
    static let knockSettle = 0.6

    /// Extra knockback offset (back along the fighter's own side, and height) for the current flight.
    private func knockOffset(_ s: Int) -> (back: Float, up: Float) {
        let t = engine.time - knockStart[s]
        guard t >= 0, t < Self.knockFly + Self.knockSettle else { return (0, 0) }
        if t < Self.knockFly {
            let u = Float(t / Self.knockFly)
            return (knockDist[s] * (1 - (1 - u) * (1 - u)), knockHeight[s] * 4 * u * (1 - u))
        }
        let v = Float((t - Self.knockFly) / Self.knockSettle)
        return (knockDist[s] * (1 - v * v * (3 - 2 * v)), 0)
    }

    /// Dragon-dash aura for a dash of `duration` (engine time): aura flare, bow shock, streaks, ground wake.
    private func dashAura(_ s: Int, duration: Double) {
        let m = model(s)
        let p = worldPos(s), o = worldPos(1 - s)
        var fw = o - p
        fw.y = 0
        fw = simd_length(fw) > 1e-3 ? simd_normalize(fw) : SIMD3(0, 0, s == 0 ? 1 : -1)
        let d = max(0.22, duration)
        m.setAura(3)
        DashFX.aura(on: m.root, height: m.def.look.height, color: visual(s).aura, forward: fw, duration: d + 0.08, in: fx)
        realDelay(d + 0.35) { [weak self] in
            guard let self else { return }
            let k = self.engine.sides[s].current.action?.kind
            if k != .special && k != .ultimate { m.setAura(0) }
        }
    }

    private func worldPos(_ s: Int, blink: Bool = true) -> SIMD3<Float> {
        // Phantom rush: appear around the opponent (side, behind, above) instead of on our own side.
        if blink, engine.time < blinkUntil[s] {
            let o = worldPos(1 - s, blink: false)
            let home: Float = s == 0 ? -1 : 1
            let a = blinkAngle[s]
            return o + SIMD3(home * sin(a), 0, home * cos(a)) * 1.25
        }
        let half = visualGap / 2
        var z = (s == 0 ? -half : half) + center
        // Momentum: the defender is driven back by each blow, the attacker steps in behind it.
        let back = s == 0 ? -1 : 1 as Float
        z += back * push[s] * (engine.sides[s].current.action?.kind == .strike ? -1 : 1)
        z += back * knockOffset(s).back
        z -= back * lungeOffset(s)
        z -= back * contactIn[s]
        z += back * enterBack[s]
        // Rush special: the attacker visually closes to striking range.
        if engine.time < rushUntil[s] {
            let reach = max(0, visualGap - 1.4)
            z += (s == 0 ? 1 : -1) * reach
        }
        return SIMD3(lateral[s], 0, z)
    }

    /// Who is moving the distance right now (dash in / step / knockback), if anyone.
    private func distanceMover() -> Int? {
        for s in 0..<2 {
            if engine.time - knockStart[1 - s] < 0.45 { continue }
            let f = engine.sides[s].current
            if let a = f.action, engine.time < a.dashUntil { return s }
            if f.phase == .moving, engine.time >= f.sideStepUntil { return s }
        }
        for s in 0..<2 where engine.time - knockStart[s] < 0.45 { return s }     // flying back
        return nil
    }

    private func updateCenter(dt: Float) {
        let g = visualGap
        defer { lastVisualGap = g }
        guard lastVisualGap >= 0 else { return }
        let dg = g - lastVisualGap
        if let m = distanceMover() {
            // The other fighter stays put: shift the centre so only the mover's end moves.
            center += m == 0 ? -dg / 2 : dg / 2
        } else if dt > 0 {
            center *= max(0, 1 - dt * 0.6)          // drift home when nobody is moving
        }
        center = max(-4, min(4, center))
    }

    private func placeModels(dt: Float) {
        updateCenter(dt: dt)
        // Melee contact: during a strike / tap string at close range the attacker closes to fist range.
        for s in 0..<2 {
            let k = engine.sides[s].current.action?.kind
            let melee = (k == .strike || k == .basic) && engine.zone == .close && engine.sides[s].current.phase == .acting
            var target: Float = 0
            if melee {
                let d = abs(worldPos(s).z - worldPos(1 - s).z)
                let scale = (model(s).def.look.height + model(1 - s).def.look.height) / 2
                target = max(0, min(1.2, contactIn[s] + d - Self.contactGap * scale))
            }
            contactIn[s] += (target - contactIn[s]) * min(1, dt * (melee ? 16 : 6))
            enterBack[s] *= max(0, 1 - dt * 7)
        }
        for s in 0..<2 {
            lateral[s] *= max(0, 1 - dt * 3)
            push[s] *= max(0, 1 - dt * 5)
            let m = model(s)
            let p = worldPos(s)
            let o = worldPos(1 - s)
            // Hover idle: ±0.08 m slow sine float (airborne arena).
            let bob = engine.sides[s].current.isKO ? 0 : 0.08 * Float(sin(realTime * 1.8 + Double(s) * 1.3))
            if engine.time > liftUntil[s] { liftTarget[s] = 0 }
            lift[s] += (liftTarget[s] - lift[s]) * min(1, dt * liftRate[s])
            let knock = knockOffset(s)
            m.root.simdPosition = p + SIMD3(0, bob + lift[s] + knock.up, 0)
            // While the hit stop holds, the struck fighter vibrates along the blow (fast, small, decaying with it).
            if engine.hitstop.active, shakeSide == s {
                let left = Float(engine.hitstop.remaining / max(0.001, engine.feel.hitstop(engine.hitstop.level)))
                m.root.simdPosition += shakeDir * shakeAmp * left * Float(sin(realTime * 2 * .pi * 28))
            } else if shakeSide == s, !engine.hitstop.active {
                shakeSide = nil
            }
            if !knockSkidDone[s], engine.time - knockStart[s] >= Self.knockFly {
                knockSkidDone[s] = true
                var bk = p - o
                bk.y = 0
                DashFX.skid(at: p, back: simd_length(bk) > 1e-3 ? simd_normalize(bk) : SIMD3(0, 0, 1), in: fx)
                cam.shake = max(cam.shake, 0.04)
            }
            applyLean(s, m: m, p: p, o: o, dt: dt)
        }
    }

    /// Tilt the whole model out along its motion: forward speed → pitch (flying / dashing leans far forward, knockback
    /// throws the upper body back), sideways speed → bank. Pivot at the hips so the body tips around its centre.
    private func applyLean(_ s: Int, m: FighterModel, p: SIMD3<Float>, o: SIMD3<Float>, dt: Float) {
        let yaw = atan2(o.x - p.x, o.z - p.z)
        var fw = o - p
        fw.y = 0
        fw = simd_length(fw) > 1e-3 ? simd_normalize(fw) : SIMD3(0, 0, 1)
        let right = SIMD3<Float>(fw.z, 0, -fw.x)
        if dt > 1e-4, let prev = leanPrev[s] {
            var v = (p - prev) / dt
            v.y = 0
            // Teleports / blinks jump the position: ignore impossible speeds.
            if simd_length(v) < 45 { leanVel[s] += (v - leanVel[s]) * min(1, dt * 18) }
        }
        leanPrev[s] = p
        let fwd = simd_dot(leanVel[s], fw)
        let side = simd_dot(leanVel[s], right)
        var pitch = max(-0.5, min(1.05, fwd * 0.085))
        let roll = max(-0.45, min(0.45, -side * 0.07))
        if engine.time < flightUntil[s] { pitch = max(pitch, flightTilt[s]) }
        if engine.sides[s].current.isKO { pitch = 0 }
        // Lean in fast, settle slower.
        let rate: Float = abs(pitch) > abs(leanPitch[s]) ? 16 : 7
        leanPitch[s] += (pitch - leanPitch[s]) * min(1, dt * rate)
        leanRoll[s] += (roll - leanRoll[s]) * min(1, dt * 8)
        let q = simd_quatf(angle: yaw, axis: SIMD3(0, 1, 0))
            * simd_quatf(angle: leanPitch[s], axis: SIMD3(1, 0, 0))
            * simd_quatf(angle: leanRoll[s], axis: SIMD3(0, 0, 1))
        m.root.simdOrientation = q
        // Keep the hips in place: rotate about a pivot ~1 m up the body instead of the feet.
        let pivot = SIMD3<Float>(0, 1.0 * m.root.simdScale.y, 0)
        m.root.simdPosition += pivot - q.act(pivot)
    }

    private func camScale(_ p: SIMD3<Float>) -> CGFloat {
        CGFloat(max(0.35, min(1, simd_length(p - cam.pos) / 9)))
    }

    private func cameraContext() -> BattleCameraController.Context {
        var closeUp: Int?
        var chest = SIMD3<Float>(repeating: 0)
        // Special / ultimate camera track: from the cut-in to just after the last hit. Specials staged with their own
        // wide shot (meteor leap, phantom flurry) skip it.
        do {
            for s in 0..<2 {
                if let act = engine.sides[s].current.action, act.kind == .special || act.kind == .ultimate {
                    // Latch once per move: the shot keeps its side and timing for the whole special.
                    if trackSide != s || trackStart != act.start {
                        trackSide = s
                        trackStart = act.start
                        trackLastHit = act.lastHitTime
                        trackTimes = act.times
                        trackUltimate = act.kind == .ultimate
                    }
                }
            }
        }
        // Staged specials that move the fighters (phantom blink flurry, meteor leap) use the wide shot for the WHOLE move
        // instead of starting on the side shot and switching halfway.
        var stagedWide = false
        if let s = trackSide, let st = Self.specialStyle[engine.sides[s].current.def.id], st == .phantom || st == .meteor {
            stagedWide = engine.time < trackLastHit + 0.5
        }
        if let s = trackSide, engine.time < trackLastHit + 0.5, !stagedWide {
            closeUp = s
            // Ignore the render-only lift (meteor leap): the camera keeps the ground framing.
            chest = model(s).chestWorld - SIMD3(0, lift[s], 0)
        } else if engine.time >= trackLastHit + 0.5 {
            trackSide = nil
        }
        var ctx = BattleCameraController.Context(player: worldPos(0), enemy: worldPos(1), gap: visualGap, comboW: comboW, guardW: guardW,
                                                 closeUpSide: closeUp, closeUpChest: chest, now: engine.time,
                                                 playerScale: model(0).def.look.height)
        ctx.zone = cameraZone()
        ctx.trackStart = trackStart
        ctx.trackLastHit = trackLastHit
        ctx.heroRoot = model(0).root.simdWorldPosition - SIMD3(0, lift[0], 0)
        // Storyboard (hero-lock camera): the big move's shot list runs until just after its last hit.
        if let s = trackSide, engine.time < trackLastHit + 0.6 {
            ctx.boardSide = s
            ctx.boardTimes = trackTimes
            ctx.boardUltimate = trackUltimate
            ctx.boardStaged = stagedWide
            ctx.attackerChest = model(s).chestWorld
            ctx.defenderChest = model(1 - s).chestWorld
            ctx.attackerRoot = model(s).root.simdWorldPosition
            ctx.defenderRoot = model(1 - s).root.simdWorldPosition
        }
        if let s = closeUp { ctx.defenderChest = model(1 - s).chestWorld }
        if engine.clash != nil { ctx.clashCenter = (model(0).chestWorld + model(1).chestWorld) / 2 }
        ctx.rush = engine.rush?.landed == true || realTime < rushCamUntil
        ctx.wide = realTime < wideCamUntil || stagedWide
        return ctx
    }

    private func cameraZone() -> Int {
        let z = engine.zone.rawValue
        if z != camZoneCandidate {
            camZoneCandidate = z
            camZoneSince = engine.time
        }
        let settled = engine.time - camZoneSince > 0.6
        let calm = trackSide == nil && engine.time > trackLastHit + 0.8
        if settled && calm { camZone = camZoneCandidate }
        return camZone
    }

    private func snapCamera() {
        cam.snap(cameraContext())
        cam.update(cameraContext(), dt: 0, node: arena.camera)
    }

    private func updateCamera(dt: Float) {
        let comboing = engine.sides[0].comboHits >= 2
        let comboed = engine.sides[1].comboHits >= 2
        comboW += ((comboing ? 1 : 0) - comboW) * min(1, dt * 5)
        guardW += ((comboed ? 1 : 0) - guardW) * min(1, dt * 5)
        cam.update(cameraContext(), dt: dt, node: arena.camera)
        // Specials stack bright energy (beams, orbs, explosions) close to the lens: ease the bloom down while one plays
        // so the move stays readable instead of washing out to white.
        if let c = arena.camera.camera, PerfGovernor.shared.tier != .critical {
            let target: CGFloat = trackSide != nil || realTime < wideCamUntil || engine.inCinematic ? 0.38 : 0.7
            c.bloomIntensity += (target - c.bloomIntensity) * CGFloat(min(1, dt * 6))
        }
    }

    private func updateWarning() {
        guard engine.time < warnUntil, let v = host?.scnView else {
            warnLabel.isHidden = true
            warnHint.isHidden = true
            warnEdge.alpha = 0
            return
        }
        let head = model(0).root.simdWorldPosition + SIMD3(0, 2.7, 0)
        let sp = v.projectPoint(SCNVector3(head.x, head.y, head.z))
        warnLabel.isHidden = false
        warnLabel.center = CGPoint(x: CGFloat(sp.x), y: CGFloat(sp.y))
        let pulse = 1 + 0.2 * CGFloat(sin(realTime * 30))
        warnLabel.transform = CGAffineTransform(scaleX: pulse, y: pulse)
        warnEdge.alpha = 0.35 + 0.35 * CGFloat(abs(sin(realTime * 18)))
        // What to do: vanish if the gauge is full, otherwise cover-change / brace.
        let canVanish = engine.sides[0].current.vanish >= BattleCore.Tune.vanishCost
        warnHint.text = canVanish ? (L10n.isZH ? "← 左右滑动 瞬移闪避 →" : "← SWIPE to VANISH →")
                                  : (L10n.isZH ? "闪避槽不足 · 点头像援护" : "No vanish · tap a teammate to cover")
        warnHint.sizeToFit()
        warnHint.isHidden = false
        warnHint.center = CGPoint(x: CGFloat(sp.x), y: CGFloat(sp.y) + 44)
    }

    // MARK: - Text

    private func popup(_ text: String, over s: Int, color: UIColor, size: CGFloat, rise: Float = 0.9) {
        popup(text, at: model(s).chestWorld + SIMD3(0, rise, 0), color: color, size: size)
    }

    private func popup(_ text: String, at p: SIMD3<Float>, color: UIColor, size: CGFloat) {
        guard let v = host?.scnView else { return }
        let sp = v.projectPoint(SCNVector3(p.x, p.y, p.z))
        guard sp.z > 0 && sp.z < 1 else { return }
        let l = UILabel()
        l.attributedText = NSAttributedString(string: text, attributes: [
            .font: UIFont.italic(size * 1.25, .black), .foregroundColor: color,
            .strokeColor: UIColor.black.withAlphaComponent(0.85), .strokeWidth: -3.5,
        ])
        l.sizeToFit()
        l.center = CGPoint(x: CGFloat(sp.x), y: CGFloat(sp.y))
        l.isUserInteractionEnabled = false
        ui.insertSubview(l, at: 0)
        l.transform = CGAffineTransform(scaleX: 1.5, y: 1.5)
        UIView.animate(withDuration: 0.12, animations: { l.transform = .identity }) { _ in
            UIView.animate(withDuration: 0.5, delay: 0.15, options: [.curveEaseIn], animations: {
                l.center.y -= 36
                l.alpha = 0
            }, completion: { _ in l.removeFromSuperview() })
        }
    }

    /// Cut-in banner (special / ultimate / unique gauge): a slanted Liquid Glass band with the fighter's portrait,
    /// the move's name and a subtitle, sliding in from the user's side and out the other; ultimates also dim the
    /// screen and add a second gold band. Streak lines sweep through the band.
    private func cutIn(side s: Int, title: String, subtitle: String, color: UIColor, hold: Double, ultimate: Bool = false) {
        let w = ui.bounds.width
        let h: CGFloat = ultimate ? 104 : 86
        let y = ui.bounds.height * 0.3
        let dir: CGFloat = s == 0 ? -1 : 1                      // enter from the left for us, the right for the foe
        if ultimate {
            let dim = UIView(frame: ui.bounds)
            dim.backgroundColor = UIColor(white: 0, alpha: 0.38)
            dim.isUserInteractionEnabled = false
            dim.alpha = 0
            ui.insertSubview(dim, at: 0)
            UIView.animate(withDuration: 0.15) { dim.alpha = 1 } completion: { _ in
                UIView.animate(withDuration: 0.3, delay: hold + 0.1) { dim.alpha = 0 } completion: { _ in dim.removeFromSuperview() }
            }
        }
        let band = Glass.panel(radius: 0, tint: color.withAlphaComponent(0.55))
        band.frame = CGRect(x: -20, y: y, width: w + 40, height: h)
        band.isUserInteractionEnabled = false
        band.transform = CGAffineTransform(a: 1, b: 0, c: -0.18, d: 1, tx: 0, ty: 0)   // slanted
        // Edge lines.
        for (yy, a) in [(CGFloat(0), CGFloat(0.9)), (h - 2, 0.6)] {
            let line = UIView(frame: CGRect(x: 0, y: yy, width: w + 40, height: 2))
            line.backgroundColor = (ultimate ? Theme.accent : UIColor.white).withAlphaComponent(a)
            band.contentView.addSubview(line)
        }
        // Streaks sweeping through.
        for i in 0..<6 {
            let st = UIView(frame: CGRect(x: 0, y: CGFloat(10 + i * Int(h - 20) / 6), width: CGFloat.random(in: 60...160), height: 2))
            st.backgroundColor = UIColor.white.withAlphaComponent(0.55)
            st.center.x = s == 0 ? -100 : w + 140
            band.contentView.addSubview(st)
            UIView.animate(withDuration: 0.5 + Double(i) * 0.05, delay: Double(i) * 0.03, options: [.curveEaseOut]) {
                st.center.x = s == 0 ? w + 140 : -100
            }
        }
        // Portrait + text.
        let def = engine.sides[s].current.def
        let pic = UIImageView(image: Portraits.image(CoreVisuals.visual(def), .bust, size: CGSize(width: h * 1.3, height: h * 1.3)))
        pic.frame = CGRect(x: s == 0 ? 30 : w - h * 1.3 + 10, y: -h * 0.15, width: h * 1.3, height: h * 1.3)
        pic.contentMode = .scaleAspectFill
        band.contentView.addSubview(pic)
        let t = UILabel()
        t.attributedText = NSAttributedString(string: title, attributes: [
            .font: Glass.font(ultimate ? 30 : 25, .heavy), .foregroundColor: UIColor.white, .kern: L10n.isZH ? 4 : 2,
        ])
        t.layer.shadowColor = color.cgColor
        t.layer.shadowOpacity = 1
        t.layer.shadowRadius = 8
        t.adjustsFontSizeToFitWidth = true
        t.minimumScaleFactor = 0.5
        let sub = UILabel()
        sub.text = subtitle
        sub.font = Glass.font(12, .bold)
        sub.textColor = ultimate ? Theme.accent : UIColor.white.withAlphaComponent(0.85)
        let textX: CGFloat = s == 0 ? 40 + h * 1.3 : 40
        t.frame = CGRect(x: textX, y: h * 0.18, width: w - h * 1.3 - 50, height: h * 0.45)
        sub.frame = CGRect(x: textX, y: h * 0.62, width: w - h * 1.3 - 50, height: 18)
        t.textAlignment = s == 0 ? .left : .right
        sub.textAlignment = t.textAlignment
        band.contentView.addSubview(t)
        band.contentView.addSubview(sub)
        ui.addSubview(band)
        let base = band.transform
        band.transform = base.translatedBy(x: dir * (w + 80), y: 0)
        UIView.animate(withDuration: 0.18, delay: 0, options: [.curveEaseOut]) {
            band.transform = base
        } completion: { _ in
            UIView.animate(withDuration: 0.2, delay: hold, options: [.curveEaseIn]) {
                band.transform = base.translatedBy(x: -dir * (w + 80), y: 0)
                band.alpha = 0.6
            } completion: { _ in band.removeFromSuperview() }
        }
        if ultimate {
            // Second, thin gold band trailing the first.
            let gold = UIView(frame: CGRect(x: -20, y: y + h + 6, width: w + 40, height: 6))
            gold.backgroundColor = Theme.accent
            gold.transform = CGAffineTransform(a: 1, b: 0, c: -0.18, d: 1, tx: dir * (w + 80), ty: 0)
            gold.isUserInteractionEnabled = false
            ui.addSubview(gold)
            UIView.animate(withDuration: 0.22, delay: 0.05, options: [.curveEaseOut]) {
                gold.transform = CGAffineTransform(a: 1, b: 0, c: -0.18, d: 1, tx: 0, ty: 0)
            } completion: { _ in
                UIView.animate(withDuration: 0.2, delay: hold) { gold.alpha = 0 } completion: { _ in gold.removeFromSuperview() }
            }
        }
    }

    private func banner(_ text: String, size: CGFloat, color: UIColor = .white) {
        let l = UILabel()
        l.attributedText = NSAttributedString(string: text, attributes: [
            .font: Glass.font(size, .bold), .foregroundColor: color, .kern: L10n.isZH ? 3 : 6,
        ])
        l.layer.shadowColor = UIColor.black.cgColor
        l.layer.shadowOpacity = 0.7
        l.layer.shadowRadius = 6
        l.sizeToFit()
        l.center = CGPoint(x: ui.bounds.midX, y: ui.bounds.height * 0.36)
        l.isUserInteractionEnabled = false
        ui.insertSubview(l, at: 0)
        l.alpha = 0
        l.transform = CGAffineTransform(scaleX: 1.3, y: 1.3)
        UIView.animate(withDuration: 0.18, animations: {
            l.alpha = 1
            l.transform = .identity
        }) { _ in
            UIView.animate(withDuration: 0.3, delay: 0.8, options: [], animations: { l.alpha = 0 }, completion: { _ in l.removeFromSuperview() })
        }
    }

    // MARK: - Gestures (swipe ↑ forward, ↓ back, ←/→ sidestep / vanish, tap attack, hold charge)

    private func touchID(_ t: UITouch) -> Int { ObjectIdentifier(t).hashValue }
    private var acceptsGestures: Bool { !hud.paused && !hud.auto && !finished }

    override func touchesBegan(_ touches: Set<UITouch>, in view: UIView) {
        if engine.clash != nil, !hud.auto {
            input(.clashTap)
            return
        }
        guard acceptsGestures else { return }
        for t in touches {
            liveTouches[touchID(t)] = t
            gesture.began(id: touchID(t), at: t.location(in: view), time: realTime)
        }
    }

    override func touchesMoved(_ touches: Set<UITouch>, in view: UIView) {
        guard acceptsGestures else { return }
        for t in touches {
            if let a = gesture.moved(id: touchID(t), to: t.location(in: view)) { perform(a) }
        }
    }

    override func touchesEnded(_ touches: Set<UITouch>, in view: UIView) {
        for t in touches {
            let id = touchID(t)
            liveTouches[id] = nil
            if acceptsGestures, let a = gesture.ended(id: id, at: t.location(in: view)) { perform(a) }
        }
    }

    override func touchesCancelled(_ touches: Set<UITouch>, in view: UIView) {
        for t in touches {
            let id = touchID(t)
            liveTouches[id] = nil
            if let a = gesture.cancelled(id: id) { perform(a) }
        }
    }

    private func perform(_ a: ArenaGesture.Action) {
        switch a {
        case .evade(let lateral): input(.sidestep(lateral > 0 ? 1 : -1))
        case .dash: input(.moveForward)
        case .stepBack: input(.moveBack)
        case .basic: input(.tap)
        case .chargeStart: input(.chargeBegin)
        case .chargeEnd: input(.chargeEnd)
        }
    }
}

extension UIFont {
    /// Heavy italic system font (fighting-game numbers / combo counter).
    static func italic(_ size: CGFloat, _ weight: UIFont.Weight) -> UIFont {
        let base = UIFont.systemFont(ofSize: size, weight: weight)
        guard let d = base.fontDescriptor.withSymbolicTraits(base.fontDescriptor.symbolicTraits.union(.traitItalic)) else { return base }
        return UIFont(descriptor: d, size: size)
    }
}
