import SwiftUI
import UIKit
import BattleCore

/// Discrete HUD state. Values are only assigned when they change, so SwiftUI re-renders on
/// HP / Ki integers, hand and state changes — never every frame.
@MainActor
final class CoreHUDModel: ObservableObject {
    struct CardVM: Equatable, Identifiable {
        let id: Int
        let slot: Int
        let name: String
        let kind: BattleCore.CardKind
        let cost: Int
        let orb: Bool
        var playable: Bool
    }

    struct FighterVM: Equatable {
        var name = ""
        var element: BattleCore.Element = .lgt
        var hp = 0
        var maxHP = 1
        var portraitID = ""
    }

    struct BenchVM: Equatable, Identifiable {
        let id: Int            // team index
        let name: String
        let element: BattleCore.Element
        let hp: Double         // fraction
        let ko: Bool
        let image: UIImage?
    }

    @Published var bench: [BenchVM] = []
    @Published var switchCooldown = 0
    @Published var haptics = Haptics.enabled
    @Published var timer = 180
    @Published var player = FighterVM()
    @Published var enemy = FighterVM()
    @Published var enemyBench: [BenchVM] = []    // benched enemies: portrait, element, HP fraction, KO
    @Published var ki = 0
    @Published var vanish = 100
    /// Rising Rush guess / pick countdown (seconds left) and the player's hand names for picking.
    @Published var rushTimeLeft = 0.0
    @Published var cards: [CardVM?] = [nil, nil, nil, nil]
    @Published var combo = 0
    @Published var zone: Zone = .mid
    @Published var orbs = 0
    @Published var locked = false
    @Published var paused = false
    @Published var auto = false
    /// Unique gauge (nil = fighter has none).
    @Published var gaugeType: UniqueGaugeType?
    @Published var gauge = 0
    @Published var overload = false
    @Published var canRush = false
    /// Clash bar 0…999 while a clash runs (nil otherwise); locked score once tapped.
    @Published var clashBar: Int?
    @Published var clashLocked: Int?
    enum RushMode: Equatable { case none, pick, guess, wait }
    @Published var rushMode: RushMode = .none
    var onRush: () -> Void = {}
    var onAbility: () -> Void = {}
    /// Main ability: seconds until unlock, -1 when used.
    @Published var abilityIn = 0
    @Published var abilityReady = false

    var onPlay: (Int) -> Void = { _ in }
    var onSwitch: (Int) -> Void = { _ in }
    var onHaptics: () -> Void = {}
    var onPause: () -> Void = {}
    var onResume: () -> Void = {}
    var onQuit: () -> Void = {}
    var onAuto: () -> Void = {}

    func set<T: Equatable>(_ kp: ReferenceWritableKeyPath<CoreHUDModel, T>, _ v: T) {
        if self[keyPath: kp] != v { self[keyPath: kp] = v }
    }

    /// Pull the discrete values out of the engine (cheap; only changed values publish).
    func sync(_ e: BattleEngine) {
        set(\.timer, Int(e.timer.rounded(.up)))
        let p = e.sides[0], q = e.sides[1]
        set(\.player, vm(p.current))
        set(\.enemy, vm(q.current))
        set(\.enemyBench, q.team.indices.filter { $0 != q.active }.map { i in
            let f = q.team[i]
            return BenchVM(id: i, name: CoreVisuals.name(f.def), element: f.def.element, hp: max(0, f.hp) / f.maxHP, ko: f.isKO,
                           image: Portraits.image(CoreVisuals.visual(f.def), .bust, size: CGSize(width: 48, height: 48)))
        })
        set(\.ki, Int(p.ki))
        set(\.vanish, Int(p.current.vanish))
        set(\.combo, p.comboHits)
        set(\.zone, e.zone)
        set(\.orbs, p.orbs)
        set(\.gaugeType, p.current.def.gauge)
        set(\.gauge, Int(p.current.gauge))
        set(\.overload, p.current.overload)
        set(\.canRush, e.canRush(side: 0))
        set(\.abilityReady, e.abilityReady(side: 0))
        set(\.abilityIn, p.current.abilityUsed ? -1 : Int(e.abilityCountdown(side: 0).rounded(.up)))
        if let c = e.clash {
            set(\.clashBar, c.scores[0] ?? c.bar(at: e.time))
            set(\.clashLocked, c.scores[0])
        } else {
            set(\.clashBar, nil)
            set(\.clashLocked, nil)
        }
        if let r = e.rush, r.landed {
            set(\.rushTimeLeft, max(0, (r.guessUntil - e.time).rounded(toPlaces: 1)))
        }
        if let r = e.rush {
            set(\.rushMode, r.attacker == 0 ? (r.landed ? .wait : .pick) : (r.landed && r.guess == nil ? .guess : .wait))
        } else {
            set(\.rushMode, .none)
        }
        set(\.locked, p.current.phase == .stunned)
        set(\.switchCooldown, Int(e.switchCooldown(side: 0).rounded(.up)))
        set(\.bench, p.team.indices.filter { $0 != p.active }.map { i in
            let f = p.team[i]
            return BenchVM(id: i, name: CoreVisuals.name(f.def), element: f.def.element, hp: max(0, f.hp) / f.maxHP, ko: f.isKO,
                           image: Portraits.image(CoreVisuals.visual(f.def), .bust, size: CGSize(width: 56, height: 56)))
        })
        let cards: [CardVM?] = (0..<4).map { i in
            guard let h = p.hand[i] else { return nil }
            return CardVM(id: h.id, slot: i, name: CoreVisuals.cardName(h.card), kind: h.card.kind,
                          cost: Int(e.cost(of: h.card, side: 0)), orb: h.orb, playable: e.canPlay(side: 0, slot: i))
        }
        set(\.cards, cards)
    }

    private func vm(_ f: FighterState) -> FighterVM {
        FighterVM(name: CoreVisuals.name(f.def), element: f.def.element, hp: Int(f.hp.rounded(.up)), maxHP: Int(f.maxHP),
                  portraitID: f.def.id)
    }
}

// MARK: - Views

private extension View {
    /// Every HUD panel uses native Liquid Glass (iOS 26) / frosted material fallback.
    func glassBox(_ r: CGFloat = 16) -> some View { lg(r) }
}

struct ElementBadge: View {
    let element: BattleCore.Element
    var body: some View {
        SwiftUI.Text(L10n.isZH ? element.nameZH : element.nameEN)
            .font(.system(size: 9, weight: .bold))
            .padding(.horizontal, 5).padding(.vertical, 1.5)
            .background(Capsule().fill(Color(CoreVisuals.color(element)).opacity(0.85)))
            .foregroundStyle(Color.black.opacity(0.8))
    }
}

struct HPBar: View {
    let fraction: Double
    let color: Color
    var body: some View {
        GeometryReader { g in
            ZStack(alignment: .leading) {
                Capsule().fill(.white.opacity(0.15))
                Capsule().fill(color).frame(width: max(0, g.size.width * fraction))
            }
        }
        .frame(height: 6)
        .animation(.easeOut(duration: 0.2), value: fraction)
    }
}

/// DBL-style health color: green → yellow → red as HP drops.
func hpColor(_ f: Double) -> Color {
    f > 0.5 ? Color(red: 0.36, green: 0.93, blue: 0.36) : (f > 0.2 ? Color(red: 1, green: 0.84, blue: 0.25) : Color(red: 1, green: 0.32, blue: 0.28))
}

/// Parallelogram HP bar (slanted ends), the battle HUD's signature shape.
struct SlantBar: View {
    let fraction: Double
    var height: CGFloat = 12
    var skew: CGFloat = 8
    var body: some View {
        GeometryReader { g in
            ZStack(alignment: .leading) {
                Slant(skew: skew).fill(Color.black.opacity(0.55))
                Slant(skew: skew).fill(hpColor(fraction))
                    .frame(width: max(0, g.size.width * fraction))
                    .shadow(color: hpColor(fraction).opacity(0.6), radius: 4)
                Slant(skew: skew).stroke(Color.white.opacity(0.35), lineWidth: 0.8)
            }
        }
        .frame(height: height)
        .animation(.easeOut(duration: 0.25), value: fraction)
    }

    struct Slant: Shape {
        let skew: CGFloat
        func path(in r: CGRect) -> Path {
            var p = Path()
            p.move(to: CGPoint(x: r.minX + skew, y: r.minY))
            p.addLine(to: CGPoint(x: r.maxX, y: r.minY))
            p.addLine(to: CGPoint(x: r.maxX - skew, y: r.maxY))
            p.addLine(to: CGPoint(x: r.minX, y: r.maxY))
            p.closeSubpath()
            return p
        }
    }
}

private struct OutlinedNumber: View {
    let text: String
    var size: CGFloat
    var body: some View {
        SwiftUI.Text(text)
            .font(.system(size: size, weight: .black, design: .rounded)).italic()
            .foregroundStyle(.white)
            .shadow(color: .black, radius: 0, x: 1.2, y: 1.2)
            .shadow(color: .black.opacity(0.8), radius: 2)
    }
}

/// Round portrait with element ring and an optional mini HP bar underneath (reserves, bench, active).
private struct RoundPortrait: View {
    let image: UIImage?
    let element: BattleCore.Element
    var size: CGFloat = 42
    var hp: Double? = nil
    var ko = false
    var body: some View {
        VStack(spacing: 2) {
            ZStack {
                Circle().fill(Color.black.opacity(0.55))
                if let image { Image(uiImage: image).resizable().scaledToFill().clipShape(Circle()).padding(2) }
                Circle().stroke(Color(CoreVisuals.color(element)), lineWidth: 2)
                if ko {
                    Circle().fill(Color.black.opacity(0.65))
                    Image(systemName: "xmark").font(.system(size: size * 0.32, weight: .bold)).foregroundStyle(.white.opacity(0.7))
                }
            }
            .frame(width: size, height: size)
            if let hp {
                SlantBar(fraction: ko ? 0 : hp, height: 4, skew: 2).frame(width: size)
            }
        }
    }
}

/// Top: timer (left), enemy HP bar across the top, enemy portrait + reserves down the right edge.
struct CoreTopHUD: View {
    @ObservedObject var m: CoreHUDModel

    var body: some View {
        HStack(alignment: .top, spacing: 8) {
            VStack(alignment: .leading, spacing: 8) {
                OutlinedNumber(text: "\(m.timer)", size: 30)
                HStack(spacing: 6) {
                    Button(action: m.onPause) {
                        Image(systemName: "pause.fill").font(.system(size: 11, weight: .bold)).frame(width: 30, height: 30)
                            .background(Circle().fill(Color.black.opacity(0.45)))
                    }
                    Button(action: m.onAuto) {
                        SwiftUI.Text(m.auto ? (L10n.isZH ? "自动中" : "AUTO") : (L10n.isZH ? "自动" : "AUTO"))
                            .font(.system(size: 10, weight: .bold)).padding(.horizontal, 9).frame(height: 30)
                            .background(Capsule().fill(m.auto ? Color(Theme.accent).opacity(0.85) : Color.black.opacity(0.45)))
                            .foregroundStyle(m.auto ? Color.black : Color.white)
                    }
                }
                SwiftUI.Text(zoneName).font(.system(size: 10, weight: .bold))
                    .padding(.horizontal, 8).frame(height: 20)
                    .background(Capsule().fill(Color.black.opacity(0.45)))
            }
            .buttonStyle(.plain)
            Spacer(minLength: 0)
            VStack(alignment: .trailing, spacing: 3) {
                SlantBar(fraction: Double(m.enemy.hp) / Double(max(1, m.enemy.maxHP)), height: 14, skew: 10)
                    .frame(maxWidth: 270)
                HStack(spacing: 6) {
                    ElementBadge(element: m.enemy.element)
                    SwiftUI.Text(m.enemy.name).font(.system(size: 11, weight: .bold)).lineLimit(1)
                    OutlinedNumber(text: m.enemy.hp.formatted(), size: 14)
                }
                HStack(alignment: .top, spacing: 8) {
                    Spacer(minLength: 0)
                    VStack(spacing: 6) {
                        RoundPortrait(image: enemyImage, element: m.enemy.element, size: 50)
                        ForEach(m.enemyBench) { b in
                            RoundPortrait(image: b.image, element: b.element, size: 38, hp: b.hp, ko: b.ko)
                        }
                    }
                }
            }
            .frame(maxWidth: 280)
        }
        .foregroundStyle(.white)
        .padding(.horizontal, 12)
    }

    private var enemyImage: UIImage? {
        FighterRoster.byID(m.enemy.portraitID).flatMap {
            Portraits.image(CoreVisuals.visual($0), .bust, size: CGSize(width: 64, height: 64))
        }
    }

    private var zoneName: String {
        switch m.zone {
        case .close: return L10n.isZH ? "近距离" : "CLOSE"
        case .mid: return L10n.isZH ? "中距离" : "MID"
        case .long: return L10n.isZH ? "远距离" : "LONG"
        }
    }
}

/// Bottom (DBL layout): teammates down the left edge, Rising Rush orbs down the right edge, round Ki gauge +
/// vanish gauge, four slanted cards, then the player portrait and a long HP bar along the bottom.
struct CoreBottomHUD: View {
    @ObservedObject var m: CoreHUDModel

    var body: some View {
        VStack(spacing: 6) {
            HStack(alignment: .bottom) {
                VStack(alignment: .leading, spacing: 8) {
                    ForEach(m.bench) { b in
                        BenchButton(vm: b, cooldown: m.switchCooldown, highlight: m.locked) { m.onSwitch(b.id) }
                    }
                    if m.locked {
                        SwiftUI.Text(m.switchCooldown == 0 ? (L10n.isZH ? "点头像援护" : "TAP TO COVER") : (L10n.isZH ? "受击中" : "COMBO'D"))
                            .font(.system(size: 9, weight: .heavy))
                            .foregroundStyle(Color(red: 1, green: 0.48, blue: 0.44))
                    }
                }
                Spacer()
                VStack(alignment: .trailing, spacing: 6) {
                    if m.abilityIn >= 0 {
                        Button(action: m.onAbility) {
                            ZStack {
                                Circle().fill(m.abilityReady ? Color(Theme.accent) : Color.black.opacity(0.5))
                                VStack(spacing: 0) {
                                    Image(systemName: "star.fill").font(.system(size: 14, weight: .bold))
                                    SwiftUI.Text(m.abilityReady ? (L10n.isZH ? "主能力" : "ABL") : "\(m.abilityIn)")
                                        .font(.system(size: 8, weight: .heavy))
                                }
                                .foregroundStyle(m.abilityReady ? Color.black : Color.white.opacity(0.7))
                            }
                            .frame(width: 44, height: 44)
                        }
                        .buttonStyle(.plain)
                        .disabled(!m.abilityReady)
                    }
                    if m.canRush {
                        Button(action: m.onRush) {
                            SwiftUI.Text(L10n.isZH ? "升龙" : "RUSH").font(.system(size: 11, weight: .black)).italic()
                                .padding(.horizontal, 10).frame(height: 30)
                                .background(Capsule().fill(Color(Theme.accent)))
                                .foregroundStyle(.black)
                        }
                        .buttonStyle(.plain)
                    }
                    // Rising Rush orbs, vertical like the reference.
                    VStack(spacing: 4) {
                        ForEach(0..<7, id: \.self) { i in
                            Circle()
                                .fill(6 - i < m.orbs ? RadialGradient(colors: [Color(red: 1, green: 0.85, blue: 0.4), .orange],
                                                                      center: .topLeading, startRadius: 1, endRadius: 12)
                                                     : RadialGradient(colors: [Color.white.opacity(0.12), Color.white.opacity(0.06)],
                                                                      center: .center, startRadius: 1, endRadius: 12))
                                .overlay(Circle().stroke(Color.white.opacity(0.25), lineWidth: 0.6))
                                .frame(width: 15, height: 15)
                        }
                    }
                }
            }
            if m.rushMode != .none {
                SwiftUI.Text(rushPrompt).font(.system(size: 13, weight: .heavy)).foregroundStyle(Color(Theme.accent))
                    .shadow(color: .black, radius: 2)
            }
            VanishGauge(value: m.vanish)
            HStack(alignment: .bottom, spacing: 6) {
                // Ki ring with the number beside it.
                VStack(alignment: .leading, spacing: 4) {
                    HStack(alignment: .lastTextBaseline, spacing: 2) {
                        Ring(value: Double(m.ki) / 100, color: Color(red: 0.25, green: 0.9, blue: 0.85), size: 40, line: 5)
                        OutlinedNumber(text: "\(m.ki)", size: 22)
                    }
                }
                .frame(width: 84, alignment: .leading)
                HStack(spacing: 5) {
                    ForEach(0..<4, id: \.self) { i in
                        CardSlot(card: m.cards[i]) { m.onPlay(i) }
                    }
                }
                .transformEffect(CGAffineTransform(a: 1, b: -0.06, c: 0, d: 1, tx: 0, ty: 8))
            }
            if let g = m.gaugeType {
                HStack(spacing: 6) {
                    SwiftUI.Text(m.overload ? (L10n.isZH ? "超载" : "OVERLOAD") : (L10n.isZH ? g.nameZH : g.rawValue.uppercased()))
                        .font(.system(size: 9, weight: .heavy)).foregroundStyle(Self.gaugeColor(g))
                    HPBar(fraction: m.overload ? 1 : Double(m.gauge) / 100, color: Self.gaugeColor(g))
                }
                .padding(.leading, 64)
            }
            HStack(alignment: .bottom, spacing: 6) {
                RoundPortrait(image: playerImage, element: m.player.element, size: 56)
                VStack(alignment: .leading, spacing: 2) {
                    HStack(spacing: 6) {
                        SwiftUI.Text(m.player.name).font(.system(size: 11, weight: .bold)).lineLimit(1)
                        ElementBadge(element: m.player.element)
                        Spacer()
                        OutlinedNumber(text: m.player.hp.formatted(), size: 15)
                    }
                    SlantBar(fraction: Double(m.player.hp) / Double(max(1, m.player.maxHP)), height: 14, skew: 10)
                }
            }
        }
        .foregroundStyle(.white)
        .padding(.horizontal, 12)
    }

    private var playerImage: UIImage? {
        FighterRoster.byID(m.player.portraitID).flatMap {
            Portraits.image(CoreVisuals.visual($0), .bust, size: CGSize(width: 72, height: 72))
        }
    }

    private var rushPrompt: String {
        switch m.rushMode {
        case .pick: return L10n.isZH ? "升龙冲击！选择一张卡 · PICK A CARD" : "RISING RUSH! Pick a card"
        case .guess: return L10n.isZH ? "对手升龙！猜中他的卡 · GUESS 1 OF 4" : "ENEMY RUSH! Guess 1 of 4"
        case .wait, .none: return L10n.isZH ? "升龙冲击 · RISING RUSH" : "RISING RUSH"
        }
    }

    static func gaugeColor(_ g: UniqueGaugeType) -> Color {
        switch g {
        case .attack: return Color(red: 1, green: 0.45, blue: 0.25)
        case .autoEvade: return Color(red: 0.85, green: 0.9, blue: 1)
        case .counter: return Color(red: 0.8, green: 0.6, blue: 1)
        case .release: return Color(red: 0.4, green: 0.75, blue: 1)
        }
    }
}

/// Vanish gauge: a full-width Liquid Glass bar above the cards; glows and reads "READY" when a vanish is available.
private struct VanishGauge: View {
    let value: Int
    var body: some View {
        let ready = value >= 100
        let c = Color(red: 0.45, green: 0.85, blue: 1)
        HStack(spacing: 8) {
            Image(systemName: "figure.run").font(.system(size: 12, weight: .bold)).foregroundStyle(.white)
            SwiftUI.Text(L10n.isZH ? "瞬移" : "VANISH").font(.system(size: 11, weight: .heavy)).foregroundStyle(.white)
                .shadow(color: .black.opacity(0.6), radius: 1)
            GeometryReader { g in
                ZStack(alignment: .leading) {
                    Capsule().fill(Color.white.opacity(0.12))
                    Capsule().fill(LinearGradient(colors: [c.opacity(0.7), c], startPoint: .leading, endPoint: .trailing))
                        .frame(width: g.size.width * CGFloat(min(100, value)) / 100)
                        .shadow(color: c.opacity(ready ? 0.9 : 0), radius: ready ? 6 : 0)
                }
            }
            .frame(height: 8)
            SwiftUI.Text(ready ? (L10n.isZH ? "可瞬移" : "READY") : "\(value)%")
                .font(.system(size: 11, weight: .heavy, design: .rounded))
                .foregroundStyle(ready ? c : .white)
                .shadow(color: .black.opacity(0.6), radius: 1)
                .frame(width: 52, alignment: .trailing)
        }
        .padding(.horizontal, 12).padding(.vertical, 7)
        .lgCapsule(tint: ready ? c.opacity(0.35) : nil)
        .animation(.easeOut(duration: 0.2), value: value)
    }
}

private struct Ring: View {
    let value: Double
    let color: Color
    var size: CGFloat
    var line: CGFloat
    var body: some View {
        ZStack {
            Circle().fill(Color.clear).lgCircle()
            Circle().stroke(Color.white.opacity(0.12), lineWidth: line)
            Circle().trim(from: 0, to: max(0, min(1, value)))
                .stroke(color, style: StrokeStyle(lineWidth: line, lineCap: .round))
                .rotationEffect(.degrees(-90))
                .shadow(color: color.opacity(0.7), radius: 3)
        }
        .frame(width: size, height: size)
        .animation(.easeOut(duration: 0.2), value: value)
    }
}

/// Strike clash: a fast 0–999 bar on native Liquid Glass; tap anywhere to lock.
struct CoreClashOverlay: View {
    @ObservedObject var m: CoreHUDModel
    @State private var pulse = false
    var body: some View {
        if let v = m.clashBar {
            VStack(spacing: 12) {
                SwiftUI.Text(L10n.isZH ? "炸裂冲击" : "CLASH")
                    .font(.system(size: 30, weight: .black)).italic()
                    .foregroundStyle(LinearGradient(colors: [.yellow, .orange], startPoint: .top, endPoint: .bottom))
                    .shadow(color: .orange.opacity(0.8), radius: 8)
                GeometryReader { g in
                    ZStack(alignment: .leading) {
                        Capsule().fill(Color.white.opacity(0.12))
                        Capsule().fill(LinearGradient(colors: [.orange, .yellow, .white], startPoint: .leading, endPoint: .trailing))
                            .frame(width: g.size.width * CGFloat(v) / 999)
                            .shadow(color: .yellow.opacity(0.8), radius: 6)
                        // Sweet-spot marker near the top of the range.
                        Rectangle().fill(Color.white.opacity(0.8)).frame(width: 2).offset(x: g.size.width * 0.9)
                    }
                }
                .frame(height: 16)
                SwiftUI.Text("\(v)")
                    .font(.system(size: 46, weight: .heavy, design: .rounded))
                    .foregroundStyle(m.clashLocked != nil ? Color(Theme.accent) : .white)
                    .contentTransition(.numericText())
                SwiftUI.Text(m.clashLocked != nil ? (L10n.isZH ? "已锁定！等待对手" : "LOCKED! waiting…") : (L10n.isZH ? "点击屏幕锁定！" : "TAP TO LOCK!"))
                    .font(.system(size: 15, weight: .heavy))
                    .scaleEffect(pulse && m.clashLocked == nil ? 1.12 : 1)
                    .animation(.easeInOut(duration: 0.25).repeatForever(autoreverses: true), value: pulse)
            }
            .padding(22)
            .lg(28, tint: Color.orange.opacity(0.35))
            .padding(.horizontal, 28)
            .foregroundStyle(.white)
            .allowsHitTesting(false)
            .onAppear { pulse = true }
        }
    }
}

/// Rising Rush 4-way choice on Liquid Glass: pick a card (attacker) or guess one (defender), with a countdown.
struct CoreRushOverlay: View {
    @ObservedObject var m: CoreHUDModel
    var body: some View {
        if m.rushMode == .pick || m.rushMode == .guess {
            let guessing = m.rushMode == .guess
            VStack(spacing: 14) {
                SwiftUI.Text(guessing ? (L10n.isZH ? "对手升龙冲击！" : "ENEMY RISING RUSH!") : (L10n.isZH ? "升龙冲击！" : "RISING RUSH!"))
                    .font(.system(size: 24, weight: .black)).italic()
                    .foregroundStyle(LinearGradient(colors: [.yellow, .orange], startPoint: .top, endPoint: .bottom))
                SwiftUI.Text(guessing ? (L10n.isZH ? "猜中对手选的卡就能弹反" : "Guess the card to parry")
                                      : (L10n.isZH ? "选一张卡，对手猜中会被弹反" : "Pick a card — if they guess it, you're parried"))
                    .font(.system(size: 12, weight: .semibold)).opacity(0.85)
                HStack(spacing: 10) {
                    ForEach(0..<4, id: \.self) { i in
                        Button { m.onPlay(i) } label: {
                            VStack(spacing: 6) {
                                if guessing {
                                    SwiftUI.Text("?").font(.system(size: 34, weight: .black, design: .rounded))
                                } else if let c = m.cards[i] {
                                    Image(systemName: CoreVisuals.kindSymbol(c.kind)).font(.system(size: 22, weight: .bold))
                                    SwiftUI.Text(c.name).font(.system(size: 10, weight: .semibold)).lineLimit(2).multilineTextAlignment(.center)
                                } else {
                                    SwiftUI.Text("—")
                                }
                            }
                            .frame(maxWidth: .infinity, minHeight: 96)
                            .padding(6)
                            .lg(16, tint: guessing ? Color.purple.opacity(0.4) : Color.orange.opacity(0.4), interactive: true)
                        }
                        .buttonStyle(.plain)
                    }
                }
                if guessing {
                    ProgressView(value: max(0, min(1, m.rushTimeLeft / 3))).tint(.yellow)
                    SwiftUI.Text(String(format: "%.1f s", m.rushTimeLeft)).font(.system(size: 12, weight: .semibold, design: .monospaced))
                }
            }
            .padding(20)
            .lg(28)
            .padding(.horizontal, 16)
            .foregroundStyle(.white)
            .transition(.scale.combined(with: .opacity))
        }
    }
}

/// Benched teammate: portrait with element ring, HP arc, cooldown overlay. Tap to tag in.
private struct BenchButton: View {
    let vm: CoreHUDModel.BenchVM
    let cooldown: Int
    let highlight: Bool
    let tap: () -> Void

    var body: some View {
        Button(action: tap) {
            ZStack {
                Circle().fill(Color.black.opacity(0.5))
                if let img = vm.image {
                    Image(uiImage: img).resizable().scaledToFill().clipShape(Circle()).padding(3)
                }
                Circle().trim(from: 0, to: vm.hp).stroke(Color(red: 0.49, green: 0.89, blue: 0.66), style: StrokeStyle(lineWidth: 3, lineCap: .round))
                    .rotationEffect(.degrees(-90)).padding(1.5)
                Circle().stroke(Color(CoreVisuals.color(vm.element)).opacity(0.9), lineWidth: 1).padding(5)
                if vm.ko {
                    Circle().fill(Color.black.opacity(0.65))
                    Image(systemName: "xmark").font(.system(size: 16, weight: .bold)).foregroundStyle(.white.opacity(0.7))
                } else if cooldown > 0 {
                    Circle().fill(Color.black.opacity(0.55))
                    SwiftUI.Text("\(cooldown)").font(.system(size: 16, weight: .heavy, design: .rounded))
                }
            }
            .frame(width: 50, height: 50)
            .overlay(Circle().stroke(Color(Theme.accent), lineWidth: highlight && cooldown == 0 && !vm.ko ? 2 : 0).padding(-3))
        }
        .buttonStyle(.plain)
        .disabled(vm.ko || cooldown > 0)
    }
}

private struct KiGauge: View {
    let label: String
    let value: Int
    let color: Color
    var body: some View {
        HStack(spacing: 6) {
            SwiftUI.Text(label).font(.system(size: 9, weight: .bold)).foregroundStyle(color)
            HPBar(fraction: Double(value) / 100, color: color)
            SwiftUI.Text("\(value)").font(.system(size: 11, weight: .semibold, design: .monospaced)).frame(width: 26, alignment: .trailing)
        }
    }
}

private struct CardSlot: View {
    let card: CoreHUDModel.CardVM?
    let tap: () -> Void

    var body: some View {
        Button(action: tap) {
            ZStack {
                RoundedRectangle(cornerRadius: 14, style: .continuous).stroke(tint.opacity(0.85), lineWidth: 1.2)
                if let c = card {
                    VStack(spacing: 4) {
                        HStack {
                            SwiftUI.Text("\(c.cost)").font(.system(size: 13, weight: .heavy, design: .rounded))
                                .frame(width: 24, height: 24).background(Circle().fill(.black.opacity(0.55)))
                            Spacer()
                            if c.orb { Image(systemName: "star.circle.fill").font(.system(size: 14)).foregroundStyle(Color(Theme.accent)) }
                        }
                        Spacer(minLength: 0)
                        Image(systemName: CoreVisuals.kindSymbol(c.kind)).font(.system(size: 20, weight: .semibold)).foregroundStyle(tint)
                        Spacer(minLength: 0)
                        SwiftUI.Text(CoreVisuals.kindName(c.kind)).font(.system(size: 8, weight: .bold)).foregroundStyle(tint)
                        SwiftUI.Text(c.name).font(.system(size: 11, weight: .semibold)).lineLimit(1).minimumScaleFactor(0.7)
                    }
                    .padding(6)
                } else {
                    ProgressView().tint(.white.opacity(0.5))
                }
            }
            .aspectRatio(0.72, contentMode: .fit)
            .lg(14, tint: tint, interactive: true)
            .opacity(card?.playable == true ? 1 : 0.45)
            .scaleEffect(card?.playable == true ? 1 : 0.96)
            .animation(.easeOut(duration: 0.15), value: card?.playable)
        }
        .buttonStyle(.plain)
        .disabled(card == nil)
    }

    private var tint: Color { card.map { Color(CoreVisuals.kindColor($0.kind)) } ?? .gray }
}

struct CorePauseOverlay: View {
    @ObservedObject var m: CoreHUDModel
    @ObservedObject var cam = CameraSettings.shared
    @State private var tuning = false
    @State private var particles = VFX.particlesEnabled

    var body: some View {
        if m.paused {
            ZStack(alignment: .bottom) {
                Color.black.opacity(tuning ? 0 : 0.45).ignoresSafeArea()
                if tuning { cameraPanel } else { menu.frame(maxHeight: .infinity) }
            }
            .foregroundStyle(.white)
        }
    }

    private var menu: some View {
        VStack(spacing: 14) {
            SwiftUI.Text(L10n.isZH ? "已暂停" : "Paused").font(.system(size: 20, weight: .semibold))
            Button(action: m.onResume) {
                SwiftUI.Text(L10n.isZH ? "继续" : "Resume").font(.system(size: 16, weight: .semibold))
                    .frame(maxWidth: .infinity, minHeight: 44)
                    .background(Capsule().fill(Color(Theme.accent))).foregroundStyle(.black)
            }
            Button { tuning = true } label: {
                HStack {
                    Image(systemName: "camera.viewfinder")
                    SwiftUI.Text(L10n.isZH ? "自定义视角" : "Camera view")
                }
                .font(.system(size: 15, weight: .medium))
                .frame(maxWidth: .infinity, minHeight: 40)
            }
            .glassBox(20)
            Button {
                particles.toggle()
                VFX.particlesEnabled = particles
                Haptics.select()
            } label: {
                HStack {
                    Image(systemName: particles ? "sparkles" : "nosign")
                    SwiftUI.Text(particles ? (L10n.isZH ? "粒子特效：开" : "Particles: On") : (L10n.isZH ? "粒子特效：关" : "Particles: Off"))
                }
                .font(.system(size: 15, weight: .medium))
                .frame(maxWidth: .infinity, minHeight: 40)
            }
            .glassBox(20)
            Button(action: m.onHaptics) {
                HStack {
                    Image(systemName: m.haptics ? "iphone.radiowaves.left.and.right" : "iphone.slash")
                    SwiftUI.Text(m.haptics ? (L10n.isZH ? "震动：开" : "Vibration: On") : (L10n.isZH ? "震动：关" : "Vibration: Off"))
                }
                .font(.system(size: 15, weight: .medium))
                .frame(maxWidth: .infinity, minHeight: 40)
            }
            .glassBox(20)
            Button(action: m.onQuit) {
                SwiftUI.Text(L10n.isZH ? "退出战斗" : "Quit").font(.system(size: 15, weight: .medium))
                    .frame(maxWidth: .infinity, minHeight: 40)
            }
            .glassBox(20)
        }
        .padding(24).frame(width: 300).glassBox(28)
    }

    /// Bottom sheet with live preview: the battle stays visible above while you drag.
    private var cameraPanel: some View {
        VStack(alignment: .leading, spacing: 10) {
            HStack {
                SwiftUI.Text(L10n.isZH ? "自定义视角 · 实时预览" : "Camera view · live preview").font(.system(size: 15, weight: .bold))
                Spacer()
                Button(L10n.isZH ? "恢复默认" : "Reset") { cam.reset() }.font(.system(size: 13, weight: .semibold))
            }
            ScrollView(.horizontal, showsIndicators: false) {
                HStack(spacing: 8) {
                    ForEach(CameraSettings.presets) { p in
                        Button(L10n.isZH ? p.zh : p.en) { cam.apply(p); Haptics.select() }
                            .font(.system(size: 12, weight: .semibold))
                            .padding(.horizontal, 12).frame(height: 30)
                            .background(Capsule().fill(Color.white.opacity(0.14)))
                    }
                }
            }
            slider(L10n.isZH ? "距离" : "Distance", $cam.distance, 0.5...1.7, "×%.2f")
            slider(L10n.isZH ? "高度" : "Height", $cam.height, 0.4...1.8, "×%.2f")
            slider(L10n.isZH ? "左右" : "Side", $cam.side, -2...2, "%+.1f m")
            slider(L10n.isZH ? "视野" : "FOV", $cam.fov, 36...66, "%.0f°")
            Toggle(L10n.isZH ? "命中震屏" : "Screen shake", isOn: $cam.shake).font(.system(size: 13))
            Button { tuning = false } label: {
                SwiftUI.Text(L10n.isZH ? "完成" : "Done").font(.system(size: 15, weight: .semibold))
                    .frame(maxWidth: .infinity, minHeight: 42)
                    .background(Capsule().fill(Color(Theme.accent))).foregroundStyle(.black)
            }
        }
        .padding(18)
        .glassBox(24)
        .padding(.horizontal, 12)
        .padding(.bottom, 8)
    }

    private func slider(_ title: String, _ v: Binding<Double>, _ r: ClosedRange<Double>, _ fmt: String) -> some View {
        HStack(spacing: 10) {
            SwiftUI.Text(title).font(.system(size: 12, weight: .semibold)).frame(width: 44, alignment: .leading)
            Slider(value: v, in: r).tint(Color(Theme.accent))
            SwiftUI.Text(String(format: fmt, v.wrappedValue)).font(.system(size: 11, design: .monospaced)).frame(width: 56, alignment: .trailing)
        }
    }
}

private extension Double {
    func rounded(toPlaces p: Int) -> Double {
        let m = pow(10, Double(p))
        return (self * m).rounded() / m
    }
}
