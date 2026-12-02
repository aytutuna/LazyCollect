// swift-tools-version: 6.0
import PackageDescription

// CollectKit is the app's side of the Worker's API in plain Foundation, so the Mac runners can test it.
// CollectScan is the scanner's page store and PDF and its calls into the Rust scanner (finding the page, perspective, filters),
// as in Lazy Send's LazySendScan; CollectScanModel holds its corner model (DocAligner's FastViT-T8) and gives the scanner its
// bytes. The Rust core, LazyKit's lazy-scan-ffi (scripts/rust_scan_apple.sh builds it from the commit in kit.pin), runs the model
// on ONNX Runtime (MIT) with Core ML in front on the iPhone, where it links the copy kept in Vendor/onnxruntime; on the Mac it
// loads the library by path. CollectApp holds the iPhone's views (every file is wrapped in `#if os(iOS)`);
// project.yml starts it from a thin app target. The code stays in the Swift 5 language mode.
let package = Package(
    name: "LazyCollect",
    platforms: [.macOS(.v14), .iOS(.v18)],
    products: [
        .library(name: "CollectKit", targets: ["CollectKit"]),
        .library(name: "CollectApp", targets: ["CollectApp"]),
    ],
    dependencies: [
        .package(path: "Vendor/onnxruntime"),
    ],
    targets: [
        .target(name: "CollectKit", path: "Sources/CollectKit"),
        .binaryTarget(name: "lazy_scan_ffiFFI", path: ".scratch/rust-scan-apple/LazyScanFfi.xcframework"),
        .target(
            name: "LazyScanFfi",
            dependencies: ["lazy_scan_ffiFFI", .product(name: "onnxruntime", package: "onnxruntime", condition: .when(platforms: [.iOS]))],
            path: ".scratch/rust-scan-apple/Swift",
            resources: [.copy("RUST-THIRD-PARTY-NOTICES.txt")],
            linkerSettings: [.linkedLibrary("c++"), .linkedFramework("CoreML", .when(platforms: [.iOS]))]
        ),
        .target(name: "CollectScan", dependencies: ["LazyScanFfi"], path: "Sources/CollectScan"),
        .target(
            name: "CollectScanModel",
            dependencies: ["CollectScan"],
            path: "Sources/CollectScanModel",
            // The model (scripts/fetch_docaligner.sh); the folder holds only the licences until it is fetched.
            resources: [.copy("Models")]
        ),
        .target(name: "CollectApp", dependencies: ["CollectKit", "CollectScan", "CollectScanModel"], path: "Sources/CollectApp"),
        .testTarget(name: "CollectKitTests", dependencies: ["CollectKit"], path: "Tests/CollectKitTests"),
        .testTarget(name: "CollectScanTests", dependencies: ["CollectScan"], path: "Tests/CollectScanTests"),
        // The corner model on the page photos in Tests/CollectScanModelTests/Fixtures/Pages; skipped where it was not fetched.
        .testTarget(
            name: "CollectScanModelTests",
            dependencies: ["CollectScan", "CollectScanModel"],
            path: "Tests/CollectScanModelTests",
            exclude: ["Fixtures"]
        ),
    ],
    swiftLanguageModes: [.v5]
)
