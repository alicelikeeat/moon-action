import SceneKit
import UIKit
import CUFBX

/// FBX import (binary and ASCII) via the vendored ufbx library: node hierarchy, meshes (triangulated, per-material
/// elements), skinning (up to 4 weights per vertex → `SCNSkinner`), base-colour materials with embedded or
/// side-by-side textures. Converted to right-handed Y-up metres so the result drops into the same pipeline as
/// glTF models (height normalisation, Mixamo / AccuRIG retargeting).
enum FBXLoader {
    static func load(_ url: URL) -> SCNNode? {
        var opts = ufbx_load_opts()
        opts.generate_missing_normals = true
        opts.ignore_animation = true
        opts.load_external_files = true
        opts.target_axes = ufbx_coordinate_axes(right: UFBX_COORDINATE_AXIS_POSITIVE_X,
                                                up: UFBX_COORDINATE_AXIS_POSITIVE_Y,
                                                front: UFBX_COORDINATE_AXIS_POSITIVE_Z)
        opts.target_unit_meters = 1
        opts.space_conversion = UFBX_SPACE_CONVERSION_MODIFY_GEOMETRY
        var error = ufbx_error()
        let loaded: UnsafeMutablePointer<ufbx_scene>? = url.path.withCString { ufbx_load_file($0, &opts, &error) }
        guard let scene = loaded else { return nil }
        defer { ufbx_free_scene(scene) }
        return build(scene, baseDir: url.deletingLastPathComponent())
    }

    // MARK: - Build

    private static func build(_ scene: UnsafeMutablePointer<ufbx_scene>, baseDir: URL) -> SCNNode {
        let container = SCNNode()
        var map: [UnsafeMutablePointer<ufbx_node>: SCNNode] = [:]
        let nodes = list(scene.pointee.nodes)

        // 1. Nodes with local transforms.
        for np in nodes {
            let n = np.pointee
            let s = SCNNode()
            s.name = string(n.name)
            let t = n.local_transform
            s.simdPosition = SIMD3(Float(t.translation.x), Float(t.translation.y), Float(t.translation.z))
            s.simdOrientation = simd_quatf(ix: Float(t.rotation.x), iy: Float(t.rotation.y), iz: Float(t.rotation.z), r: Float(t.rotation.w))
            s.simdScale = SIMD3(Float(t.scale.x), Float(t.scale.y), Float(t.scale.z))
            map[np] = s
        }
        // 2. Hierarchy (the FBX root node becomes the container itself).
        for np in nodes {
            let n = np.pointee
            guard let s = map[np] else { continue }
            if n.is_root { continue }
            if let p = n.parent, let ps = map[p], !p.pointee.is_root {
                ps.addChildNode(s)
            } else {
                container.addChildNode(s)
            }
        }
        // 3. Meshes.
        for np in nodes {
            guard let mp = np.pointee.mesh, let owner = map[np] else { continue }
            guard let geo = geometryNode(mp, map: map, baseDir: baseDir) else { continue }
            geo.simdTransform = matrix(np.pointee.geometry_to_node)
            owner.addChildNode(geo)
        }
        return container
    }

    private static func geometryNode(_ mp: UnsafeMutablePointer<ufbx_mesh>, map: [UnsafeMutablePointer<ufbx_node>: SCNNode],
                                     baseDir: URL) -> SCNNode? {
        let mesh = mp.pointee
        guard mesh.num_faces > 0, mesh.vertex_position.exists else { return nil }
        let posV = mesh.vertex_position, nrmV = mesh.vertex_normal, uvV = mesh.vertex_uv
        let skin: UnsafeMutablePointer<ufbx_skin_deformer>? = mesh.skin_deformers.count > 0 ? mesh.skin_deformers.data[0] : nil

        var positions: [SCNVector3] = []
        var normals: [SCNVector3] = []
        var uvs: [CGPoint] = []
        var boneIdx: [UInt16] = []
        var boneW: [Float] = []
        var perMaterial: [Int: [UInt32]] = [:]
        let reserve = Int(mesh.num_triangles) * 3
        positions.reserveCapacity(reserve)
        normals.reserveCapacity(reserve)

        var tri = [UInt32](repeating: 0, count: max(3, Int(mesh.max_face_triangles) * 3))
        for fi in 0..<Int(mesh.num_faces) {
            let face = mesh.faces.data[fi]
            let n = tri.withUnsafeMutableBufferPointer { ufbx_triangulate_face($0.baseAddress, $0.count, mp, face) }
            guard n > 0 else { continue }
            let mat = mesh.face_material.count > fi ? Int(mesh.face_material.data[fi]) : 0
            for k in 0..<Int(n) * 3 {
                let ix = Int(tri[k])
                let p = posV.values.data[Int(posV.indices.data[ix])]
                positions.append(SCNVector3(Float(p.x), Float(p.y), Float(p.z)))
                if nrmV.exists {
                    let v = nrmV.values.data[Int(nrmV.indices.data[ix])]
                    normals.append(SCNVector3(Float(v.x), Float(v.y), Float(v.z)))
                } else {
                    normals.append(SCNVector3(0, 1, 0))
                }
                if uvV.exists {
                    let v = uvV.values.data[Int(uvV.indices.data[ix])]
                    uvs.append(CGPoint(x: CGFloat(v.x), y: CGFloat(1 - v.y)))
                }
                if let skin {
                    let vi = Int(mesh.vertex_indices.data[ix])
                    var ids: [UInt16] = [0, 0, 0, 0]
                    var ws: [Float] = [0, 0, 0, 0]
                    if vi < skin.pointee.vertices.count {
                        let sv = skin.pointee.vertices.data[vi]
                        let count = min(4, Int(sv.num_weights))
                        var total: Float = 0
                        for w in 0..<count {
                            let sw = skin.pointee.weights.data[Int(sv.weight_begin) + w]
                            ids[w] = UInt16(clamping: Int(sw.cluster_index))
                            ws[w] = Float(sw.weight)
                            total += ws[w]
                        }
                        if total > 0 { for w in 0..<4 { ws[w] /= total } } else { ws[0] = 1 }
                    } else {
                        ws[0] = 1
                    }
                    boneIdx += ids
                    boneW += ws
                }
                perMaterial[mat, default: []].append(UInt32(positions.count - 1))
            }
        }
        guard !positions.isEmpty else { return nil }

        var sources = [SCNGeometrySource(vertices: positions), SCNGeometrySource(normals: normals)]
        if uvs.count == positions.count { sources.append(SCNGeometrySource(textureCoordinates: uvs)) }
        let keys = perMaterial.keys.sorted()
        let elements = keys.map { SCNGeometryElement(indices: perMaterial[$0]!, primitiveType: .triangles) }
        let geometry = SCNGeometry(sources: sources, elements: elements)
        geometry.materials = keys.map { k in
            let mats = list(mesh.materials)
            return material(k < mats.count ? mats[k] : nil, baseDir: baseDir)
        }
        let node = SCNNode(geometry: geometry)
        node.name = "fbx-mesh"

        if let skin, skin.pointee.clusters.count > 0 {
            var bones: [SCNNode] = []
            var inverse: [NSValue] = []
            for cp in list(skin.pointee.clusters) {
                let bone = cp.pointee.bone_node.flatMap { map[$0] } ?? SCNNode()
                bones.append(bone)
                inverse.append(NSValue(scnMatrix4: SCNMatrix4(matrix(cp.pointee.geometry_to_bone))))
            }
            let wData = boneW.withUnsafeBufferPointer { Data(buffer: $0) }
            let iData = boneIdx.withUnsafeBufferPointer { Data(buffer: $0) }
            let weights = SCNGeometrySource(data: wData, semantic: .boneWeights, vectorCount: positions.count,
                                            usesFloatComponents: true, componentsPerVector: 4, bytesPerComponent: 4,
                                            dataOffset: 0, dataStride: 16)
            let indices = SCNGeometrySource(data: iData, semantic: .boneIndices, vectorCount: positions.count,
                                            usesFloatComponents: false, componentsPerVector: 4, bytesPerComponent: 2,
                                            dataOffset: 0, dataStride: 8)
            let skinner = SCNSkinner(baseGeometry: geometry, bones: bones, boneInverseBindTransforms: inverse,
                                     boneWeights: weights, boneIndices: indices)
            // Joint matrices are bone-world × geometry→bone; evaluating them in the mesh node's own space makes
            // the final transform independent of where the mesh node sits in the hierarchy.
            skinner.skeleton = node
            node.skinner = skinner
        }
        return node
    }

    // MARK: - Materials

    private static func material(_ mp: UnsafeMutablePointer<ufbx_material>?, baseDir: URL) -> SCNMaterial {
        let m = SCNMaterial()
        m.lightingModel = .physicallyBased
        m.metalness.contents = 0.0
        m.roughness.contents = 0.75
        guard let mp else {
            m.diffuse.contents = UIColor(white: 0.8, alpha: 1)
            return m
        }
        let pbr = mp.pointee.pbr.base_color, fbx = mp.pointee.fbx.diffuse_color
        let tex = pbr.texture ?? fbx.texture
        if let tex, let img = image(tex, baseDir: baseDir) {
            m.diffuse.contents = img
        } else {
            let v = pbr.has_value ? pbr.value_vec4 : fbx.value_vec4
            let has = pbr.has_value || fbx.has_value
            m.diffuse.contents = has ? UIColor(red: CGFloat(v.x), green: CGFloat(v.y), blue: CGFloat(v.z), alpha: 1)
                                     : UIColor(white: 0.8, alpha: 1)
        }
        m.isDoubleSided = false
        return m
    }

    private static func image(_ tp: UnsafeMutablePointer<ufbx_texture>, baseDir: URL) -> UIImage? {
        let t = tp.pointee
        if t.content.size > 0, let data = t.content.data {
            return UIImage(data: Data(bytes: data, count: t.content.size))
        }
        let fm = FileManager.default
        var candidates: [URL] = []
        for s in [string(t.absolute_filename), string(t.filename)] where !s.isEmpty { candidates.append(URL(fileURLWithPath: s)) }
        let rel = string(t.relative_filename).replacingOccurrences(of: "\\", with: "/")
        if !rel.isEmpty {
            candidates.append(baseDir.appendingPathComponent(rel))
            candidates.append(baseDir.appendingPathComponent((rel as NSString).lastPathComponent))
        }
        for u in candidates where fm.fileExists(atPath: u.path) {
            if let img = UIImage(contentsOfFile: u.path) { return img }
        }
        return nil
    }

    // MARK: - Helpers

    private static func string(_ s: ufbx_string) -> String {
        guard let p = s.data, s.length > 0 else { return "" }
        return p.withMemoryRebound(to: UInt8.self, capacity: s.length) {
            String(decoding: UnsafeBufferPointer(start: $0, count: s.length), as: UTF8.self)
        }
    }

    private static func list<T>(_ l: (data: UnsafeMutablePointer<UnsafeMutablePointer<T>?>?, count: Int)) -> [UnsafeMutablePointer<T>] {
        guard let d = l.data else { return [] }
        return (0..<l.count).compactMap { d[$0] }
    }

    private static func list(_ l: ufbx_node_list) -> [UnsafeMutablePointer<ufbx_node>] { list((l.data, l.count)) }
    private static func list(_ l: ufbx_material_list) -> [UnsafeMutablePointer<ufbx_material>] { list((l.data, l.count)) }
    private static func list(_ l: ufbx_skin_cluster_list) -> [UnsafeMutablePointer<ufbx_skin_cluster>] { list((l.data, l.count)) }

    /// ufbx column-major 3×4 affine → simd 4×4.
    private static func matrix(_ m: ufbx_matrix) -> simd_float4x4 {
        simd_float4x4(columns: (
            SIMD4(Float(m.m00), Float(m.m10), Float(m.m20), 0),
            SIMD4(Float(m.m01), Float(m.m11), Float(m.m21), 0),
            SIMD4(Float(m.m02), Float(m.m12), Float(m.m22), 0),
            SIMD4(Float(m.m03), Float(m.m13), Float(m.m23), 1)
        ))
    }
}
