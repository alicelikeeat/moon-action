import Foundation
import UIKit
import BattleCore

/// Player-created fighters (Documents/CustomFighters.json). Registers them with BattleCore so they appear in
/// team building and battles, and wires their look, move set and 3D model.
@MainActor
final class CustomFighterStore: ObservableObject {
    static let shared = CustomFighterStore()

    @Published private(set) var specs: [CustomFighterSpec] = []

    private static var url: URL {
        let dir = FileManager.default.urls(for: .documentDirectory, in: .userDomainMask).first ?? FileManager.default.temporaryDirectory
        return dir.appendingPathComponent("CustomFighters.json")
    }

    private init() {
        if let d = try? Data(contentsOf: Self.url), let s = try? JSONDecoder().decode([CustomFighterSpec].self, from: d) {
            specs = s
        }
        apply()
    }

    func spec(_ id: String) -> CustomFighterSpec? { specs.first { $0.id == id } }

    func save(_ s: CustomFighterSpec) {
        if let i = specs.firstIndex(where: { $0.id == s.id }) { specs[i] = s } else { specs.append(s) }
        persist()
        apply()
        if CoreSave.shared.data.fighters[s.id] == nil { CoreSave.shared.data.fighters[s.id] = .init() }
    }

    func delete(_ id: String) {
        specs.removeAll { $0.id == id }
        ModelLibrary.remove(id)
        persist()
        apply()
        var data = CoreSave.shared.data
        data.team.removeAll { $0 == id }
        data.fighters[id] = nil
        CoreSave.shared.data = data
    }

    private func persist() {
        if let d = try? JSONEncoder().encode(specs) { try? d.write(to: Self.url, options: .atomic) }
    }

    /// Register with the engine and the renderer (look template, move set).
    private func apply() {
        FighterRoster.registerCustom(specs)
        ModelLibrary.aliases = Dictionary(uniqueKeysWithValues: specs.map { ($0.id, $0.lookTemplate) })
        MoveSets.customStyles = Dictionary(uniqueKeysWithValues: specs.compactMap { s in
            FightStyle.allCases.first { "\($0)" == s.moveStyle }.map { (s.id, $0) }
        })
        MoveSets.customVictories = Dictionary(uniqueKeysWithValues: specs.compactMap { s in s.victory.map { (s.id, $0) } })
        for s in specs { Portraits.invalidate(s.id) }
    }

    /// Topmost view controller (to present the Files picker from SwiftUI).
    static func topViewController() -> UIViewController? {
        let root = UIApplication.shared.connectedScenes.compactMap { ($0 as? UIWindowScene)?.keyWindow }.first?.rootViewController
        var vc = root
        while let p = vc?.presentedViewController { vc = p }
        return vc
    }
}
