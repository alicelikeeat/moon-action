import Foundation
import simd

// MARK: - File format (docs/moonmove-format.md)

/// One keyframe as stored in a `.moonmove` file.
struct MoveKeyFile: Codable, Equatable {
    var t: Double
    var ease: String?
    var pose: [String: [Float]]?
    var body: [Float]?
    var rot: [Float]?
}

/// A single move (`"format": "moonaction.move"`), written by Moon Studio.
struct MoveFile: Codable, Equatable {
    var format: String = MoveFile.formatID
    var version: Int = 1
    var id: String
    var name: String
    var category: String
    var impact: Double?
    var blendOut: Double?
    var hold: Bool?
    var loop: Bool?
    var hitReact: String?
    var hitStop: Double?
    var shake: Float?
    var keys: [MoveKeyFile]

    static let formatID = "moonaction.move"
}

/// Which fighters use which custom moves in battle (`"*"` = everyone).
struct MoveAssignment: Codable, Equatable {
    var fighters: [String]
    var strikes: [String]?
    var finishers: [String]?
}

/// A pack of moves (`"format": "moonaction.moves"`).
struct MovePack: Codable, Equatable {
    var format: String = MovePack.formatID
    var version: Int = 1
    var name: String?
    var moves: [MoveFile]
    var assign: [MoveAssignment]?

    static let formatID = "moonaction.moves"
}

enum MoveFileError: LocalizedError, Equatable {
    case notJSON
    case wrongFormat(String)
    case newerVersion(Int)
    case invalid(id: String, reason: String)

    var errorDescription: String? {
        switch self {
        case .notJSON:
            return L10n.isZH ? "不是有效的招式文件（无法读取 JSON）。" : "Not a move file (unreadable JSON)."
        case .wrongFormat(let f):
            return L10n.isZH ? "不支持的文件类型「\(f)」。" : "Unsupported file type \"\(f)\"."
        case .newerVersion(let v):
            return L10n.isZH ? "招式文件版本 \(v) 太新，请更新 Moon Action。" : "Move file version \(v) is newer than this app supports."
        case .invalid(let id, let reason):
            return L10n.isZH ? "招式「\(id)」无效：\(reason)" : "Move \"\(id)\" is invalid: \(reason)"
        }
    }
}

extension MoveFile {
    /// Converts to a playable clip, rejecting anything the animator could not play safely.
    func clip() throws -> Clip {
        func bad(_ zh: String, _ en: String) -> MoveFileError { .invalid(id: id, reason: L10n.isZH ? zh : en) }
        guard format == MoveFile.formatID else { throw MoveFileError.wrongFormat(format) }
        guard version <= 1 else { throw MoveFileError.newerVersion(version) }
        guard id.range(of: "^[A-Za-z0-9_-]{1,48}$", options: .regularExpression) != nil else {
            throw bad("id 只能用字母、数字、_ 和 -（1–48 个）", "id must be 1–48 letters, digits, _ or -")
        }
        guard !keys.isEmpty, keys.count <= 64 else { throw bad("需要 1–64 个关键帧", "needs 1–64 keyframes") }

        let joints = Dictionary(uniqueKeysWithValues: Joint.allCases.map { (MoveFile.jointName($0), $0) })
        var out: [Key] = []
        var lastT = 0.0
        for (i, k) in keys.enumerated() {
            guard k.t.isFinite, k.t > lastT, k.t <= 20 else {
                throw bad("第 \(i + 1) 帧的时间必须递增且在 0–20 秒内", "key \(i + 1): times must increase and stay within 0–20 s")
            }
            lastT = k.t
            var pose: Pose = [:]
            for (name, v) in k.pose ?? [:] {
                guard let j = joints[name] else { throw bad("未知关节「\(name)」", "unknown joint \"\(name)\"") }
                pose[j] = try MoveFile.vector(v, limit: 7, { bad("关节「\(name)」的数值无效", "bad values for \(name)") })
            }
            let body = try k.body.map { try MoveFile.vector($0, limit: 5, { bad("body 数值无效", "bad body values") }) }
            let rot = try k.rot.map { try MoveFile.vector($0, limit: 26, { bad("rot 数值无效", "bad rot values") }) }
            let ease: Ease
            switch k.ease ?? "out" {
            case "linear": ease = .linear
            case "inOut": ease = .inOut
            case "out": ease = .out
            case "inQuad": ease = .inQuad
            case "snap": ease = .snap
            default: throw bad("未知缓动「\(k.ease ?? "")」", "unknown ease \"\(k.ease ?? "")\"")
            }
            out.append(Key(k.t, pose, body: body, rot: rot, ease: ease))
        }

        let impact = impact ?? 0
        if impact > 0, !keys.contains(where: { abs($0.t - impact) < 1e-6 }) {
            throw bad("命中帧必须落在某个关键帧上", "impact must be one of the key times")
        }
        if (category == "strike" || category == "finisher") && impact <= 0 {
            throw bad("打击 / 终结招式需要命中帧", "strikes and finishers need an impact time")
        }
        var react: HitReact? = nil
        if let r = hitReact {
            guard let v = HitReact(rawValue: r) else { throw bad("未知受击反应「\(r)」", "unknown hit reaction \"\(r)\"") }
            react = v
        }
        let blend = blendOut ?? 0.16
        guard blend.isFinite, (0...2).contains(blend) else { throw bad("blendOut 需在 0–2 秒", "blendOut must be 0–2 s") }

        var clip = Clip(name: "custom:" + id, keys: out, impact: impact, hold: hold ?? false, loop: loop ?? false, blendOut: blend)
        clip.react = react
        clip.hitStop = hitStop.map { min(0.3, max(0, $0)) }
        clip.shake = shake.map { min(0.3, max(0, $0)) }
        return clip
    }

    private static func vector(_ v: [Float], limit: Float, _ error: () -> MoveFileError) throws -> SIMD3<Float> {
        guard v.count == 3, v.allSatisfy({ $0.isFinite && abs($0) <= limit }) else { throw error() }
        return SIMD3(v[0], v[1], v[2])
    }

    static func jointName(_ j: Joint) -> String { "\(j)" }

    /// Writes a built-in clip in the file format (used for presets and round-trip tests).
    init(clip: Clip, id: String, name: String, category: String) {
        self.id = id
        self.name = name
        self.category = category
        impact = clip.impact
        blendOut = clip.blendOut
        hold = clip.hold
        loop = clip.loop
        hitReact = clip.react?.rawValue
        hitStop = clip.hitStop
        shake = clip.shake
        keys = clip.keys.map { k in
            let ease: String
            switch k.ease {
            case .linear: ease = "linear"
            case .inOut: ease = "inOut"
            case .out: ease = "out"
            case .inQuad: ease = "inQuad"
            case .snap: ease = "snap"
            }
            var pose: [String: [Float]] = [:]
            for (j, v) in k.pose { pose[MoveFile.jointName(j)] = [v.x, v.y, v.z] }
            return MoveKeyFile(t: k.t, ease: ease, pose: pose,
                               body: k.body.map { [$0.x, $0.y, $0.z] }, rot: k.rot.map { [$0.x, $0.y, $0.z] })
        }
    }
}

// MARK: - Library

/// Custom moves imported from Moon Studio, stored in Documents/Moves.
@MainActor
enum CustomMoves {
    struct Entry {
        let file: MoveFile
        let clip: Clip
        let source: String
    }

    private(set) static var entries: [Entry] = []
    private(set) static var assignments: [MoveAssignment] = []
    /// Problems found the last time the folder was read (file name → reason).
    private(set) static var loadErrors: [String: String] = [:]

    static var directory: URL {
        let d = FileManager.default.urls(for: .documentDirectory, in: .userDomainMask)[0].appendingPathComponent("Moves", isDirectory: true)
        try? FileManager.default.createDirectory(at: d, withIntermediateDirectories: true)
        return d
    }

    private static let battleKey = "moonaction.customMovesInBattle"
    /// Unassigned moves the player switched on for battle (Viewer › Custom).
    static var battleIDs: Set<String> {
        get { Set(UserDefaults.standard.stringArray(forKey: battleKey) ?? []) }
        set { UserDefaults.standard.set(Array(newValue).sorted(), forKey: battleKey); Signatures.invalidate() }
    }

    static func entry(_ id: String) -> Entry? { entries.first { $0.file.id == id } }
    static func clip(_ id: String) -> Clip? { entry(id)?.clip }

    /// Parses a `.moonmove` or `.moonmoves` file.
    static func parse(_ data: Data) throws -> MovePack {
        guard let obj = try? JSONSerialization.jsonObject(with: data) as? [String: Any] else { throw MoveFileError.notJSON }
        let format = obj["format"] as? String ?? ""
        let decoder = JSONDecoder()
        switch format {
        case MoveFile.formatID:
            guard let move = try? decoder.decode(MoveFile.self, from: data) else { throw MoveFileError.notJSON }
            _ = try move.clip()
            return MovePack(name: move.name, moves: [move], assign: nil)
        case MovePack.formatID:
            guard let pack = try? decoder.decode(MovePack.self, from: data) else { throw MoveFileError.notJSON }
            guard pack.version <= 1 else { throw MoveFileError.newerVersion(pack.version) }
            for m in pack.moves { _ = try m.clip() }
            return pack
        default:
            throw MoveFileError.wrongFormat(format.isEmpty ? "?" : format)
        }
    }

    /// Re-reads Documents/Moves. Later files override earlier ones with the same id.
    static func reload() {
        var byID: [String: Entry] = [:]
        var order: [String] = []
        var assigns: [MoveAssignment] = []
        var errors: [String: String] = [:]
        let files = (try? FileManager.default.contentsOfDirectory(at: directory, includingPropertiesForKeys: [.contentModificationDateKey]))?
            .filter { ["moonmove", "moonmoves", "json"].contains($0.pathExtension.lowercased()) }
            .sorted { a, b in
                let da = (try? a.resourceValues(forKeys: [.contentModificationDateKey]).contentModificationDate) ?? .distantPast
                let db = (try? b.resourceValues(forKeys: [.contentModificationDateKey]).contentModificationDate) ?? .distantPast
                return da == db ? a.lastPathComponent < b.lastPathComponent : da < db
            } ?? []
        for url in files {
            do {
                let pack = try parse(Data(contentsOf: url))
                for m in pack.moves {
                    if byID[m.id] == nil { order.append(m.id) }
                    byID[m.id] = Entry(file: m, clip: try m.clip(), source: url.lastPathComponent)
                }
                assigns += pack.assign ?? []
            } catch {
                errors[url.lastPathComponent] = error.localizedDescription
            }
        }
        entries = order.compactMap { byID[$0] }
        assignments = assigns
        loadErrors = errors
        Signatures.invalidate()
    }

    /// Copies a file into Documents/Moves (validating it first) and reloads. Returns the imported move names.
    @discardableResult
    static func importFile(_ url: URL) throws -> [String] {
        let scoped = url.startAccessingSecurityScopedResource()
        defer { if scoped { url.stopAccessingSecurityScopedResource() } }
        let data = try Data(contentsOf: url)
        let pack = try parse(data)
        let ext = pack.moves.count == 1 && pack.assign == nil ? "moonmove" : "moonmoves"
        let base = url.deletingPathExtension().lastPathComponent.replacingOccurrences(of: "/", with: "-")
        let dest = directory.appendingPathComponent("\(base).\(ext)")
        try? FileManager.default.removeItem(at: dest)
        try data.write(to: dest, options: .atomic)
        reload()
        return pack.moves.map(\.name)
    }

    static func remove(_ id: String) {
        guard let e = entry(id) else { return }
        let url = directory.appendingPathComponent(e.source)
        if let data = try? Data(contentsOf: url), var pack = try? parse(data), pack.moves.count > 1 {
            pack.moves.removeAll { $0.id == id }
            let enc = JSONEncoder()
            enc.outputFormatting = [.prettyPrinted, .sortedKeys]
            try? enc.encode(pack).write(to: url, options: .atomic)
        } else {
            try? FileManager.default.removeItem(at: url)
        }
        var on = battleIDs
        on.remove(id)
        battleIDs = on
        reload()
    }

    private static func assigned(_ fighterID: String, _ pick: (MoveAssignment) -> [String]?) -> [String] {
        assignments.filter { $0.fighters.contains("*") || $0.fighters.contains(fighterID) }.flatMap { pick($0) ?? [] }
    }

    /// Custom strikes this fighter uses in battle (assigned ones first, then moves switched on in the viewer).
    static func strikes(for fighterID: String) -> [Clip] {
        var ids = assigned(fighterID) { $0.strikes }
        ids += entries.filter { $0.file.category == "strike" && battleIDs.contains($0.file.id) }.map(\.file.id)
        return unique(ids).compactMap { clip($0) }
    }

    static func finishers(for fighterID: String) -> [Clip] {
        var ids = assigned(fighterID) { $0.finishers }
        ids += entries.filter { $0.file.category == "finisher" && battleIDs.contains($0.file.id) }.map(\.file.id)
        return unique(ids).compactMap { clip($0) }
    }

    private static func unique(_ ids: [String]) -> [String] {
        var seen = Set<String>()
        return ids.filter { seen.insert($0).inserted }
    }

    /// For tests: replace the library without touching disk.
    static func install(_ packs: [MovePack]) throws {
        var list: [Entry] = []
        for p in packs { for m in p.moves { list.removeAll { $0.file.id == m.id }; list.append(Entry(file: m, clip: try m.clip(), source: "memory")) } }
        entries = list
        assignments = packs.flatMap { $0.assign ?? [] }
        Signatures.invalidate()
    }
}
