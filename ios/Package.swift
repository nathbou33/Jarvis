// swift-tools-version:5.9
// Le moteur de Boucle (sans interface) en paquet Swift, pour le tester partout :
// `swift test` sur Mac comme sur Linux. L'app iOS compile ces mêmes fichiers.
import PackageDescription

let package = Package(
    name: "BoucleCore",
    platforms: [.iOS(.v17), .macOS(.v14)],
    products: [.library(name: "BoucleCore", targets: ["BoucleCore"])],
    targets: [
        .target(name: "BoucleCore", path: "Boucle/Core"),
        .testTarget(name: "BoucleCoreTests", dependencies: ["BoucleCore"], path: "Tests/BoucleCoreTests"),
    ]
)
