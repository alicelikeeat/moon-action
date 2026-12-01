import SwiftUI

/// Card-sphere effects on Liquid Glass: an idle orbit of star sparks around playable cards, and the "star shatter"
/// when a card is used — a white flash, a shock ring, the glass sphere breaking into tinted glass shards and stars that
/// fly out, spin, fall and fade.

/// Irregular glass shard (a seeded quad / triangle).
struct ShardShape: Shape {
    let seed: Int
    func path(in r: CGRect) -> Path {
        func h(_ i: Int) -> CGFloat {
            var x = UInt64(bitPattern: Int64(seed &* 7919 &+ i &* 104_729))
            x ^= x >> 33; x &*= 0xff51afd7ed558ccd; x ^= x >> 33
            return CGFloat(x % 1000) / 1000
        }
        var p = Path()
        let corners = 3 + seed % 2
        for i in 0..<corners {
            let a = (CGFloat(i) / CGFloat(corners)) * 2 * .pi + h(i) * 0.9
            let rad = 0.55 + 0.45 * h(i + 10)
            let pt = CGPoint(x: r.midX + cos(a) * r.width / 2 * rad, y: r.midY + sin(a) * r.height / 2 * rad)
            if i == 0 { p.move(to: pt) } else { p.addLine(to: pt) }
        }
        p.closeSubpath()
        return p
    }
}

/// N-pointed star.
struct StarShape: Shape {
    var points = 4
    var inner: CGFloat = 0.38
    func path(in r: CGRect) -> Path {
        var p = Path()
        let c = CGPoint(x: r.midX, y: r.midY)
        let R = min(r.width, r.height) / 2
        for i in 0..<(points * 2) {
            let a = CGFloat(i) * .pi / CGFloat(points) - .pi / 2
            let rr = i % 2 == 0 ? R : R * inner
            let pt = CGPoint(x: c.x + cos(a) * rr, y: c.y + sin(a) * rr)
            if i == 0 { p.move(to: pt) } else { p.addLine(to: pt) }
        }
        p.closeSubpath()
        return p
    }
}

/// The used-card burst. Lives ~0.9 s from `start`.
struct StarShatter: View {
    let color: Color
    let start: Date
    let size: CGFloat
    static let life: Double = 0.9
    private static let shards = 12
    private static let stars = 8

    var body: some View {
        TimelineView(.animation) { tl in
            let t = tl.date.timeIntervalSince(start)
            let u = CGFloat(min(1, max(0, t / Self.life)))
            let out = 1 - (1 - u) * (1 - u)                     // ease-out travel
            ZStack {
                // 1. White core flash.
                Circle().fill(.white)
                    .frame(width: size, height: size)
                    .scaleEffect(0.6 + 1.0 * min(1, u * 4))
                    .opacity(Double(max(0, 1 - u * 4)))
                    .blur(radius: 4)
                // 2. Shock rings (colour, then white).
                Circle().stroke(color, lineWidth: 3)
                    .frame(width: size, height: size)
                    .scaleEffect(1 + 1.4 * out)
                    .opacity(Double(max(0, 1 - u * 1.6)))
                Circle().stroke(.white.opacity(0.8), lineWidth: 1.5)
                    .frame(width: size, height: size)
                    .scaleEffect(1 + 0.9 * out)
                    .opacity(Double(max(0, 1 - u * 2.2)))
                // 3. Glass shards of the broken sphere.
                ForEach(0..<Self.shards, id: \.self) { i in
                    let a = Double(i) / Double(Self.shards) * 2 * .pi + Double(i % 3) * 0.35
                    let dist = (18 + CGFloat(i % 4) * 14) * out + size * 0.25
                    let s = size * (0.2 + CGFloat(i % 3) * 0.07)
                    LGSurface(shape: ShardShape(seed: i), tint: color, strong: i % 2 == 0)
                        .frame(width: s, height: s)
                        .overlay(ShardShape(seed: i).stroke(.white.opacity(0.75), lineWidth: 0.8))
                        .rotationEffect(.radians(a + Double(u) * (i % 2 == 0 ? 5 : -4)))
                        .offset(x: cos(a) * dist, y: sin(a) * dist + 46 * u * u)
                        .scaleEffect(1 - 0.55 * u)
                        .opacity(Double(1 - u))
                }
                // 4. Stars thrown out and twinkling.
                ForEach(0..<Self.stars, id: \.self) { i in
                    let a = (Double(i) + 0.5) / Double(Self.stars) * 2 * .pi
                    let dist = (size * 0.35 + 52 * out) * (i % 2 == 0 ? 1 : 0.75)
                    let tw = 0.6 + 0.4 * sin(Double(t) * 40 + Double(i))
                    StarShape(points: 4, inner: 0.3).fill(.white)
                        .frame(width: 10, height: 10)
                        .shadow(color: color, radius: 4)
                        .rotationEffect(.radians(Double(u) * 3))
                        .offset(x: cos(a) * dist, y: sin(a) * dist + 30 * u * u)
                        .scaleEffect(1.2 - 0.8 * u)
                        .opacity(Double(1 - u) * tw)
                }
            }
            .frame(width: size, height: size)
        }
        .allowsHitTesting(false)
    }
}

/// Idle sparkle for a playable card: a slow orbit of small stars plus a breathing coloured glow.
struct CardOrbit: View {
    let color: Color
    let size: CGFloat
    var strong = false

    var body: some View {
        TimelineView(.animation(minimumInterval: 1.0 / 30)) { tl in
            let t = tl.date.timeIntervalSinceReferenceDate
            let breathe = 0.5 + 0.5 * sin(t * 3)
            ZStack {
                Circle().fill(color.opacity(0.35 + 0.25 * breathe))
                    .frame(width: size * 1.05, height: size * 1.05)
                    .blur(radius: 9)
                ForEach(0..<(strong ? 4 : 3), id: \.self) { i in
                    let a = t * 1.6 + Double(i) * 2 * .pi / Double(strong ? 4 : 3)
                    StarShape(points: 4, inner: 0.32).fill(.white)
                        .frame(width: 7, height: 7)
                        .shadow(color: color, radius: 3)
                        .offset(x: cos(a) * size * 0.56, y: sin(a) * size * 0.56 * 0.45)
                        .opacity(0.55 + 0.45 * sin(t * 6 + Double(i)))
                }
            }
        }
        .allowsHitTesting(false)
    }
}
