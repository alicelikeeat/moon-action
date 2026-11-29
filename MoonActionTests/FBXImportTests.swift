import XCTest
import SceneKit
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
