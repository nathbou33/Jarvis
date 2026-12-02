// swift-tools-version:5.9
// Le moteur de Lacet (sans interface) en paquet Swift, pour le tester partout :
// `swift test` sur Mac comme sur Linux. L'app iOS compile ces mêmes fichiers.
import PackageDescription

let package = Package(
    name: "LacetCore",
    platforms: [.iOS(.v17), .macOS(.v14)],
    products: [.library(name: "LacetCore", targets: ["LacetCore"])],
    targets: [
        .target(name: "LacetCore", path: "Lacet/Core"),
        .testTarget(name: "LacetCoreTests", dependencies: ["LacetCore"], path: "Tests/LacetCoreTests"),
    ]
)
