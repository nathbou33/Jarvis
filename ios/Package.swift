// swift-tools-version:5.9
// Le moteur de Loop (sans interface) en paquet Swift, pour le tester partout :
// `swift test` sur Mac comme sur Linux. L'app iOS compile ces mêmes fichiers.
import PackageDescription

let package = Package(
    name: "LoopCore",
    platforms: [.iOS(.v17), .macOS(.v14)],
    products: [.library(name: "LoopCore", targets: ["LoopCore"])],
    targets: [
        .target(name: "LoopCore", path: "Loop/Core"),
        .testTarget(name: "LoopCoreTests", dependencies: ["LoopCore"], path: "Tests/LoopCoreTests"),
    ]
)
