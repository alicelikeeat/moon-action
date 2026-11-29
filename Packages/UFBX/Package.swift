// swift-tools-version:5.9
import PackageDescription

// ufbx v0.21.2 (https://github.com/ufbx/ufbx, MIT / public domain) — single-file FBX loader, vendored unmodified.
let package = Package(
    name: "UFBX",
    platforms: [.iOS(.v16), .macOS(.v13)],
    products: [.library(name: "CUFBX", targets: ["CUFBX"])],
    targets: [
        .target(
            name: "CUFBX",
            path: "Sources/CUFBX",
            cSettings: [.unsafeFlags(["-w"])]
        ),
    ]
)
