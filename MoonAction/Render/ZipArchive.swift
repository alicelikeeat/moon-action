import Foundation
import Compression

/// Minimal ZIP reader (stored + deflate entries, 32-bit offsets) — enough to unpack model bundles such as
/// Tripo's FBX exports (model + texture images). iOS has no public unzip API, so this reads the central
/// directory and inflates entries with the Compression framework (raw DEFLATE).
enum ZipArchive {
    enum ZipError: LocalizedError {
        case notZip, unsupported(String), corrupt(String)
        var errorDescription: String? {
            switch self {
            case .notZip: return L10n.isZH ? "不是有效的 zip 文件" : "Not a valid zip file"
            case .unsupported(let s): return (L10n.isZH ? "不支持的 zip 格式：" : "Unsupported zip: ") + s
            case .corrupt(let s): return (L10n.isZH ? "zip 文件已损坏：" : "Corrupt zip: ") + s
            }
        }
    }

    /// Extracts every file entry under `dir` (directories are created; "__MACOSX" and "..":paths are skipped).
    /// Returns the extracted file URLs.
    @discardableResult
    static func extract(_ zip: URL, to dir: URL) throws -> [URL] {
        let data = try Data(contentsOf: zip, options: .mappedIfSafe)
        return try extract(data, to: dir)
    }

    static func extract(_ data: Data, to dir: URL) throws -> [URL] {
        let bytes = [UInt8](data)
        func u16(_ o: Int) -> Int { o + 1 < bytes.count ? Int(bytes[o]) | Int(bytes[o + 1]) << 8 : 0 }
        func u32(_ o: Int) -> Int { o + 3 < bytes.count ? u16(o) | u16(o + 2) << 16 : 0 }

        // End of central directory (scan back over a possible comment).
        guard bytes.count >= 22 else { throw ZipError.notZip }
        var eocd = -1
        var i = bytes.count - 22
        let stop = max(0, bytes.count - 22 - 65_535)
        while i >= stop {
            if bytes[i] == 0x50, bytes[i + 1] == 0x4B, bytes[i + 2] == 0x05, bytes[i + 3] == 0x06 { eocd = i; break }
            i -= 1
        }
        guard eocd >= 0 else { throw ZipError.notZip }
        let count = u16(eocd + 10)
        var p = u32(eocd + 16)
        if count == 0xFFFF || p == 0xFFFF_FFFF { throw ZipError.unsupported("ZIP64") }

        let fm = FileManager.default
        try fm.createDirectory(at: dir, withIntermediateDirectories: true)
        var out: [URL] = []
        for _ in 0..<count {
            guard u32(p) == 0x0201_4B50 else { throw ZipError.corrupt("central directory") }
            let flags = u16(p + 8)
            let method = u16(p + 10)
            let csize = u32(p + 20)
            let usize = u32(p + 24)
            let nameLen = u16(p + 28), extraLen = u16(p + 30), commentLen = u16(p + 32)
            let local = u32(p + 42)
            let nameBytes = Array(bytes[(p + 46)..<min(bytes.count, p + 46 + nameLen)])
            p += 46 + nameLen + extraLen + commentLen
            if flags & 1 != 0 { throw ZipError.unsupported(L10n.isZH ? "加密文件" : "encrypted entry") }

            var name = String(decoding: nameBytes, as: UTF8.self).replacingOccurrences(of: "\\", with: "/")
            while name.hasPrefix("/") { name.removeFirst() }
            if name.isEmpty || name.hasPrefix("__MACOSX") || name.split(separator: "/").contains("..") { continue }
            let target = dir.appendingPathComponent(name)
            if name.hasSuffix("/") {
                try fm.createDirectory(at: target, withIntermediateDirectories: true)
                continue
            }
            guard u32(local) == 0x0403_4B50 else { throw ZipError.corrupt("local header") }
            let start = local + 30 + u16(local + 26) + u16(local + 28)
            guard start + csize <= bytes.count else { throw ZipError.corrupt(name) }
            let payload = bytes[start..<(start + csize)]
            let content: Data
            switch method {
            case 0:
                content = Data(payload)
            case 8:
                content = try inflate(Array(payload), expected: usize, name: name)
            default:
                throw ZipError.unsupported("method \(method)")
            }
            try fm.createDirectory(at: target.deletingLastPathComponent(), withIntermediateDirectories: true)
            try content.write(to: target)
            out.append(target)
        }
        return out
    }

    private static func inflate(_ src: [UInt8], expected: Int, name: String) throws -> Data {
        if expected == 0 { return Data() }
        var dst = [UInt8](repeating: 0, count: expected)
        let n = src.withUnsafeBufferPointer { s in
            dst.withUnsafeMutableBufferPointer { d in
                compression_decode_buffer(d.baseAddress!, expected, s.baseAddress!, src.count, nil, COMPRESSION_ZLIB)
            }
        }
        guard n == expected else { throw ZipError.corrupt(name) }
        return Data(dst)
    }
}
