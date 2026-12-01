import SwiftUI

// Native iOS 26 Liquid Glass building blocks for every button and gauge in the SwiftUI HUD / menus.
// On iOS 26 they use the system APIs (`.buttonStyle(.glass)`, `.glassProminent`, `.glassEffect`, `GlassEffectContainer`);
// older systems fall back to the closest native material.

/// Shape of a glass button.
enum LGButtonShape {
    case capsule, circle, rounded(CGFloat)
}

private struct LGButtonStyleModifier: ViewModifier {
    let prominent: Bool
    let tint: Color?
    let shape: LGButtonShape

    func body(content: Content) -> some View {
        let shaped = content.lgBorderShape(shape)
        if #available(iOS 26.0, *) {
            if prominent {
                shaped.buttonStyle(.glassProminent).tint(tint)
            } else {
                shaped.buttonStyle(.glass).tint(tint)
            }
        } else {
            if prominent {
                shaped.buttonStyle(.borderedProminent).tint(tint)
            } else {
                shaped.buttonStyle(.bordered).tint(tint ?? .white)
            }
        }
    }
}

private extension View {
    @ViewBuilder func lgBorderShape(_ s: LGButtonShape) -> some View {
        switch s {
        case .capsule: buttonBorderShape(.capsule)
        case .circle:
            if #available(iOS 17.0, *) { buttonBorderShape(.circle) } else { buttonBorderShape(.capsule) }
        case .rounded(let r): buttonBorderShape(.roundedRectangle(radius: r))
        }
    }
}

extension View {
    /// Native Liquid Glass button style (`.glass`, or `.glassProminent` for primary actions), optionally tinted.
    func lgButton(prominent: Bool = false, tint: Color? = nil, shape: LGButtonShape = .capsule) -> some View {
        modifier(LGButtonStyleModifier(prominent: prominent, tint: tint, shape: shape)).environment(\.colorScheme, .dark)
    }
}

// MARK: - Glass surfaces

/// A shape filled with native Liquid Glass (tinted when `tint` is set). `strong` makes the tint dominant, for gauge fills.
struct LGSurface<S: Shape>: View {
    let shape: S
    var tint: Color? = nil
    var strong = false

    var body: some View {
        if #available(iOS 26.0, *) {
            Color.clear
                .glassEffect(glass, in: shape)
                .environment(\.colorScheme, .dark)
        } else {
            ZStack {
                shape.fill(.ultraThinMaterial)
                if let tint { shape.fill(tint.opacity(strong ? 0.85 : 0.35)) }
                shape.stroke(.white.opacity(0.18), lineWidth: 0.6)
            }
        }
    }

    @available(iOS 26.0, *)
    private var glass: SwiftUI.Glass {
        guard let tint else { return .regular }
        return .regular.tint(tint.opacity(strong ? 0.9 : 0.45))
    }
}

/// Groups glass shapes so they blend into one liquid surface (no-op before iOS 26).
struct LGContainer<Content: View>: View {
    var spacing: CGFloat = 0
    @ViewBuilder var content: Content
    var body: some View {
        if #available(iOS 26.0, *) {
            GlassEffectContainer(spacing: spacing) { content }
        } else {
            content
        }
    }
}

// MARK: - Gauges

/// Bar / parallelogram path for gauges (skew 0 = capsule-ended bar).
struct LGBarShape: Shape {
    var skew: CGFloat = 0
    func path(in r: CGRect) -> Path {
        if skew <= 0 { return Capsule().path(in: r) }
        var p = Path()
        p.move(to: CGPoint(x: r.minX + skew, y: r.minY))
        p.addLine(to: CGPoint(x: r.maxX, y: r.minY))
        p.addLine(to: CGPoint(x: r.maxX - skew, y: r.maxY))
        p.addLine(to: CGPoint(x: r.minX, y: r.maxY))
        p.closeSubpath()
        return p
    }
}

/// Linear gauge in the Control Center slider style: a clear Liquid Glass track with a solid white fill (no colour in
/// the bar itself). When the value carries a colour (HP state, gauge type), `sphere` adds a small glass sphere gauge
/// filled with that colour at the start of the bar. Optional marker (0…1) for sweet spots.
struct LGGauge: View {
    let fraction: Double
    let color: Color
    var height: CGFloat = 8
    var skew: CGFloat = 0
    var marker: Double? = nil
    var fromRight = false
    var sphere = false

    var body: some View {
        HStack(spacing: 5) {
            if sphere && !fromRight { LGSphereGauge(value: fraction, color: color, size: height + 10) }
            GeometryReader { g in
                let f = CGFloat(min(1, max(0, fraction)))
                let w = max(f > 0.001 ? height : 0, g.size.width * f)
                ZStack(alignment: fromRight ? .trailing : .leading) {
                    LGSurface(shape: LGBarShape(skew: skew))
                    if f > 0.001 {
                        LGBarShape(skew: skew).fill(Color.white.opacity(0.93))
                            .frame(width: w)
                            .shadow(color: .white.opacity(0.35), radius: 3)
                    }
                    if let marker {
                        Rectangle().fill(Color.black.opacity(0.55)).frame(width: 2)
                            .offset(x: g.size.width * CGFloat(marker) - 1)
                    }
                }
                .clipShape(LGBarShape(skew: skew))
            }
            .frame(height: height)
            if sphere && fromRight { LGSphereGauge(value: fraction, color: color, size: height + 10) }
        }
        .animation(.easeOut(duration: 0.22), value: fraction)
    }
}

/// Glossy coloured sphere (like a coloured app button in a glass tab bar): radial shading, specular highlight,
/// glass rim. Used wherever something must show a colour.
struct LGSphere: View {
    let color: Color
    var size: CGFloat
    var body: some View {
        ZStack {
            Circle().fill(RadialGradient(colors: [color.opacity(0.95), color, color.opacity(0.75)],
                                         center: UnitPoint(x: 0.35, y: 0.3), startRadius: 0, endRadius: size * 0.7))
            Circle().fill(LinearGradient(colors: [.black.opacity(0), .black.opacity(0.28)], startPoint: .top, endPoint: .bottom))
            Ellipse().fill(LinearGradient(colors: [.white.opacity(0.85), .white.opacity(0)], startPoint: .top, endPoint: .bottom))
                .frame(width: size * 0.55, height: size * 0.32)
                .offset(y: -size * 0.24)
            Circle().stroke(.white.opacity(0.55), lineWidth: max(0.8, size * 0.04))
        }
        .frame(width: size, height: size)
        .shadow(color: color.opacity(0.55), radius: size * 0.18)
    }
}

/// Liquid body with a moving wave surface (`level` 0…1 from the bottom).
struct LiquidWave: Shape {
    var level: CGFloat
    var phase: CGFloat
    var amplitude: CGFloat       // fraction of the height
    var frequency: CGFloat = 1.3

    func path(in r: CGRect) -> Path {
        var p = Path()
        let y0 = r.maxY - r.height * level
        let amp = r.height * amplitude
        p.move(to: CGPoint(x: r.minX, y: r.maxY))
        let steps = 28
        for i in 0...steps {
            let u = CGFloat(i) / CGFloat(steps)
            let x = r.minX + u * r.width
            let y = y0 + sin(u * 2 * .pi * frequency + phase) * amp
            p.addLine(to: CGPoint(x: x, y: y))
        }
        p.addLine(to: CGPoint(x: r.maxX, y: r.maxY))
        p.closeSubpath()
        return p
    }
}

/// Just the wave surface line (highlight on the liquid).
struct LiquidSurface: Shape {
    var level: CGFloat
    var phase: CGFloat
    var amplitude: CGFloat
    var frequency: CGFloat = 1.3

    func path(in r: CGRect) -> Path {
        var p = Path()
        let y0 = r.maxY - r.height * level
        let amp = r.height * amplitude
        let steps = 28
        for i in 0...steps {
            let u = CGFloat(i) / CGFloat(steps)
            let pt = CGPoint(x: r.minX + u * r.width, y: y0 + sin(u * 2 * .pi * frequency + phase) * amp)
            if i == 0 { p.move(to: pt) } else { p.addLine(to: pt) }
        }
        return p
    }
}

/// Sphere gauge: a native Liquid Glass shell holding animated coloured liquid — two moving wave layers with a lit
/// surface, rising bubbles, inner glow, specular highlights and a rim reflection. The liquid sloshes when the value
/// changes, the sphere glows when full and pulses red when `warn` is set and the level is low. Replaces every bar.
struct LGSphereGauge<Center: View>: View {
    let value: Double
    let color: Color
    var size: CGFloat
    var warn = false
    /// Optional mark (0…1) drawn across the sphere, e.g. the Clash sweet spot.
    var marker: Double? = nil
    @ViewBuilder var center: Center

    @State private var sloshAt = Date.distantPast

    init(value: Double, color: Color, size: CGFloat, warn: Bool = false, marker: Double? = nil, @ViewBuilder center: () -> Center) {
        self.value = value
        self.color = color
        self.size = size
        self.warn = warn
        self.marker = marker
        self.center = center()
    }

    var body: some View {
        let v = CGFloat(min(1, max(0, value)))
        TimelineView(.animation(minimumInterval: 1.0 / 30)) { ctx in
            let t = ctx.date.timeIntervalSinceReferenceDate
            let since = ctx.date.timeIntervalSince(sloshAt)
            let slosh = CGFloat(exp(-max(0, since) * 2.6))
            let amp: CGFloat = (v > 0.02 && v < 0.99 ? 0.022 : 0.008) + 0.07 * slosh
            let low = warn && v < 0.25
            let pulse = CGFloat(0.5 + 0.5 * sin(t * (low ? 7 : 2.5)))
            let full = v >= 0.999
            let glowBase: Double = low ? 0.6 * Double(pulse) : 0.25
            let glowOpacity: Double = full ? 0.45 + 0.35 * Double(pulse) : glowBase
            let glowColor: Color = low ? .red : color
            let glowRadius: CGFloat = size * (full ? 0.22 : 0.14)
            ZStack {
                // Native glass shell + dark cavity so the liquid reads on any background.
                LGSurface(shape: Circle())
                Circle().fill(Color.black.opacity(0.28)).padding(size * 0.05)
                ZStack {
                    // Inner glow from the liquid.
                    RadialGradient(colors: [color.opacity(0.55 * Double(v) + 0.1), .clear],
                                   center: .bottom, startRadius: 0, endRadius: size * 0.75)
                    // Back wave (lighter, out of phase) for depth.
                    LiquidWave(level: v, phase: CGFloat(t * 2.1 + 1.7), amplitude: amp * 0.8, frequency: 1.1)
                        .fill(color.opacity(0.45))
                    // Front wave: bright at the surface, deep at the bottom.
                    LiquidWave(level: v, phase: CGFloat(t * 3.1), amplitude: amp)
                        .fill(LinearGradient(colors: [color.opacity(0.8), color, color.opacity(0.95)], startPoint: .top, endPoint: .bottom))
                    LiquidWave(level: v, phase: CGFloat(t * 3.1), amplitude: amp)
                        .fill(LinearGradient(colors: [.clear, .black.opacity(0.35)], startPoint: .top, endPoint: .bottom))
                    LiquidSurface(level: v, phase: CGFloat(t * 3.1), amplitude: amp)
                        .stroke(Color.white.opacity(0.7), lineWidth: max(1, size * 0.025))
                    // Rising bubbles.
                    if v > 0.08 {
                        ForEach(0..<5, id: \.self) { i in
                            let period = 1.8 + Double(i) * 0.37
                            let k = CGFloat((t / period + Double(i) * 0.29).truncatingRemainder(dividingBy: 1))
                            let lane: CGFloat = CGFloat((Double(i) * 0.618).truncatingRemainder(dividingBy: 1))
                            let x: CGFloat = size * (0.22 + 0.56 * lane)
                            let rise: CGFloat = k * (size * v * 0.85)
                            let y: CGFloat = size - size * 0.08 - rise
                            let sway: CGFloat = sin(CGFloat(t) * 3 + CGFloat(i)) * size * 0.02
                            let bubble: CGFloat = size * (0.04 + 0.025 * CGFloat(i % 3))
                            Circle()
                                .stroke(Color.white.opacity(0.6 * Double(1 - k)), lineWidth: 0.8)
                                .background(Circle().fill(Color.white.opacity(0.18 * Double(1 - k))))
                                .frame(width: bubble, height: bubble)
                                .position(x: x + sway, y: y)
                        }
                    }
                }
                .frame(width: size, height: size)
                .clipShape(Circle().inset(by: size * 0.055))
                if let marker {
                    let my: CGFloat = size - size * 0.055 - (size * 0.89) * CGFloat(marker)
                    Rectangle().fill(Color.white.opacity(0.9)).frame(width: size * 0.62, height: 1.5)
                        .position(x: size / 2, y: my)
                }
                // Glass: big soft top highlight, a sharp secondary glint, bottom rim reflection, rim.
                Ellipse().fill(LinearGradient(colors: [.white.opacity(0.75), .white.opacity(0)], startPoint: .top, endPoint: .bottom))
                    .frame(width: size * 0.6, height: size * 0.34)
                    .offset(y: -size * 0.25)
                Circle().fill(Color.white.opacity(0.9)).frame(width: size * 0.07, height: size * 0.07)
                    .offset(x: -size * 0.22, y: -size * 0.2)
                Circle().trim(from: 0.15, to: 0.35)
                    .stroke(Color.white.opacity(0.35), style: StrokeStyle(lineWidth: max(1, size * 0.03), lineCap: .round))
                    .padding(size * 0.08)
                Circle().stroke(Color.white.opacity(0.5), lineWidth: max(0.8, size * 0.03))
                if low {
                    Circle().stroke(Color.red.opacity(0.5 + 0.5 * Double(pulse)), lineWidth: max(1.5, size * 0.05)).padding(-size * 0.04)
                }
                center
            }
            .frame(width: size, height: size)
            .shadow(color: glowColor.opacity(glowOpacity), radius: glowRadius)
        }
        .frame(width: size, height: size)
        .onChange(of: value) { _ in sloshAt = Date() }
    }
}

extension LGSphereGauge where Center == EmptyView {
    init(value: Double, color: Color, size: CGFloat, warn: Bool = false, marker: Double? = nil) {
        self.init(value: value, color: color, size: size, warn: warn, marker: marker) { EmptyView() }
    }
}

/// Annulus sector (a ring from 12 o'clock, clockwise, covering `progress` of the circle).
struct LGRingShape: Shape {
    var progress: Double
    var thickness: CGFloat
    var animatableData: Double {
        get { progress }
        set { progress = newValue }
    }

    func path(in r: CGRect) -> Path {
        let p = min(0.9999, max(0, progress))
        let c = CGPoint(x: r.midX, y: r.midY)
        let outer = min(r.width, r.height) / 2
        let inner = max(0, outer - thickness)
        let start = Angle.degrees(-90)
        let end = Angle.degrees(-90 + 360 * p)
        var path = Path()
        guard p > 0.0005 else { return path }
        path.addArc(center: c, radius: outer, startAngle: start, endAngle: end, clockwise: false)
        path.addArc(center: c, radius: inner, startAngle: end, endAngle: start, clockwise: true)
        path.closeSubpath()
        return path
    }
}

/// Circular gauge on native Liquid Glass: clear glass ring track + white arc, Control Center style (bench HP, cooldowns).
/// (`color` is kept for call sites; colour-carrying gauges use `LGSphereGauge` instead.)
struct LGRing<Center: View>: View {
    let value: Double
    let color: Color
    var size: CGFloat
    var thickness: CGFloat
    @ViewBuilder var center: Center

    var body: some View {
        ZStack {
            LGContainer {
                ZStack {
                    LGSurface(shape: LGRingShape(progress: 1, thickness: thickness))
                    LGRingShape(progress: value, thickness: thickness).fill(Color.white.opacity(0.93))
                        .shadow(color: .white.opacity(0.3), radius: 2)
                }
            }
            center
        }
        .frame(width: size, height: size)
        .animation(.easeOut(duration: 0.22), value: value)
    }
}

extension LGRing where Center == EmptyView {
    init(value: Double, color: Color, size: CGFloat, thickness: CGFloat) {
        self.init(value: value, color: color, size: size, thickness: thickness) { EmptyView() }
    }
}

/// Rising Rush orb ("dragon ball"): clear glass when empty; a glossy gold sphere with a star when charged.
struct LGOrb: View {
    let lit: Bool
    var size: CGFloat = 15
    var body: some View {
        ZStack {
            if lit {
                LGSphere(color: Color(red: 1, green: 0.62, blue: 0.12), size: size)
                Image(systemName: "star.fill").font(.system(size: size * 0.4, weight: .black))
                    .foregroundStyle(Color(red: 0.8, green: 0.12, blue: 0.08))
                    .offset(y: size * 0.05)
            } else {
                LGSurface(shape: Circle())
            }
        }
        .frame(width: size, height: size)
        .animation(.spring(response: 0.3, dampingFraction: 0.6), value: lit)
    }
}
