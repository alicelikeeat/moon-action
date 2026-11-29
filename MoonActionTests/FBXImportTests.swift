import XCTest
import SceneKit
import Compression
@testable import MoonAction

/// FBX import through ufbx: a hand-written ASCII FBX (one triangle on a child model) must load into SceneKit.
@MainActor
final class FBXImportTests: XCTestCase {
    private let ascii = """
    ; FBX 7.4.0 project file
    FBXHeaderExtension:  {
        FBXHeaderVersion: 1003
        FBXVersion: 7400
    }
    GlobalSettings:  {
        Version: 1000
        Properties70:  {
            P: "UpAxis", "int", "Integer", "",1
            P: "UpAxisSign", "int", "Integer", "",1
            P: "FrontAxis", "int", "Integer", "",2
            P: "FrontAxisSign", "int", "Integer", "",1
            P: "CoordAxis", "int", "Integer", "",0
            P: "CoordAxisSign", "int", "Integer", "",1
            P: "UnitScaleFactor", "double", "Number", "",100
        }
    }
    Objects:  {
        Geometry: 1000, "Geometry::Tri", "Mesh" {
            Vertices: *9 {
                a: 0,0,0,100,0,0,0,100,0
            }
            PolygonVertexIndex: *3 {
                a: 0,1,-3
            }
            GeometryVersion: 124
        }
        Model: 2000, "Model::Hips", "Null" {
            Version: 232
        }
        Model: 3000, "Model::Tri", "Mesh" {
            Version: 232
        }
    }
    Connections:  {
        C: "OO",2000,0
        C: "OO",3000,2000
        C: "OO",1000,3000
    }
    """

    func testAsciiFBXLoadsGeometryAndHierarchy() throws {
        let url = FileManager.default.temporaryDirectory.appendingPathComponent("tri-\(UUID().uuidString).fbx")
        try ascii.write(to: url, atomically: true, encoding: .utf8)
        defer { try? FileManager.default.removeItem(at: url) }
        let root = try XCTUnwrap(FBXLoader.load(url), "ufbx parsed the file")
        XCTAssertNotNil(root.childNode(withName: "Hips", recursively: true))
        XCTAssertNotNil(root.childNode(withName: "Tri", recursively: true), "hierarchy kept")
        var verts = 0
        root.enumerateHierarchy { n, _ in
            if let g = n.geometry { verts += g.sources(for: .vertex).first?.vectorCount ?? 0 }
        }
        XCTAssertEqual(verts, 3, "one triangle")
        // Through the model library path as well (extension dispatch).
        XCTAssertNotNil(ModelLibrary.load(url))
        XCTAssertTrue(ModelLibrary.extensions.contains("fbx"))
    }

    func testBrokenFileFailsGracefully() throws {
        let url = FileManager.default.temporaryDirectory.appendingPathComponent("bad-\(UUID().uuidString).fbx")
        try Data("not an fbx".utf8).write(to: url)
        defer { try? FileManager.default.removeItem(at: url) }
        XCTAssertNil(FBXLoader.load(url))
    }
}

/// Tripo-style zip (model + texture) imported directly.
@MainActor
final class ZipImportTests: XCTestCase {
    /// Builds a zip in memory: entries are stored or raw-DEFLATE compressed.
    private func makeZip(_ entries: [(String, Data, Bool)]) -> Data {
        var out = Data(), central = Data()
        func le16(_ v: Int) -> Data { var x = UInt16(truncatingIfNeeded: v).littleEndian; return Data(bytes: &x, count: 2) }
        func le32(_ v: Int) -> Data { var x = UInt32(truncatingIfNeeded: v).littleEndian; return Data(bytes: &x, count: 4) }
        for (name, raw, deflate) in entries {
            var payload = raw
            if deflate {
                var dst = [UInt8](repeating: 0, count: raw.count + 1024)
                let n = raw.withUnsafeBytes { src in
                    compression_encode_buffer(&dst, dst.count, src.bindMemory(to: UInt8.self).baseAddress!, raw.count, nil, COMPRESSION_ZLIB)
                }
                payload = Data(dst.prefix(n))
            }
            let nameData = Data(name.utf8)
            let offset = out.count
            out += le32(0x0403_4B50) + le16(20) + le16(0x0800) + le16(deflate ? 8 : 0) + le16(0) + le16(0)
            out += le32(0) + le32(payload.count) + le32(raw.count) + le16(nameData.count) + le16(0) + nameData + payload
            central += le32(0x0201_4B50) + le16(20) + le16(20) + le16(0x0800) + le16(deflate ? 8 : 0) + le16(0) + le16(0)
            central += le32(0) + le32(payload.count) + le32(raw.count) + le16(nameData.count) + le16(0) + le16(0)
            central += le16(0) + le16(0) + le32(0) + le32(offset) + nameData
        }
        let cdStart = out.count
        out += central
        out += le32(0x0605_4B50) + le16(0) + le16(0) + le16(entries.count) + le16(entries.count)
        out += le32(central.count) + le32(cdStart) + le16(0)
        return out
    }

    private let fbx = """
    ; FBX 7.4.0 project file
    FBXHeaderExtension:  {
        FBXVersion: 7400
    }
    Objects:  {
        Geometry: 1000, "Geometry::Tri", "Mesh" {
            Vertices: *9 {
                a: 0,0,0,1,0,0,0,1,0
            }
            PolygonVertexIndex: *3 {
                a: 0,1,-3
            }
        }
        Model: 3000, "Model::Tri", "Mesh" {
        }
    }
    Connections:  {
        C: "OO",3000,0
        C: "OO",1000,3000
    }
    """

    func testExtractStoredAndDeflated() throws {
        let tex = Data((0..<4000).map { UInt8($0 % 7) })
        let zip = makeZip([("model/char.fbx", Data(fbx.utf8), false), ("model/tex/base.png", tex, true),
                           ("__MACOSX/._char.fbx", Data([1, 2]), false)])
        let dir = FileManager.default.temporaryDirectory.appendingPathComponent("unzip-\(UUID().uuidString)")
        defer { try? FileManager.default.removeItem(at: dir) }
        let files = try ZipArchive.extract(zip, to: dir)
        XCTAssertEqual(files.count, 2, "__MACOSX skipped")
        XCTAssertEqual(try Data(contentsOf: dir.appendingPathComponent("model/tex/base.png")), tex, "deflate round-trip")
        XCTAssertEqual(ModelLibrary.modelInFolder(dir)?.lastPathComponent, "char.fbx")
    }

    func testImportZipIntoFighterSlot() throws {
        let zipURL = FileManager.default.temporaryDirectory.appendingPathComponent("tripo-\(UUID().uuidString).zip")
        try makeZip([("char.fbx", Data(fbx.utf8), true), ("base.jpg", Data([0xFF, 0xD8, 0xFF]), false)]).write(to: zipURL)
        defer { try? FileManager.default.removeItem(at: zipURL) }
        let id = "ziptest"
        defer { ModelLibrary.remove(id) }
        try ModelLibrary.importFile(from: zipURL, for: id)
        let u = try XCTUnwrap(ModelLibrary.url(for: id))
        XCTAssertEqual(u.pathExtension, "fbx")
        XCTAssertTrue(ModelLibrary.isUserImported(id), "zip-imported model counts as the player's (removable)")
        XCTAssertTrue(FileManager.default.fileExists(atPath: u.deletingLastPathComponent().appendingPathComponent("base.jpg").path),
                      "texture kept next to the model")
        XCTAssertNotNil(ModelLibrary.load(u))
        ModelLibrary.remove(id)
        XCTAssertNil(ModelLibrary.url(for: id))
    }

    func testZipWithoutModelIsRejected() throws {
        let zipURL = FileManager.default.temporaryDirectory.appendingPathComponent("nomodel-\(UUID().uuidString).zip")
        try makeZip([("readme.txt", Data("hi".utf8), false)]).write(to: zipURL)
        defer { try? FileManager.default.removeItem(at: zipURL) }
        XCTAssertThrowsError(try ModelLibrary.importFile(from: zipURL, for: "ziptest2"))
        XCTAssertThrowsError(try ZipArchive.extract(Data("garbage".utf8), to: FileManager.default.temporaryDirectory))
    }
}


/// Every fighter's model can be removed — shipped ones are switched off and can be restored.
@MainActor
final class ModelRemovalTests: XCTestCase {
    func testBundledModelCanBeSwitchedOffAndRestored() throws {
        let id = "aria"
        try XCTSkipUnless(ModelLibrary.hasBundled(id), "app ships aria.glb")
        defer { ModelLibrary.setBundled(id, enabled: true) }
        XCTAssertTrue(ModelLibrary.hasModel(id))
        XCTAssertFalse(ModelLibrary.isUserImported(id))
        ModelLibrary.removeAny(id)
        XCTAssertFalse(ModelLibrary.hasModel(id), "falls back to the procedural fighter")
        ModelLibrary.setBundled(id, enabled: true)
        XCTAssertTrue(ModelLibrary.hasModel(id), "restored")
    }
}
