import UIKit
import SceneKit

/// Keeps the phone cool. Picks a quality tier from the system thermal state and Low Power Mode and applies it to the
/// SceneKit view, the camera's post effects, weather particle density and the effect-light pool.
///
/// Where the heat comes from (and what each tier trades):
///  - pixels: native 3× resolution × 4× MSAA is ~12 M samples per frame → render scale is capped at 2× (no visible
///    difference with MSAA) and drops further when hot; MSAA 4× → 2× → off;
///  - frame rate: 60 fps in battle, 30 fps in menus (the 3D backdrop behind menus doesn't need 60); 30 everywhere when hot;
///  - post effects: motion blur off from `.fair`, smaller bloom blur when hot, bloom off when critical;
///  - overdraw: weather particles scale with the tier;
///  - lighting: fewer simultaneous effect lights when hot.
@MainActor
final class PerfGovernor {
    static let shared = PerfGovernor()

    enum Tier: Int, Comparable {
        case full, balanced, cool, critical
        static func < (a: Tier, b: Tier) -> Bool { a.rawValue < b.rawValue }
        var name: String { ["full", "balanced", "cool", "critical"][rawValue] }
    }

    private(set) var tier: Tier = .full
    /// Set by the host when a battle screen is shown (battles get 60 fps; menus 30).
    var inBattle = false { didSet { if inBattle != oldValue { apply() } } }
    private weak var view: SCNView?
    private var observers: [NSObjectProtocol] = []

    /// Weather particle density for the current tier (Arena scales its weather by this).
    var weatherScale: CGFloat { [1.0, 0.7, 0.45, 0.2][tier.rawValue] }
    /// Pooled afterimage ghosts per fighter (dash / side-step / vanish trails); off when critical.
    var afterimages: Int { [3, 3, 2, 0][tier.rawValue] }
    /// Simultaneous effect lights allowed.
    var effectLights: Int { [5, 4, 2, 1][tier.rawValue] }

    func attach(_ v: SCNView) {
        view = v
        let nc = NotificationCenter.default
        observers.append(nc.addObserver(forName: ProcessInfo.thermalStateDidChangeNotification, object: nil, queue: .main) { _ in
            Task { @MainActor in PerfGovernor.shared.refresh() }
        })
        observers.append(nc.addObserver(forName: Notification.Name.NSProcessInfoPowerStateDidChange, object: nil, queue: .main) { _ in
            Task { @MainActor in PerfGovernor.shared.refresh() }
        })
        refresh()
    }

    func refresh() {
        let p = ProcessInfo.processInfo
        var t: Tier
        switch p.thermalState {
        case .nominal: t = .full
        case .fair: t = .balanced
        case .serious: t = .cool
        case .critical: t = .critical
        @unknown default: t = .balanced
        }
        if p.isLowPowerModeEnabled { t = max(t, .cool) }
        if t != tier { print("[PerfGovernor] thermal \(p.thermalState.rawValue) lowPower \(p.isLowPowerModeEnabled) → tier \(t.name)") }
        tier = t
        apply()
    }

    /// Apply the tier to the view, the current camera and the effect / weather budgets. Call after a scene change too.
    func apply() {
        guard let v = view else { return }
        let native = v.window?.screen.nativeScale ?? UIScreen.main.nativeScale
        let scale: CGFloat = [2.0, 2.0, 1.6, 1.25][tier.rawValue]
        v.contentScaleFactor = min(native, scale)
        let aa: [SCNAntialiasingMode] = inBattle ? [.multisampling4X, .multisampling2X, .multisampling2X, .none]
                                                 : [.multisampling2X, .multisampling2X, .none, .none]
        v.antialiasingMode = aa[tier.rawValue]
        // Only rates that divide the display refresh evenly (60 / 30): 45 fps judders on 60 / 120 Hz screens and
        // makes the controls feel loose, so the hot tier sheds resolution / MSAA / effects first and keeps 60.
        let fps: Int = inBattle ? [60, 60, 60, 30][tier.rawValue] : [30, 30, 30, 30][tier.rawValue]
        v.preferredFramesPerSecond = fps
        if let cam = v.pointOfView?.camera {
            if tier >= .balanced || !inBattle { cam.motionBlurIntensity = 0 }
            if tier >= .cool { cam.bloomBlurRadius = min(cam.bloomBlurRadius, 6) }
            if tier == .critical { cam.bloomIntensity = 0 }
        }
        FXLight.activeLimit = effectLights
        FighterModel.afterimageLimit = afterimages
        Arena.applyWeatherScale(weatherScale)
    }
}
