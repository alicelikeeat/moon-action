import Foundation
import BattleCore

/// Loads / saves BattleCore's `UserSaveData` as Documents/UserSaveData.json.
@MainActor
final class CoreSave: ObservableObject {
    static let shared = CoreSave()

    @Published var data: UserSaveData {
        didSet { persist() }
    }

    private static var url: URL {
        let dir = FileManager.default.urls(for: .documentDirectory, in: .userDomainMask).first ?? FileManager.default.temporaryDirectory
        return dir.appendingPathComponent("UserSaveData.json")
    }

    private init() {
        if let d = try? Data(contentsOf: Self.url), let s = try? UserSaveData.decode(d) {
            data = s
        } else {
            data = UserSaveData.newGame(seed: UInt64.random(in: 1...UInt64.max))
        }
        // Make sure every roster fighter (built-in and player-created) has a progress entry.
        _ = CustomFighterStore.shared
        for f in FighterRoster.everyone where data.fighters[f.id] == nil { data.fighters[f.id] = .init() }
    }

    private func persist() {
        guard let d = try? data.encoded() else { return }
        try? d.write(to: Self.url, options: .atomic)
    }

    var difficulty: Difficulty { Difficulty(rawValue: data.difficulty) ?? .standard }

    /// Enemy team for the current stage (stronger every stage).
    func enemyLoadouts(seed: UInt64) -> [FighterLoadout] { UserSaveData.stageEnemies(data.stage) }
}
