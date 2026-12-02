import SceneKit
import UIKit
import UniformTypeIdentifiers
import simd
import GLTFKit2

/// Finds and loads externally made 3D character models (.usdz / .glb / .gltf / .scn).
///
/// Lookup order for fighter `id`:
///   1. Documents/Models/<id>.<ext>   (imported on device from the Files app)
///   2. App bundle  Models/<id>.<ext> (shipped with the build)
@MainActor
enum ModelLibrary {
    static let extensions = ["usdz", "glb", "gltf", "fbx", "scn", "usda", "usdc"]
    private static var gltfCache: [URL: GLTFAsset] = [:]

    static var userDir: URL {
        let d = FileManager.default.urls(for: .documentDirectory, in: .userDomainMask)[0].appendingPathComponent("Models", isDirectory: true)
        try? FileManager.default.createDirectory(at: d, withIntermediateDirectories: true)
        return d
    }

    /// Custom fighter id → look-template model id (used when the fighter has no model of its own).
    static var aliases: [String: String] = [:]

    /// The fighter's own model only (no look-template fallback).
    static func ownURL(for id: String) -> URL? {
        let saved = aliases
        aliases = [:]
        defer { aliases = saved }
        return url(for: id)
    }

    static func url(for id: String) -> URL? {
        if let alias = aliases[id] {
            return lookup(id) ?? lookup(alias)
        }
        return lookup(id)
    }

    private static func lookup(_ id: String) -> URL? {
        for ext in extensions {
            let u = userDir.appendingPathComponent("\(id).\(ext)")
            if FileManager.default.fileExists(atPath: u.path) { return u }
        }
        // Unpacked bundle (e.g. a zip with the model + its textures) in Models/<id>/.
        if let u = modelInFolder(userDir.appendingPathComponent(id, isDirectory: true)) { return u }
        // Shipped models can be switched off by the player (falls back to the procedural fighter).
        if bundledDisabled.contains(id) { return nil }
        for ext in extensions {
            if let u = Bundle.main.url(forResource: id, withExtension: ext, subdirectory: "Models") { return u }
        }
        return nil
    }

    static func hasModel(_ id: String) -> Bool { url(for: id) != nil }
    /// True when the model comes from the player's own Models folder (paths compared with symlinks resolved:
    /// enumerated folder contents come back as /private/var/... while Documents is /var/...).
    static func isUserImported(_ id: String) -> Bool {
        guard let u = url(for: id) else { return false }
        let a = u.resolvingSymlinksInPath().standardizedFileURL.path
        let b = userDir.resolvingSymlinksInPath().standardizedFileURL.path
        return a.hasPrefix(b)
    }

    /// A model shipped inside the app exists for this fighter (whether or not it is switched off).
    static func hasBundled(_ id: String) -> Bool {
        extensions.contains { Bundle.main.url(forResource: id, withExtension: $0, subdirectory: "Models") != nil }
    }

    private static let disabledKey = "moonaction.bundledModelsOff"
    static var bundledDisabled: Set<String> {
        get { Set(UserDefaults.standard.stringArray(forKey: disabledKey) ?? []) }
        set { UserDefaults.standard.set(Array(newValue).sorted(), forKey: disabledKey) }
    }

    /// Switch a shipped model off / back on.
    static func setBundled(_ id: String, enabled: Bool) {
        var s = bundledDisabled
        if enabled { s.remove(id) } else { s.insert(id) }
        bundledDisabled = s
        gltfCache.removeAll()
        Portraits.invalidate(id)
    }

    /// Remove whatever model this fighter shows now: the player's import, or (if none) the shipped one.
    static func removeAny(_ id: String) {
        if isUserImported(id) { remove(id) } else if hasBundled(id) { setBundled(id, enabled: false) }
    }

    /// Optional per-model settings: Models/<id>.json  {"yaw": 180, "height": 2.1}
    static func settings(for id: String) -> [String: Double] {
        let candidates = [userDir.appendingPathComponent("\(id).json"),
                          Bundle.main.url(forResource: id, withExtension: "json", subdirectory: "Models")].compactMap { $0 }
        for u in candidates {
            if let d = try? Data(contentsOf: u), let obj = try? JSONSerialization.jsonObject(with: d) as? [String: Double] { return obj }
        }
        return [:]
    }

    /// Loads the model into a fresh container node (every call returns independent nodes).
    static func load(_ url: URL) -> SCNNode? {
        let container = SCNNode()
        let ext = url.pathExtension.lowercased()
        var sceneRoot: SCNNode?
        if ext == "glb" || ext == "gltf" {
            let asset: GLTFAsset?
            if let cached = gltfCache[url] {
                asset = cached
            } else {
                asset = try? GLTFAsset(url: url, options: [:])
                if let asset { gltfCache[url] = asset }
            }
            guard let asset else { return nil }
            let source = GLTFSCNSceneSource(asset: asset)
            sceneRoot = source.defaultScene?.rootNode ?? source.scenes.first?.rootNode
        } else if ext == "fbx" {
            // FBX (binary / ASCII) through ufbx; the converter already returns a fresh container.
            sceneRoot = FBXLoader.load(url)
        } else {
            sceneRoot = (try? SCNScene(url: url, options: [.checkConsistency: false]))?.rootNode
        }
        guard let root = sceneRoot else { return nil }
        for child in root.childNodes {
            child.removeFromParentNode()
            container.addChildNode(child)
        }
        // We drive the skeleton ourselves; drop baked animations, lights and cameras.
        container.enumerateHierarchy { n, _ in
            n.removeAllAnimations()
            n.light = nil
            n.camera = nil
        }
        return container
    }

    /// Preferred model file inside an unpacked folder (searched recursively).
    static func modelInFolder(_ dir: URL) -> URL? {
        let fm = FileManager.default
        guard fm.fileExists(atPath: dir.path),
              let e = fm.enumerator(at: dir, includingPropertiesForKeys: nil) else { return nil }
        let files = e.compactMap { $0 as? URL }.filter { !$0.path.contains("__MACOSX") }
        for ext in ["fbx", "glb", "gltf", "usdz", "usdc", "usda", "scn"] {
            if let f = files.first(where: { $0.pathExtension.lowercased() == ext }) { return f }
        }
        return nil
    }

    static func importFile(from src: URL, for id: String) throws {
        let ext = src.pathExtension.lowercased()
        if ext == "zip" {
            // Tripo & co. ship FBX as a zip (model + textures): unpack it into Models/<id>/ so textures resolve.
            let scoped = src.startAccessingSecurityScopedResource()
            defer { if scoped { src.stopAccessingSecurityScopedResource() } }
            let tmp = FileManager.default.temporaryDirectory.appendingPathComponent("zip-\(UUID().uuidString)", isDirectory: true)
            defer { try? FileManager.default.removeItem(at: tmp) }
            try ZipArchive.extract(src, to: tmp)
            guard modelInFolder(tmp) != nil else {
                throw NSError(domain: "MoonAction", code: 2, userInfo: [NSLocalizedDescriptionKey:
                    L10n.isZH ? "zip 里没有找到模型文件（.fbx / .glb / .gltf / .usdz）" : "No model file (.fbx / .glb / .gltf / .usdz) in the zip"])
            }
            remove(id)
            let dst = userDir.appendingPathComponent(id, isDirectory: true)
            try FileManager.default.moveItem(at: tmp, to: dst)
            if let m = modelInFolder(dst) { gltfCache.removeValue(forKey: m) }
            Portraits.invalidate(id)
            return
        }
        guard extensions.contains(ext) else {
            throw NSError(domain: "MoonAction", code: 1, userInfo: [NSLocalizedDescriptionKey: "Unsupported file type .\(ext)"])
        }
        remove(id)
        let dst = userDir.appendingPathComponent("\(id).\(ext)")
        let scoped = src.startAccessingSecurityScopedResource()
        defer { if scoped { src.stopAccessingSecurityScopedResource() } }
        try FileManager.default.copyItem(at: src, to: dst)
        gltfCache.removeValue(forKey: dst)
        Portraits.invalidate(id)
    }

    static func remove(_ id: String) {
        for ext in extensions {
            let u = userDir.appendingPathComponent("\(id).\(ext)")
            try? FileManager.default.removeItem(at: u)
            gltfCache.removeValue(forKey: u)
        }
        let folder = userDir.appendingPathComponent(id, isDirectory: true)
        if let m = modelInFolder(folder) { gltfCache.removeValue(forKey: m) }
        try? FileManager.default.removeItem(at: folder)
        Portraits.invalidate(id)
    }

    static var contentTypes: [UTType] {
        var t: [UTType] = [.usdz, .sceneKitScene, .zip]
        for ext in ["glb", "gltf", "fbx", "usda", "usdc"] {
            if let u = UTType(filenameExtension: ext) { t.append(u) }
        }
        return t
    }
}

/// Maps an imported humanoid skeleton onto the game's joints and retargets the
/// procedurally animated poses onto it every frame (works with Mixamo, AccuRIG,
/// VRM/Unity-style and Blender ".L/.R" naming, in T-pose or A-pose).
@MainActor
final class Retargeter {
    private struct Link {
        let joint: Joint
        let bone: SCNNode
        let bind: simd_quatf          // bind orientation in container space
        let correction: simd_quatf    // rotates the imported rest direction onto the game's rest direction
    }

    private let container: SCNNode
    private var links: [Link] = []
    private(set) var handR: SCNNode?
    private(set) var handL: SCNNode?
    private(set) var head: SCNNode?
    var isValid: Bool { links.count >= 6 }
    var mappedCount: Int { links.count }
    // MARK: Fingers (fists)

    /// One finger bone: its rest orientation and the curl axis in its parent's space (curling moves the finger
    /// towards the palm), with how far it bends at a full fist.
    struct FingerBone {
        let node: SCNNode
        let rest: simd_quatf
        let axis: SIMD3<Float>
        let fist: Float
    }
    /// Finger bones of the left / right hand (empty when the rig has no fingers).
    private(set) var fingers: [[FingerBone]] = [[], []]

    /// Find a hand's finger chains (thumb / index / middle / ring / pinky by name, below the hand bone) and work out,
    /// from the bind pose, which way each one curls into the palm.
    static func fingerRig(hand: SCNNode, in container: SCNNode) -> [FingerBone] {
        let kinds = ["thumb", "index", "middle", "ring", "pinky", "little"]
        func kind(_ n: SCNNode) -> String? {
            guard let name = n.name else { return nil }
            let k = normalize(name)
            return kinds.first { k.contains($0) }.map { $0 == "little" ? "pinky" : $0 }
        }
        // Chains: every finger bone with its depth below the first bone of that finger.
        var chains: [String: [SCNNode]] = [:]
        hand.enumerateHierarchy { n, _ in
            guard n !== hand, n.geometry == nil, let k = kind(n) else { return }
            chains[k, default: []].append(n)
        }
        func pos(_ n: SCNNode) -> SIMD3<Float> { n.simdConvertPosition(.zero, to: container) }
        guard let mid = (chains["middle"] ?? chains["index"])?.first else { return [] }
        let h = pos(hand)
        let m = simd_normalize(pos(mid) - h)
        // Across the knuckles (pinky side → index side), then the palm normal; the thumb sits on the palm side.
        let a = (chains["index"]?.first).map(pos) ?? pos(mid)
        let b = (chains["pinky"]?.first ?? chains["ring"]?.first).map(pos) ?? h
        var lateral = a - b
        if simd_length(lateral) < 1e-5 { lateral = simd_cross(m, SIMD3(0, 1, 0)) }
        var palm = simd_normalize(simd_cross(simd_normalize(lateral), m))
        if let t = chains["thumb"]?.first {
            let tv = pos(t) - h
            let off = tv - simd_dot(tv, m) * m
            if simd_dot(off, palm) < 0 { palm = -palm }
        }
        var out: [FingerBone] = []
        for (k, chain) in chains {
            let thumb = k == "thumb"
            for (depth, n) in chain.enumerated() {
                guard let parent = n.parent else { continue }
                let next = n.childNodes.first { $0.geometry == nil }
                var d = next.map { pos($0) - pos(n) } ?? (pos(n) - pos(parent))
                if simd_length(d) < 1e-6 { d = m }
                var axisC = simd_cross(simd_normalize(d), palm)
                if simd_length(axisC) < 1e-5 { continue }
                axisC = simd_normalize(axisC)
                let parentOri = orientation(of: parent, in: container)
                let axisP = simd_normalize(parentOri.inverse.act(axisC))
                let bend: [Float] = thumb ? [0.35, 0.55, 0.6] : [1.25, 1.45, 1.15]
                out.append(FingerBone(node: n, rest: n.simdOrientation, axis: axisP, fist: bend[min(depth, 2)]))
            }
        }
        return out
    }

    /// Curl both hands: 0 = the model's own (open) rest pose, 1 = a full fist.
    func curlFingers(left: Float, right: Float) {
        for (i, k) in [left, right].enumerated() {
            for f in fingers[i] {
                f.node.simdOrientation = simd_quatf(angle: f.fist * k, axis: f.axis) * f.rest
            }
        }
    }

    /// The imported bones driven by the game skeleton (never turned into physics bones).
    var mappedNodes: [SCNNode] { links.map(\.bone) }

    /// Secondary bones of an imported rig that should swing with physics: hair, ponytails / braids, skirts, capes,
    /// coats, ribbons, scarves, tails, and VRM "J_Sec_" spring bones (bust bones excluded). Returned parents-first.
    static func secondaryBones(in container: SCNNode, excluding mapped: [SCNNode]) -> [(node: SCNNode, hair: Bool)] {
        let skip = Set(mapped.map { ObjectIdentifier($0) })
        let hairWords = ["hair", "bang", "fringe", "braid", "pony", "twintail", "ahoge"]
        let clothWords = ["skirt", "cape", "cloak", "mantle", "coat", "ribbon", "scarf", "cloth", "tail", "sash", "hood", "sec"]
        var out: [(SCNNode, Bool)] = []
        container.enumerateHierarchy { n, _ in
            guard out.count < 64, n.geometry == nil, let name = n.name, !skip.contains(ObjectIdentifier(n)) else { return }
            let k = normalize(name)
            if k.contains("bust") || k.contains("breast") || k.hasSuffix("end") { return }
            if hairWords.contains(where: { k.contains($0) }) { out.append((n, true)) } else if clothWords.contains(where: { k.contains($0) }) { out.append((n, false)) }
        }
        return out.map { (node: $0.0, hair: $0.1) }
    }

    private static let names: [String: [String]] = [
        "spine": ["spine1", "spine01", "spine2", "chest", "spine", "upperchest", "ccbasespine01"],
        "neck": ["neck", "neck1", "ccbaseneck"],
        "head": ["head", "ccbasehead"],
        "shoulderL": ["leftarm", "leftupperarm", "upperarml", "upperarmleft", "luparm", "lupperarm", "ccbaselupperarm", "arml"],
        "elbowL": ["leftforearm", "leftlowerarm", "forearml", "lowerarml", "lforearm", "ccbaselforearm"],
        "handL": ["lefthand", "handl", "lhand", "ccbaselhand"],
        "shoulderR": ["rightarm", "rightupperarm", "upperarmr", "upperarmright", "ruparm", "rupperarm", "ccbaserupperarm", "armr"],
        "elbowR": ["rightforearm", "rightlowerarm", "forearmr", "lowerarmr", "rforearm", "ccbaserforearm"],
        "handR": ["righthand", "handr", "rhand", "ccbaserhand"],
        "hipL": ["leftupleg", "leftupperleg", "thighl", "upperlegl", "lthigh", "leftthigh", "ccbaselthigh"],
        "kneeL": ["leftleg", "leftlowerleg", "calfl", "lowerlegl", "shinl", "lcalf", "leftshin", "ccbaselcalf"],
        "footL": ["leftfoot", "footl", "lfoot", "ccbaselfoot"],
        "hipR": ["rightupleg", "rightupperleg", "thighr", "upperlegr", "rthigh", "rightthigh", "ccbaserthigh"],
        "kneeR": ["rightleg", "rightlowerleg", "calfr", "lowerlegr", "shinr", "rcalf", "rightshin", "ccbasercalf"],
        "footR": ["rightfoot", "footr", "rfoot", "ccbaserfoot"],
    ]

    static func normalize(_ s: String) -> String {
        var n = s
        if let r = n.range(of: ":", options: .backwards) { n = String(n[r.upperBound...]) }
        if let r = n.range(of: "|", options: .backwards) { n = String(n[r.upperBound...]) }
        n = n.lowercased().replacingOccurrences(of: "mixamorig", with: "")
        return n.filter { $0.isLetter || $0.isNumber }
    }

    init(container: SCNNode) {
        self.container = container
        var byName: [String: SCNNode] = [:]
        container.enumerateHierarchy { n, _ in
            guard let name = n.name, n.geometry == nil else { return }
            let k = Retargeter.normalize(name)
            if byName[k] == nil { byName[k] = n }
        }
        func find(_ key: String) -> SCNNode? {
            for cand in Retargeter.names[key] ?? [] { if let n = byName[cand] { return n } }
            return nil
        }
        let restDown = SIMD3<Float>(0, -1, 0)
        let restUp = SIMD3<Float>(0, 1, 0)
        let pairs: [(Joint, String, String?, SIMD3<Float>?)] = [
            (.spine, "spine", "neck", restUp), (.head, "head", nil, nil),
            (.shoulderL, "shoulderL", "elbowL", restDown), (.elbowL, "elbowL", "handL", restDown),
            (.shoulderR, "shoulderR", "elbowR", restDown), (.elbowR, "elbowR", "handR", restDown),
            (.hipL, "hipL", "kneeL", restDown), (.kneeL, "kneeL", "footL", restDown),
            (.hipR, "hipR", "kneeR", restDown), (.kneeR, "kneeR", "footR", restDown),
            (.wristL, "handL", nil, nil), (.wristR, "handR", nil, nil), (.ankleL, "footL", nil, nil), (.ankleR, "footR", nil, nil),
        ]
        for (joint, key, childKey, rest) in pairs {
            guard let bone = find(key) else { continue }
            let bind = Retargeter.orientation(of: bone, in: container)
            var corr = simd_quatf(angle: 0, axis: SIMD3(0, 1, 0))
            if let rest, let ck = childKey, let child = find(ck) ?? (key == "spine" ? find("head") : nil) {
                let a = Retargeter.position(of: bone, in: container)
                let b = Retargeter.position(of: child, in: container)
                let d = b - a
                if simd_length(d) > 1e-4 { corr = simd_quatf(from: simd_normalize(d), to: rest) }
            }
            links.append(Link(joint: joint, bone: bone, bind: bind, correction: corr))
        }
        handR = find("handR")
        handL = find("handL")
        fingers = [handL, handR].map { hand in hand.map { Retargeter.fingerRig(hand: $0, in: container) } ?? [] }
        head = find("head")
    }

    private static func position(of n: SCNNode, in c: SCNNode) -> SIMD3<Float> {
        n.simdConvertPosition(.zero, to: c)
    }

    private static func orientation(of n: SCNNode, in c: SCNNode) -> simd_quatf {
        let m = n.simdConvertTransform(matrix_identity_float4x4, to: c)
        let x = simd_normalize(SIMD3(m.columns.0.x, m.columns.0.y, m.columns.0.z))
        let y = simd_normalize(SIMD3(m.columns.1.x, m.columns.1.y, m.columns.1.z))
        let z = simd_normalize(SIMD3(m.columns.2.x, m.columns.2.y, m.columns.2.z))
        return simd_quatf(simd_float3x3(x, y, z))
    }

    /// Copies the rig's current pose (joint rotations relative to `reference`) onto the imported bones.
    func sync(joints: [Joint: SCNNode], reference: SCNNode) {
        let refInv = reference.simdWorldOrientation.inverse
        let cInv = container.simdWorldOrientation.inverse
        for l in links {
            guard let j = joints[l.joint], let parent = l.bone.parent else { continue }
            let delta = refInv * j.simdWorldOrientation
            let desired = delta * l.correction * l.bind
            let parentOri = cInv * parent.simdWorldOrientation
            l.bone.simdOrientation = parentOri.inverse * desired
        }
    }
}

/// Presents the Files picker and imports a model for a fighter.
@MainActor
final class ModelPicker: NSObject, UIDocumentPickerDelegate {
    private static var current: ModelPicker?
    private let id: String
    private let done: (Result<Void, Error>) -> Void

    private init(id: String, done: @escaping (Result<Void, Error>) -> Void) {
        self.id = id
        self.done = done
    }

    static func present(from vc: UIViewController, for id: String, done: @escaping (Result<Void, Error>) -> Void) {
        let p = ModelPicker(id: id, done: done)
        current = p
        let picker = UIDocumentPickerViewController(forOpeningContentTypes: ModelLibrary.contentTypes, asCopy: true)
        picker.delegate = p
        picker.allowsMultipleSelection = false
        vc.present(picker, animated: true)
    }

    func documentPicker(_ controller: UIDocumentPickerViewController, didPickDocumentsAt urls: [URL]) {
        guard let u = urls.first else { return }
        do {
            try ModelLibrary.importFile(from: u, for: id)
            done(.success(()))
        } catch {
            done(.failure(error))
        }
        ModelPicker.current = nil
    }

    func documentPickerWasCancelled(_ controller: UIDocumentPickerViewController) {
        ModelPicker.current = nil
    }
}
