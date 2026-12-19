// swift-tools-version:5.9
// La logique pure de Done (Done/Core), compilée seule pour ses tests : `swift test` depuis la racine.
// L'app se construit avec Done.xcodeproj ; ce paquet ne sert qu'aux tests et ne l'affecte pas.
import PackageDescription

let package = Package(
    name: "DoneCore",
    platforms: [.macOS(.v14)],
    targets: [
        .target(name: "DoneCore", path: "Done/Core"),
        .testTarget(name: "DoneCoreTests", dependencies: ["DoneCore"], path: "Tests/DoneCoreTests"),
    ]
)
