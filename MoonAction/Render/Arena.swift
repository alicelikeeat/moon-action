import SceneKit
import UIKit
import simd

/// Procedural 3D battle stages. Every stage has a painted sky (gradient, noise clouds lit from the sun / moon side,
/// stars and a milky way at night), depth fog tinted to the horizon, a noise-detailed ground with large-scale tint
/// variation (no visible tiling), stage-specific props and weather, and its own lighting.
@MainActor
final class Arena {
    enum Kind { case wasteland, canyon, shore, ruins, volcano, snow, city, skyTemple }
    enum Celestial { case moon, sun, none }

    struct Theme {
        let kind: Kind
        let nameZH: String, nameEN: String
        let skyTop: UInt32, skyMid: UInt32, horizon: UInt32
        let ground: UInt32, rock: UInt32, mesa: UInt32
        let key: UInt32, keyIntensity: CGFloat, ambient: UInt32, ambientIntensity: CGFloat
        let celestial: Celestial, body: UInt32
        /// Sun / moon direction: azimuth (radians, around Y) and elevation above the horizon (radians).
        let azimuth: Float, elevation: Float
        let stars: Bool
        let clouds: Float                 // 0…1 cloud cover
        let cloud: UInt32
        let fogStart: CGFloat, fogEnd: CGFloat
    }

    nonisolated static let themes: [Theme] = [
        Theme(kind: .wasteland, nameZH: "月夜荒原", nameEN: "Moonlit Wastes",
              skyTop: 0x060A22, skyMid: 0x1A1A4A, horizon: 0x5A4A9A, ground: 0x4A4560, rock: 0x3A3550, mesa: 0x2E2A48,
              key: 0xDCE3FF, keyIntensity: 1050, ambient: 0x58608F, ambientIntensity: 520, celestial: .moon, body: 0xF4F1DE,
              azimuth: 2.6, elevation: 0.6, stars: true, clouds: 0.35, cloud: 0x7A6AB0, fogStart: 22, fogEnd: 150),
        Theme(kind: .canyon, nameZH: "落日峡谷", nameEN: "Sunset Canyon",
              skyTop: 0x2A1640, skyMid: 0x9A4A5A, horizon: 0xF08A4A, ground: 0x8A5A40, rock: 0x6A4034, mesa: 0x7A4430,
              key: 0xFFC890, keyIntensity: 1250, ambient: 0x8A5A70, ambientIntensity: 480, celestial: .sun, body: 0xFFD9A0,
              azimuth: 2.4, elevation: 0.12, stars: false, clouds: 0.55, cloud: 0xF0A080, fogStart: 20, fogEnd: 140),
        Theme(kind: .shore, nameZH: "晶石湖岸", nameEN: "Crystal Shore",
              skyTop: 0x03162E, skyMid: 0x0C3A5A, horizon: 0x3FA3B5, ground: 0x4B6A6A, rock: 0x355252, mesa: 0x264248,
              key: 0xE0FFF8, keyIntensity: 1000, ambient: 0x4A7A88, ambientIntensity: 560, celestial: .moon, body: 0xE5FBFF,
              azimuth: -2.2, elevation: 0.5, stars: true, clouds: 0.25, cloud: 0x5AA0B0, fogStart: 16, fogEnd: 120),
        Theme(kind: .ruins, nameZH: "古代遗迹", nameEN: "Ancient Ruins",
              skyTop: 0x101018, skyMid: 0x30303E, horizon: 0x7A7A92, ground: 0x5A5A62, rock: 0x48484F, mesa: 0x3A3A42,
              key: 0xF0F0FF, keyIntensity: 950, ambient: 0x606075, ambientIntensity: 560, celestial: .moon, body: 0xE8E8FF,
              azimuth: 2.9, elevation: 0.45, stars: true, clouds: 0.6, cloud: 0x8A8AA0, fogStart: 12, fogEnd: 110),
        Theme(kind: .volcano, nameZH: "熔岩火山", nameEN: "Volcano",
              skyTop: 0x0C0505, skyMid: 0x3A1410, horizon: 0xC0401A, ground: 0x2A2424, rock: 0x1E1A1A, mesa: 0x241C1C,
              key: 0xFF9A60, keyIntensity: 900, ambient: 0x6A2A20, ambientIntensity: 560, celestial: .none, body: 0xFF8040,
              azimuth: 2.8, elevation: 0.2, stars: false, clouds: 0.75, cloud: 0x5A2018, fogStart: 14, fogEnd: 120),
        Theme(kind: .snow, nameZH: "雪原山峰", nameEN: "Snowfield",
              skyTop: 0x5A86C0, skyMid: 0x9CC0E0, horizon: 0xE4EEF6, ground: 0xE8EEF4, rock: 0x6A7A8A, mesa: 0x8A9AAE,
              key: 0xFFF6E8, keyIntensity: 1150, ambient: 0x9AB0D0, ambientIntensity: 600, celestial: .sun, body: 0xFFF8E0,
              azimuth: 2.2, elevation: 0.3, stars: false, clouds: 0.45, cloud: 0xF4F8FC, fogStart: 10, fogEnd: 95),
        Theme(kind: .city, nameZH: "雨夜废都", nameEN: "Rainy Neon City",
              skyTop: 0x05060E, skyMid: 0x141830, horizon: 0x3A3060, ground: 0x2A2C34, rock: 0x30323A, mesa: 0x1A1C26,
              key: 0xB0C0FF, keyIntensity: 800, ambient: 0x3A3A66, ambientIntensity: 600, celestial: .none, body: 0xFFFFFF,
              azimuth: 0, elevation: 0.3, stars: false, clouds: 0.9, cloud: 0x2A2440, fogStart: 10, fogEnd: 105),
        Theme(kind: .skyTemple, nameZH: "云海神殿", nameEN: "Sky Temple",
              skyTop: 0x2A5AA8, skyMid: 0x7AA6E0, horizon: 0xFFD6A8, ground: 0xE6DED0, rock: 0xD0C6B4, mesa: 0x8A9A6A,
              key: 0xFFE8C8, keyIntensity: 1200, ambient: 0x9AA8D0, ambientIntensity: 560, celestial: .sun, body: 0xFFF0D0,
              azimuth: 2.5, elevation: 0.16, stars: false, clouds: 0.3, cloud: 0xFFE8E0, fogStart: 30, fogEnd: 220),
    ]

    let scene = SCNScene()
    let world = SCNNode()
    let camera = SCNNode()
    let theme: Theme

    init(theme index: Int) {
        theme = Arena.themes[abs(index) % Arena.themes.count]
        scene.rootNode.addChildNode(world)
        buildSky()
        buildLights()
        buildGround()
        buildScenery()
        buildWeather()

        let cam = SCNCamera()
        cam.fieldOfView = 58
        cam.zNear = 0.1
        cam.zFar = 400
        cam.wantsHDR = true
        cam.wantsExposureAdaptation = false
        cam.exposureOffset = 0
        cam.bloomIntensity = 1.1
        cam.bloomThreshold = 0.85
        cam.bloomBlurRadius = 14
        cam.vignettingIntensity = 0.45
        cam.vignettingPower = 0.8
        cam.saturation = 1.08
        cam.contrast = 0.06
        camera.camera = cam
        camera.simdPosition = SIMD3(0, 2.2, -6)
        scene.rootNode.addChildNode(camera)
    }

    // MARK: - Colour helpers

    nonisolated private static func rgb(_ hex: UInt32) -> SIMD3<Float> {
        SIMD3(Float((hex >> 16) & 0xFF) / 255, Float((hex >> 8) & 0xFF) / 255, Float(hex & 0xFF) / 255)
    }

    nonisolated private static func mix(_ a: SIMD3<Float>, _ b: SIMD3<Float>, _ t: Float) -> SIMD3<Float> {
        let k: Float = max(0, min(1, t))
        return a + (b - a) * k
    }

    /// Opaque RGB image from a per-pixel colour function.
    nonisolated private static func rgbImage(width: Int, height: Int, _ f: (Int, Int) -> SIMD3<Float>) -> UIImage {
        var px = [UInt8](repeating: 255, count: width * height * 4)
        for y in 0..<height {
            for x in 0..<width {
                let c: SIMD3<Float> = f(x, y)
                let i = (y * width + x) * 4
                px[i] = UInt8(max(0, min(1, c.x)) * 255)
                px[i + 1] = UInt8(max(0, min(1, c.y)) * 255)
                px[i + 2] = UInt8(max(0, min(1, c.z)) * 255)
            }
        }
        let ctx = CGContext(data: &px, width: width, height: height, bitsPerComponent: 8, bytesPerRow: width * 4,
                            space: CGColorSpaceCreateDeviceRGB(), bitmapInfo: CGImageAlphaInfo.noneSkipLast.rawValue)!
        return UIImage(cgImage: ctx.makeImage()!)
    }

    /// Weather / ambient particle systems of live arenas with their base birth rates (scaled by `PerfGovernor`).
    private final class WeatherRef {
        weak var node: SCNNode?
        let system: SCNParticleSystem
        let base: CGFloat
        init(node: SCNNode, system: SCNParticleSystem, base: CGFloat) { self.node = node; self.system = system; self.base = base }
    }
    private static var weather: [WeatherRef] = []
    private static var weatherScale: CGFloat = 1

    static func applyWeatherScale(_ k: CGFloat) {
        weatherScale = k
        weather.removeAll { $0.node == nil }
        for w in weather { w.system.birthRate = w.base * k }
    }

    private static func registerWeather(_ ps: SCNParticleSystem, on node: SCNNode) {
        weather.removeAll { $0.node == nil }
        weather.append(WeatherRef(node: node, system: ps, base: ps.birthRate))
        ps.birthRate *= weatherScale
    }

    /// Generate every stage's sky and ground textures on a background thread (call at launch), so building an
    /// arena never stalls the main thread.
    static func prewarm() {
        let all = Arena.themes
        Task.detached(priority: .utility) {
            for (i, t) in all.enumerated() {
                let sky = Arena.skyImage(t)
                let ground = Arena.groundTextures(t)
                await MainActor.run {
                    if Arena.skyCache[i] == nil { Arena.skyCache[i] = sky }
                    if Arena.groundCache[i] == nil { Arena.groundCache[i] = ground }
                }
            }
        }
    }

    private static var skyCache: [Int: UIImage] = [:]
    private static var groundCache: [Int: (UIImage, UIImage?)] = [:]
    private var index: Int { Arena.themes.firstIndex { $0.nameEN == theme.nameEN } ?? 0 }

    // MARK: - Sky

    /// Equirectangular sky: gradient, noise clouds lit toward the sun / moon, sun glow, stars and a milky way.
    nonisolated private static func skyImage(_ t: Theme) -> UIImage {
        let w = 512, h = 256
        let top = rgb(t.skyTop), mid = rgb(t.skyMid), hor = rgb(t.horizon), cloudC = rgb(t.cloud), body = rgb(t.body)
        let sunU: Float = (t.azimuth / (2 * .pi)).truncatingRemainder(dividingBy: 1)
        let sunV: Float = 0.5 - t.elevation / .pi
        return rgbImage(width: w, height: h) { x, y in
            let u: Float = Float(x) / Float(w)
            let v: Float = Float(y) / Float(h)
            if v >= 0.5 {
                // Below the horizon (hidden by terrain / fog): darkened horizon colour.
                return mix(hor, hor * 0.45, (v - 0.5) * 4)
            }
            let e: Float = (0.5 - v) * 2                                   // 0 horizon … 1 zenith
            var c: SIMD3<Float> = e < 0.35 ? mix(hor, mid, e / 0.35) : mix(mid, top, (e - 0.35) / 0.65)
            // Glow toward the sun / moon.
            var du: Float = abs(u - (sunU < 0 ? sunU + 1 : sunU))
            du = min(du, 1 - du)
            let dv: Float = v - sunV
            let d: Float = (du * du * 4 + dv * dv * 4).squareRoot()
            if t.celestial != .none {
                let isSun: Bool = t.celestial == .sun
                let falloff: Float = isSun ? 5 : 9
                let amp: Float = isSun ? 0.9 : 0.35
                let glow: Float = exp(-d * falloff) * amp
                c = c + body * glow
                if isSun && d < 0.035 { c = SIMD3<Float>(1, 1, 0.96) }
            }
            // Stars + milky way (night skies), fading toward the horizon.
            if t.stars {
                let sx = Int(u * 900), sy = Int(v * 450)
                let r: Float = FXTex.hash(sx, sy, 5)
                let bandX: Float = (v - 0.18 - u * 0.12) * 9
                let bandShape: Float = exp(-(bandX * bandX))
                let band: Float = bandShape * FXTex.fbm(u * 18, v * 18, 77)
                var star: Float = r > 0.9965 ? (r - 0.9965) * 220 : 0
                star += band * 0.22
                c = c + SIMD3(repeating: star * min(1, e * 2.5))
            }
            // Clouds: stretched fBm in the lower sky, lit from the sun side, darker underneath.
            if t.clouds > 0 && e < 0.55 {
                let n: Float = FXTex.fbm(u * 10, v * 26, 31, octaves: 5)
                let cover: Float = FXTex.smooth(1 - t.clouds * 0.75, 1.05 - t.clouds * 0.55, n)
                let fadeTop: Float = 1 - FXTex.smooth(0.25, 0.55, e)
                let a: Float = cover * fadeTop * 0.9
                let lit: Float = 0.55 + 0.45 * exp(-du * 3)
                let shade: Float = 0.7 + 0.3 * FXTex.fbm(u * 22, v * 50, 37)
                let cc: SIMD3<Float> = cloudC * (lit * shade)
                c = mix(c, cc, a)
            }
            return c
        }
    }

    private func buildSky() {
        let img = Arena.skyCache[index] ?? Arena.skyImage(theme)
        Arena.skyCache[index] = img
        scene.background.contents = img
        scene.lightingEnvironment.contents = img
        scene.lightingEnvironment.intensity = 1.2
        // Depth fog in the horizon colour: distant props fade into the sky (aerial perspective).
        scene.fogColor = UIColor(hex: theme.horizon).darker(0.2)
        scene.fogStartDistance = theme.fogStart
        scene.fogEndDistance = theme.fogEnd
        scene.fogDensityExponent = 1.4

        if theme.celestial == .moon {
            let moon = SCNNode(geometry: SCNSphere(radius: 7))
            let mm = SCNMaterial()
            mm.diffuse.contents = moonTexture()
            mm.emission.contents = moonTexture()
            mm.emission.intensity = 1.4
            mm.lightingModel = .constant
            moon.geometry?.materials = [mm]
            moon.simdPosition = Arena.skyPoint(azimuth: theme.azimuth, elevation: theme.elevation, distance: 150)
            moon.simdEulerAngles = SIMD3(0.2, 1.1, 0)
            world.addChildNode(moon)
            let halo = Toon.glowSprite(UIColor(hex: theme.body), size: 60)
            halo.opacity = 0.45
            halo.simdPosition = moon.simdPosition
            world.addChildNode(halo)
        }
    }

    private static func skyPoint(azimuth: Float, elevation: Float, distance: Float) -> SIMD3<Float> {
        SIMD3(sin(azimuth) * cos(elevation), sin(elevation), cos(azimuth) * cos(elevation)) * distance
    }

    /// Moon surface: maria and craters from noise.
    private func moonTexture() -> UIImage {
        let base = Arena.rgb(theme.body)
        return Arena.rgbImage(width: 256, height: 128) { x, y in
            let u: Float = Float(x) / 256, v: Float = Float(y) / 128
            let n: Float = FXTex.fbm(u * 6, v * 6, 91, octaves: 5)
            let maria: Float = FXTex.smooth(0.45, 0.6, n) * 0.3
            let crater: Float = FXTex.hash(Int(u * 60), Int(v * 30), 93) > 0.93 ? 0.12 : 0
            return base * (1 - maria - crater)
        }
    }

    // MARK: - Lights

    private func buildLights() {
        let key = SCNNode()
        key.light = SCNLight()
        key.light?.type = .directional
        key.light?.color = UIColor(hex: theme.key)
        key.light?.intensity = theme.keyIntensity
        key.simdEulerAngles = SIMD3(-0.9, 0.6, 0)
        scene.rootNode.addChildNode(key)

        let rim = SCNNode()
        rim.light = SCNLight()
        rim.light?.type = .directional
        rim.light?.color = UIColor(hex: theme.horizon).lighter(0.3)
        rim.light?.intensity = theme.kind == .volcano ? 650 : 380
        rim.simdEulerAngles = SIMD3(-0.4, .pi + 0.5, 0)
        scene.rootNode.addChildNode(rim)

        let amb = SCNNode()
        amb.light = SCNLight()
        amb.light?.type = .ambient
        amb.light?.color = UIColor(hex: theme.ambient)
        amb.light?.intensity = theme.ambientIntensity
        scene.rootNode.addChildNode(amb)
    }

    // MARK: - Ground

    /// Detail texture (tiled) + optional emission mask (lava cracks, puddle reflections).
    nonisolated private static func groundTextures(_ t: Theme) -> (UIImage, UIImage?) {
        let base = rgb(t.ground)
        let n = 256
        let diffuse = rgbImage(width: n, height: n) { x, y in
            let u: Float = Float(x) / Float(n), v: Float = Float(y) / Float(n)
            let big: Float = FXTex.fbm(u * 4, v * 4, 11)
            let fine: Float = FXTex.fbm(u * 22, v * 22, 13)
            var c: SIMD3<Float> = base * (0.78 + 0.35 * big + 0.12 * (fine - 0.5))
            // Cracks: thin dark lines where a ridged noise crosses its midpoint.
            let ridge: Float = abs(FXTex.fbm(u * 6, v * 6, 17) - 0.5)
            switch t.kind {
            case .snow:
                let snowBlue = SIMD3<Float>(0.72, 0.8, 0.92)
                let drift: Float = FXTex.smooth(0.55, 0.75, big) * 0.6
                c = mix(c, snowBlue, drift)                                // blue wind-blown shading
            case .city:
                // Wet asphalt: dark, with darker puddle patches and faded lane markings.
                let puddle: Float = FXTex.smooth(0.55, 0.62, big)
                c = c * (1 - puddle * 0.35)
                if (y % 128) < 3 && (x % 32) < 18 {
                    let paint = SIMD3<Float>(0.75, 0.72, 0.55)
                    c = mix(c, paint, 0.45)
                }
            case .ruins, .skyTemple:
                // Flagstones / marble tiles with mortar lines and veins.
                let tile = 64
                if x % tile < 2 || y % tile < 2 { c = c * 0.7 }
                if t.kind == .skyTemple {
                    let vein: Float = FXTex.smooth(0.48, 0.5, FXTex.fbm(u * 9, v * 3, 19))
                    c = mix(c, c * 0.85, vein * 0.5)
                }
            default:
                break
            }
            if ridge < 0.018 && t.kind != .skyTemple && t.kind != .city { c = c * 0.55 }
            // Pebbles / grit.
            if FXTex.hash(x, y, 23) > 0.985 { c = c * 0.8 }
            return c
        }
        var emission: UIImage?
        if t.kind == .volcano {
            emission = rgbImage(width: n, height: n) { x, y in
                let u: Float = Float(x) / Float(n), v: Float = Float(y) / Float(n)
                let ridge: Float = abs(FXTex.fbm(u * 5, v * 5, 17) - 0.5)
                let glow: Float = 1 - FXTex.smooth(0.0, 0.03, ridge)
                let pulse: Float = 0.6 + 0.4 * FXTex.fbm(u * 3, v * 3, 29)
                let lava = SIMD3<Float>(1.0, 0.35, 0.08)
                return lava * (glow * pulse)
            }
        } else if t.kind == .city {
            // Puddles reflecting neon: soft coloured streaks in the darkest patches.
            emission = rgbImage(width: n, height: n) { x, y in
                let u: Float = Float(x) / Float(n), v: Float = Float(y) / Float(n)
                let big: Float = FXTex.fbm(u * 4, v * 4, 11)
                let wet: Float = FXTex.smooth(0.58, 0.66, big)
                let hue: Float = FXTex.fbm(u * 2, v * 8, 47)
                let pink = SIMD3<Float>(0.9, 0.2, 0.7)
                let cyan = SIMD3<Float>(0.2, 0.7, 1.0)
                let col: SIMD3<Float> = mix(pink, cyan, hue)
                return col * (wet * 0.35)
            }
        }
        return (diffuse, emission)
    }

    private func buildGround() {
        let tex = Arena.groundCache[index] ?? Arena.groundTextures(theme)
        Arena.groundCache[index] = tex
        let radius: CGFloat = theme.kind == .skyTemple ? 22 : 160
        let disc = SCNCylinder(radius: radius, height: theme.kind == .skyTemple ? 1.2 : 0.2)
        let m = Toon.material(.white, rim: false)
        m.diffuse.contents = tex.0
        m.diffuse.wrapS = .repeat
        m.diffuse.wrapT = .repeat
        let reps: Float = theme.kind == .skyTemple ? 5 : 40
        m.diffuse.contentsTransform = SCNMatrix4MakeScale(reps, reps, 1)
        m.diffuse.magnificationFilter = .linear
        m.diffuse.minificationFilter = .linear
        m.diffuse.mipFilter = .linear
        m.diffuse.maxAnisotropy = 8
        if let e = tex.1 {
            m.emission.contents = e
            m.emission.wrapS = .repeat
            m.emission.wrapT = .repeat
            m.emission.contentsTransform = SCNMatrix4MakeScale(reps, reps, 1)
            m.emission.intensity = theme.kind == .volcano ? 1.6 : 1
        }
        // Large-scale tint variation (a second, much lower-frequency layer) so the detail tiling never shows.
        m.multiply.contents = Arena.macroTint
        m.multiply.wrapS = .repeat
        m.multiply.wrapT = .repeat
        m.multiply.contentsTransform = SCNMatrix4MakeScale(3, 3, 1)
        disc.materials = [m]
        let g = SCNNode(geometry: disc)
        g.simdPosition = SIMD3(0, theme.kind == .skyTemple ? -0.6 : -0.1, 0)
        world.addChildNode(g)

        // Arena ring marking (subtle)
        let ring = SCNNode(geometry: SCNTorus(ringRadius: 13, pipeRadius: 0.05))
        ring.geometry?.materials = [Toon.energy(UIColor(hex: theme.horizon).lighter(0.4), alpha: 0.25)]
        ring.simdPosition = SIMD3(0, 0.02, 0)
        world.addChildNode(ring)
    }

    private static let macroTint: UIImage = Arena.rgbImage(width: 128, height: 128) { x, y in
        let u: Float = Float(x) / 128, v: Float = Float(y) / 128
        let n: Float = FXTex.fbm(u * 3, v * 3, 53)
        return SIMD3(repeating: 0.82 + 0.3 * n)
    }

    // MARK: - Scenery

    private func addFlattened(_ group: SCNNode) {
        // (Merging with flattenedClone() broke the inverted-hull outlines — black shapes — so props stay separate.)
        world.addChildNode(group)
    }

    private func ring(count: Int, rMin: Float, rMax: Float, _ make: (Float, Float) -> SCNNode?) -> SCNNode {
        let g = SCNNode()
        for _ in 0..<count {
            let a = Float.random(in: 0..<(2 * .pi))
            let r = Float.random(in: rMin...rMax)
            if let n = make(a, r) {
                n.simdPosition += SIMD3(cos(a) * r, 0, sin(a) * r)
                g.addChildNode(n)
            }
        }
        return g
    }

    private func rocks(count: Int, rMin: Float, rMax: Float, size: ClosedRange<CGFloat>, color: UIColor) -> SCNNode {
        ring(count: count, rMin: rMin, rMax: rMax) { _, _ in
            let s = CGFloat.random(in: size)
            let geo: SCNGeometry = chance(0.5)
                ? SCNBox(width: s, height: s * CGFloat.random(in: 0.5...1.2), length: s, chamferRadius: s * 0.25)
                : SCNPyramid(width: s * 1.4, height: s * CGFloat.random(in: 0.8...1.8), length: s * 1.2)
            let n = Toon.part(geo, color.lighter(CGFloat.random(in: 0...0.15)), outline: 0.03, rim: false)
            n.simdEulerAngles = SIMD3(Float.random(in: -0.25...0.25), Float.random(in: 0...6), Float.random(in: -0.25...0.25))
            return n
        }
    }

    private func buildScenery() {
        let rock = UIColor(hex: theme.rock)
        let mesa = UIColor(hex: theme.mesa)
        switch theme.kind {
        case .wasteland, .canyon:
            addFlattened(rocks(count: 70, rMin: 15, rMax: 60, size: 0.4...2.2, color: rock))
            let tall: ClosedRange<CGFloat> = theme.kind == .canyon ? 14...42 : 8...30
            addFlattened(ring(count: 30, rMin: 70, rMax: 130) { _, _ in
                let h = CGFloat.random(in: tall), w = CGFloat.random(in: 6...16)
                let geo: SCNGeometry = chance(0.65) ? SCNCylinder(radius: w, height: h) : SCNCone(topRadius: w * 0.35, bottomRadius: w, height: h)
                let n = Toon.part(geo, mesa.lighter(CGFloat.random(in: 0...0.1)), outline: 0.2, rim: false)
                n.simdPosition = SIMD3(0, Float(h) / 2 - 0.5, 0)
                // Layered strata cap.
                let cap = Toon.part(SCNCylinder(radius: w * 1.06, height: 1.1), mesa.lighter(0.15), outline: 0.1, rim: false)
                cap.simdPosition = SIMD3(0, Float(h) / 2 - 0.2, 0)
                n.addChildNode(cap)
                return n
            })
        case .shore:
            addFlattened(rocks(count: 40, rMin: 16, rMax: 55, size: 0.4...1.6, color: rock))
            // Glowing crystal spires.
            let crystal = UIColor(hex: 0x7FE8FF)
            let g = ring(count: 46, rMin: 30, rMax: 90) { _, r in
                let h = CGFloat.random(in: 2...(r > 50 ? 14 : 7)), w = h * 0.22
                let geo = SCNPyramid(width: w, height: h, length: w)
                let m = Toon.material(crystal.darker(0.1))
                m.emission.contents = crystal
                m.emission.intensity = 1.1
                geo.materials = [m]
                let n = SCNNode(geometry: geo)
                n.simdEulerAngles = SIMD3(Float.random(in: -0.35...0.35), Float.random(in: 0...6), Float.random(in: -0.35...0.35))
                return n
            }
            addFlattened(g)
        case .ruins:
            addFlattened(rocks(count: 40, rMin: 16, rMax: 60, size: 0.3...1.4, color: rock))
            addFlattened(columns(count: 30, rMin: 26, rMax: 60, color: rock.lighter(0.2), broken: true))
            addFlattened(ring(count: 14, rMin: 32, rMax: 75) { _, _ in       // broken wall segments
                let w = CGFloat.random(in: 4...10), h = CGFloat.random(in: 2...6)
                let n = Toon.part(SCNBox(width: w, height: h, length: 1, chamferRadius: 0.1), rock.lighter(0.1), outline: 0.05, rim: false)
                n.simdPosition = SIMD3(0, Float(h) / 2, 0)
                n.simdEulerAngles = SIMD3(0, Float.random(in: 0...6), Float.random(in: -0.08...0.08))
                return n
            })
        case .volcano:
            addFlattened(rocks(count: 60, rMin: 14, rMax: 60, size: 0.5...2.4, color: rock))
            addFlattened(ring(count: 34, rMin: 30, rMax: 90) { _, _ in        // jagged basalt spires
                let h = CGFloat.random(in: 5...20)
                let n = Toon.part(SCNCone(topRadius: 0.2, bottomRadius: h * 0.25, height: h), mesa, outline: 0.1, rim: false)
                n.simdPosition = SIMD3(0, Float(h) / 2 - 0.3, 0)
                n.simdEulerAngles = SIMD3(Float.random(in: -0.2...0.2), 0, Float.random(in: -0.2...0.2))
                return n
            })
            buildVolcanoCone()
        case .snow:
            addFlattened(rocks(count: 30, rMin: 18, rMax: 60, size: 0.5...2.0, color: rock))
            addFlattened(pines(count: 70, rMin: 28, rMax: 100))
            addFlattened(ring(count: 22, rMin: 80, rMax: 140) { _, _ in       // snow-capped peaks
                let h = CGFloat.random(in: 25...60), w = h * 0.7
                let n = Toon.part(SCNCone(topRadius: 0, bottomRadius: w, height: h), mesa, outline: 0.25, rim: false)
                n.simdPosition = SIMD3(0, Float(h) / 2 - 1, 0)
                let cap = Toon.part(SCNCone(topRadius: 0, bottomRadius: w * 0.42, height: h * 0.42), UIColor(white: 0.97, alpha: 1), outline: 0, rim: false)
                cap.simdPosition = SIMD3(0, Float(h) * 0.3, 0)
                n.addChildNode(cap)
                return n
            })
        case .city:
            addFlattened(rocks(count: 35, rMin: 15, rMax: 45, size: 0.3...1.3, color: rock))   // rubble
            buildCity()
        case .skyTemple:
            addFlattened(columns(count: 16, rMin: 19, rMax: 20.5, color: UIColor(hex: theme.ground).darker(0.05), broken: false))
            buildCloudSea()
        }
    }

    private func columns(count: Int, rMin: Float, rMax: Float, color: UIColor, broken: Bool) -> SCNNode {
        let g = SCNNode()
        for i in 0..<count {
            let a = Float(i) / Float(count) * 2 * .pi + Float.random(in: -0.05...0.05)
            let r = Float.random(in: rMin...rMax)
            let full: CGFloat = 9
            let h: CGFloat = broken && chance(0.6) ? CGFloat.random(in: 2...7) : full
            let col = Toon.part(SCNCylinder(radius: 0.7, height: h), color, outline: 0.04, rim: false)
            col.simdPosition = SIMD3(cos(a) * r, Float(h) / 2, sin(a) * r)
            if broken { col.simdEulerAngles = SIMD3(Float.random(in: -0.06...0.06), 0, Float.random(in: -0.06...0.06)) }
            g.addChildNode(col)
            let base = Toon.part(SCNBox(width: 1.9, height: 0.5, length: 1.9, chamferRadius: 0.05), color.darker(0.05), outline: 0.03, rim: false)
            base.simdPosition = SIMD3(cos(a) * r, 0.25, sin(a) * r)
            g.addChildNode(base)
            if h == full {
                let capital = Toon.part(SCNBox(width: 1.8, height: 0.45, length: 1.8, chamferRadius: 0.05), color, outline: 0.03, rim: false)
                capital.simdPosition = SIMD3(cos(a) * r, Float(h) + 0.2, sin(a) * r)
                g.addChildNode(capital)
            } else if broken {
                // The fallen part lies next to it.
                let piece = Toon.part(SCNCylinder(radius: 0.7, height: full - h - 1), color.darker(0.08), outline: 0.04, rim: false)
                piece.simdPosition = SIMD3(cos(a) * (r + 2.5), 0.7, sin(a) * (r + 2.5))
                piece.simdEulerAngles = SIMD3(.pi / 2, a, 0)
                g.addChildNode(piece)
            }
        }
        return g
    }

    private func pines(count: Int, rMin: Float, rMax: Float) -> SCNNode {
        let needle = UIColor(hex: 0x24463A)
        let snow = UIColor(white: 0.96, alpha: 1)
        return ring(count: count, rMin: rMin, rMax: rMax) { _, _ in
            let s = Float.random(in: 0.7...1.6)
            let tree = SCNNode()
            let trunk = Toon.part(SCNCylinder(radius: 0.18, height: 1.2), UIColor(hex: 0x4A3424), outline: 0.02, rim: false)
            trunk.simdPosition = SIMD3(0, 0.6, 0)
            tree.addChildNode(trunk)
            for k in 0..<3 {
                let kf = Float(k)
                let r = CGFloat(1.5 - Double(k) * 0.4)
                let cone = Toon.part(SCNCone(topRadius: 0, bottomRadius: r, height: 1.9), needle, outline: 0.03, rim: false)
                cone.simdPosition = SIMD3(0, 1.6 + kf * 1.0, 0)
                tree.addChildNode(cone)
                let cap = Toon.part(SCNCone(topRadius: 0, bottomRadius: r * 0.75, height: 0.9), snow, outline: 0, rim: false)
                cap.simdPosition = SIMD3(0, 2.1 + kf * 1.0, 0)
                tree.addChildNode(cap)
            }
            tree.simdScale = SIMD3(repeating: s)
            return tree
        }
    }

    /// Window grid with random lit windows (emission texture for towers).
    private static let windows: UIImage = Arena.rgbImage(width: 64, height: 128) { x, y in
        let cx = x / 8, cy = y / 8
        let inWin = (x % 8) > 1 && (x % 8) < 6 && (y % 8) > 1 && (y % 8) < 6
        guard inWin else { return SIMD3(repeating: 0) }
        let r: Float = FXTex.hash(cx, cy, 61)
        if r < 0.55 { return SIMD3(repeating: 0) }
        let warm: Float = FXTex.hash(cx, cy, 63)
        let warmC = SIMD3<Float>(1.0, 0.82, 0.55)
        let coolC = SIMD3<Float>(0.55, 0.8, 1.0)
        return (warm > 0.5 ? warmC : coolC) * r
    }

    private func buildCity() {
        let tower = UIColor(hex: theme.mesa)
        let g = SCNNode()
        for _ in 0..<70 {
            let a = Float.random(in: 0..<(2 * .pi))
            let r = Float.random(in: 40...120)
            let w = CGFloat.random(in: 5...12), d = CGFloat.random(in: 5...12)
            let h = CGFloat.random(in: 12...(r > 80 ? 70 : 40))
            let geo = SCNBox(width: w, height: h, length: d, chamferRadius: 0)
            let m = Toon.material(tower, rim: false)
            m.emission.contents = Arena.windows
            m.emission.wrapS = .repeat
            m.emission.wrapT = .repeat
            m.emission.contentsTransform = SCNMatrix4MakeScale(Float(w / 4), Float(h / 8), 1)
            m.emission.intensity = 1.3
            geo.materials = [m]
            let b = SCNNode(geometry: geo)
            b.simdPosition = SIMD3(cos(a) * r, Float(h) / 2, sin(a) * r)
            b.simdEulerAngles = SIMD3(0, Float.random(in: 0...1.5), 0)
            g.addChildNode(b)
            // Neon strip on some towers.
            if chance(0.35) {
                let neon = UIColor(hex: chance(0.5) ? 0xFF3FB0 : 0x3FE0FF)
                let strip = SCNNode(geometry: SCNBox(width: w * 0.9, height: 0.35, length: d + 0.1, chamferRadius: 0))
                strip.geometry?.materials = [Toon.energy(neon, alpha: 1)]
                strip.simdPosition = SIMD3(0, Float(h) * Float.random(in: 0.2...0.45), 0)
                b.addChildNode(strip)
            }
        }
        addFlattened(g)
    }

    private func buildVolcanoCone() {
        let h: CGFloat = 70
        let cone = Toon.part(SCNCone(topRadius: 9, bottomRadius: 60, height: h), UIColor(hex: theme.mesa).darker(0.2), outline: 0.3, rim: false)
        let p = Arena.skyPoint(azimuth: theme.azimuth, elevation: 0, distance: 135)
        cone.simdPosition = SIMD3(p.x, Float(h) / 2 - 2, p.z)
        world.addChildNode(cone)
        // Glowing crater and lava streaks down the flank.
        let crater = SCNNode(geometry: SCNCylinder(radius: 8.6, height: 0.6))
        crater.geometry?.materials = [Toon.energy(UIColor(hex: 0xFF6A20), alpha: 1)]
        crater.simdPosition = SIMD3(p.x, Float(h) - 1.8, p.z)
        world.addChildNode(crater)
        // Smoke plume and sparks rising from the crater.
        let plume = SCNParticleSystem()
        FXTex.useFlipbook(plume, FXTex.smoke, life: 12)
        plume.birthRate = 6
        plume.particleLifeSpan = 12
        plume.particleVelocity = 4
        plume.spreadingAngle = 12
        plume.emittingDirection = SCNVector3(0.15, 1, 0)
        plume.particleSize = 14
        plume.particleAngleVariation = 180
        plume.blendMode = .alpha
        plume.isLightingEnabled = false
        plume.particleColor = UIColor(white: 0.12, alpha: 1)
        plume.propertyControllers = [.opacity: VFX.ramp([0, 0.7, 0], [0, 0.2, 1]), .size: VFX.ramp([0.6, 2.4])]
        let pn = SCNNode()
        pn.simdPosition = crater.simdPosition
        pn.addFXParticles(plume)
        Arena.registerWeather(plume, on: pn)
        world.addChildNode(pn)
        let glow = Toon.glowSprite(UIColor(hex: 0xFF5A20), size: 40)
        glow.opacity = 0.55
        glow.simdPosition = crater.simdPosition + SIMD3(0, 4, 0)
        world.addChildNode(glow)
    }

    private func buildCloudSea() {
        // Endless sea of clouds below the platform + floating islands.
        let sea = SCNNode(geometry: SCNPlane(width: 700, height: 700))
        let m = SCNMaterial()
        m.diffuse.contents = Arena.cloudSea
        m.diffuse.wrapS = .repeat
        m.diffuse.wrapT = .repeat
        m.diffuse.contentsTransform = SCNMatrix4MakeScale(6, 6, 1)
        m.lightingModel = .constant
        sea.geometry?.materials = [m]
        sea.simdEulerAngles = SIMD3(-.pi / 2, 0, 0)
        sea.simdPosition = SIMD3(0, -9, 0)
        world.addChildNode(sea)
        // Slow drift.
        sea.runAction(.repeatForever(.customAction(duration: 60) { _, e in
            let off = Float(e / 60)
            m.diffuse.contentsTransform = SCNMatrix4Mult(SCNMatrix4MakeScale(6, 6, 1), SCNMatrix4MakeTranslation(off, off * 0.4, 0))
        }))
        let grass = UIColor(hex: theme.mesa)
        let rockC = UIColor(hex: 0x8A7A68)
        addFlattened(ring(count: 14, rMin: 45, rMax: 140) { _, _ in
            let s = CGFloat.random(in: 4...14)
            let island = SCNNode()
            let top = Toon.part(SCNCylinder(radius: s, height: s * 0.25), grass, outline: 0.1, rim: false)
            island.addChildNode(top)
            let under = Toon.part(SCNCone(topRadius: s * 0.95, bottomRadius: 0.4, height: s * 1.6), rockC, outline: 0.1, rim: false)
            under.simdPosition = SIMD3(0, -Float(s) * 0.9, 0)
            island.addChildNode(under)
            island.simdPosition = SIMD3(0, Float.random(in: -4...18), 0)
            return island
        })
    }

    private static let cloudSea: UIImage = Arena.rgbImage(width: 256, height: 256) { x, y in
        let u: Float = Float(x) / 256, v: Float = Float(y) / 256
        let n: Float = FXTex.fbm(u * 4, v * 4, 71, octaves: 5)
        let lit: Float = 0.78 + 0.3 * n
        let tint = SIMD3<Float>(1.0, 0.92, 0.86)
        return tint * lit
    }

    // MARK: - Weather

    private func buildWeather() {
        let ps = SCNParticleSystem()
        ps.particleImage = Toon.glowImage
        ps.birthLocation = .volume
        ps.blendMode = .additive
        ps.isLightingEnabled = false
        var at = SIMD3<Float>(0, 0.5, 0)
        switch theme.kind {
        case .wasteland, .canyon, .shore, .ruins:
            ps.birthRate = 25
            ps.particleLifeSpan = 6
            ps.emitterShape = SCNBox(width: 40, height: 1, length: 40, chamferRadius: 0)
            ps.particleVelocity = 0.5
            ps.emittingDirection = SCNVector3(0, 1, 0)
            ps.spreadingAngle = 40
            ps.particleSize = 0.08
            ps.particleColor = UIColor(hex: theme.horizon).lighter(0.5)
            if theme.kind == .ruins || theme.kind == .shore { addGroundMist() }
        case .volcano:
            ps.birthRate = 70                                              // embers rising
            ps.particleLifeSpan = 5
            ps.emitterShape = SCNBox(width: 50, height: 1, length: 50, chamferRadius: 0)
            ps.particleVelocity = 1.8
            ps.particleVelocityVariation = 1
            ps.emittingDirection = SCNVector3(0, 1, 0)
            ps.spreadingAngle = 30
            ps.particleSize = 0.07
            ps.particleIntensity = 2
            ps.particleColor = UIColor(hex: 0xFF8A3A)
            ps.propertyControllers = [.opacity: VFX.ramp([0, 1, 0], [0, 0.2, 1])]
            addAsh()
        case .snow:
            ps.particleImage = Toon.glowImage                              // snowfall
            ps.blendMode = .alpha
            ps.birthRate = 170
            ps.particleLifeSpan = 8
            ps.emitterShape = SCNBox(width: 60, height: 1, length: 60, chamferRadius: 0)
            ps.particleVelocity = 1.4
            ps.particleVelocityVariation = 0.5
            ps.emittingDirection = SCNVector3(0.25, -1, 0.1)
            ps.spreadingAngle = 15
            ps.particleSize = 0.07
            ps.particleSizeVariation = 0.03
            ps.particleColor = .white
            at = SIMD3(0, 14, 0)
        case .city:
            ps.particleImage = Toon.sparkImage                             // rain
            ps.blendMode = .additive
            ps.birthRate = 520
            ps.particleLifeSpan = 0.9
            ps.emitterShape = SCNBox(width: 46, height: 1, length: 46, chamferRadius: 0)
            ps.particleVelocity = 20
            ps.emittingDirection = SCNVector3(0.08, -1, 0.04)
            ps.spreadingAngle = 2
            ps.particleSize = 0.03
            ps.stretchFactor = 0.035
            ps.particleColor = UIColor(red: 0.6, green: 0.7, blue: 0.9, alpha: 0.35)
            at = SIMD3(0, 16, 0)
            addSplashes()
        case .skyTemple:
            ps.particleImage = Toon.glowImage                              // drifting petals / motes
            ps.blendMode = .alpha
            ps.birthRate = 30
            ps.particleLifeSpan = 10
            ps.emitterShape = SCNBox(width: 40, height: 1, length: 40, chamferRadius: 0)
            ps.particleVelocity = 0.6
            ps.emittingDirection = SCNVector3(0.3, -0.4, 0.1)
            ps.spreadingAngle = 40
            ps.particleSize = 0.09
            ps.particleAngularVelocityVariation = 200
            ps.particleColor = UIColor(hex: 0xFFC6D8)
            at = SIMD3(0, 9, 0)
        }
        let n = SCNNode()
        n.simdPosition = at
        n.addFXParticles(ps)
        Arena.registerWeather(ps, on: n)
        world.addChildNode(n)
    }

    private func addGroundMist() {
        let mist = SCNParticleSystem()
        FXTex.useFlipbook(mist, FXTex.smoke, life: 14)
        mist.birthRate = 3
        mist.particleLifeSpan = 14
        mist.emitterShape = SCNBox(width: 60, height: 0.5, length: 60, chamferRadius: 0)
        mist.birthLocation = .volume
        mist.particleVelocity = 0.3
        mist.emittingDirection = SCNVector3(1, 0, 0.3)
        mist.spreadingAngle = 30
        mist.particleSize = 7
        mist.particleAngleVariation = 180
        mist.blendMode = .alpha
        mist.isLightingEnabled = false
        mist.particleColor = UIColor(hex: theme.horizon).lighter(0.25)
        mist.propertyControllers = [.opacity: VFX.ramp([0, 0.22, 0], [0, 0.5, 1])]
        mist.warmupDuration = 14
        let n = SCNNode()
        n.simdPosition = SIMD3(0, 0.6, 0)
        n.addFXParticles(mist)
        Arena.registerWeather(mist, on: n)
        world.addChildNode(n)
    }

    private func addAsh() {
        let ash = SCNParticleSystem()
        ash.particleImage = Toon.glowImage
        ash.birthRate = 55
        ash.particleLifeSpan = 8
        ash.emitterShape = SCNBox(width: 50, height: 1, length: 50, chamferRadius: 0)
        ash.birthLocation = .volume
        ash.particleVelocity = 0.8
        ash.emittingDirection = SCNVector3(0.2, -1, 0)
        ash.spreadingAngle = 25
        ash.particleSize = 0.05
        ash.blendMode = .alpha
        ash.isLightingEnabled = false
        ash.particleColor = UIColor(white: 0.25, alpha: 0.8)
        ash.warmupDuration = 8
        let n = SCNNode()
        n.simdPosition = SIMD3(0, 12, 0)
        n.addFXParticles(ash)
        Arena.registerWeather(ash, on: n)
        world.addChildNode(n)
    }

    private func addSplashes() {
        let sp = SCNParticleSystem()
        sp.particleImage = Toon.sparkImage
        sp.birthRate = 150
        sp.particleLifeSpan = 0.22
        sp.emitterShape = SCNBox(width: 30, height: 0.05, length: 30, chamferRadius: 0)
        sp.birthLocation = .volume
        sp.particleVelocity = 1.6
        sp.particleVelocityVariation = 0.6
        sp.emittingDirection = SCNVector3(0, 1, 0)
        sp.spreadingAngle = 55
        sp.particleSize = 0.025
        sp.acceleration = SCNVector3(0, -9, 0)
        sp.blendMode = .additive
        sp.isLightingEnabled = false
        sp.particleColor = UIColor(red: 0.7, green: 0.8, blue: 1.0, alpha: 0.5)
        let n = SCNNode()
        n.simdPosition = SIMD3(0, 0.05, 0)
        n.addFXParticles(sp)
        Arena.registerWeather(sp, on: n)
        world.addChildNode(n)
    }
}
