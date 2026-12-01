import Foundation
import Combine

/// Player-adjustable battle camera (saved in UserDefaults). Values are multipliers / offsets on top of the
/// default rig, so "Reset" always returns to the tuned DBL-style framing.
@MainActor
final class CameraSettings: ObservableObject {
    static let shared = CameraSettings()

    /// Distance behind the fighter (×). Larger = smaller fighters, more of the arena.
    @Published var distance: Double { didSet { save() } }
    /// Camera height (×). Larger = looking down more steeply.
    @Published var height: Double { didSet { save() } }
    /// Sideways shift in metres (− left, + right): moves your fighter across the screen.
    @Published var side: Double { didSet { save() } }
    /// Field of view in degrees.
    @Published var fov: Double { didSet { save() } }
    /// Screen shake on hits.
    @Published var shake: Bool { didSet { save() } }
    /// Follow camera: rides behind the locked fighter along the line to the opponent (turns with the fight)
    /// instead of the fixed arena rig.
    @Published var follow: Bool { didSet { save() } }
    /// Fighter the follow camera locks onto: 0 = your fighter, 1 = the opponent.
    @Published var followSide: Int { didSet { save() } }
    /// Hero lock (default): your fighter is pinned to the centre of the screen at all times; the camera only orbits
    /// slowly to keep the opponent ahead, and never cuts away for specials, clashes or wide shots.
    @Published var lockHero: Bool { didSet { save() } }

    struct Preset: Identifiable {
        let id: String
        let zh: String
        let en: String
        let distance, height, side, fov: Double
    }

    static let presets: [Preset] = [
        Preset(id: "default", zh: "默认", en: "Default", distance: 1, height: 1, side: 0, fov: 48),
        Preset(id: "close", zh: "近景", en: "Close", distance: 0.7, height: 0.8, side: 0, fov: 50),
        Preset(id: "far", zh: "远景", en: "Wide", distance: 1.35, height: 1.2, side: 0, fov: 50),
        Preset(id: "shoulder", zh: "越肩", en: "Shoulder", distance: 0.6, height: 0.6, side: 1.0, fov: 52),
        Preset(id: "top", zh: "俯视", en: "High", distance: 1.0, height: 1.6, side: 0, fov: 48),
    ]

    private let key = "moonaction.camera"

    private init() {
        let d = UserDefaults.standard.dictionary(forKey: key) ?? [:]
        distance = d["distance"] as? Double ?? 1
        height = d["height"] as? Double ?? 1
        side = d["side"] as? Double ?? 0
        fov = d["fov"] as? Double ?? 48
        shake = d["shake"] as? Bool ?? true
        follow = d["follow"] as? Bool ?? false
        followSide = d["followSide"] as? Int ?? 0
        lockHero = d["lockHero"] as? Bool ?? true
    }

    private func save() {
        UserDefaults.standard.set(["distance": distance, "height": height, "side": side, "fov": fov, "shake": shake,
                                   "follow": follow, "followSide": followSide, "lockHero": lockHero], forKey: key)
    }

    func apply(_ p: Preset) {
        distance = p.distance
        height = p.height
        side = p.side
        fov = p.fov
    }

    func reset() {
        apply(Self.presets[0])
        follow = false
        followSide = 0
        lockHero = true
    }
}
