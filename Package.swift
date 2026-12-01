// swift-tools-version:5.9
// Test harness for 여기 (Yeogi)'s pure (Foundation-only) logic. The app target compiles the same
// source files directly; this package only exists so `swift test` can exercise them.
import PackageDescription

let package = Package(
    name: "YeogiCore",
    platforms: [.macOS(.v13)],
    targets: [
        .target(
            name: "YeogiCore",
            path: "Yeogi/Models",
            exclude: ["AppModels.swift"],
            sources: ["SelectionModel.swift", "MovePlanner.swift", "GridNavigation.swift"]
        ),
        .testTarget(
            name: "YeogiCoreTests",
            dependencies: ["YeogiCore"],
            path: "Tests/YeogiCoreTests"
        )
    ]
)
