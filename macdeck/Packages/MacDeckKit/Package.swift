// swift-tools-version:5.7
import PackageDescription

let package = Package(
    name: "MacDeckKit",
    platforms: [
        .macOS(.v13),
        .iOS(.v16),
    ],
    products: [
        .library(name: "MacDeckKit", targets: ["MacDeckKit"]),
    ],
    targets: [
        .target(name: "MacDeckKit"),
        .testTarget(name: "MacDeckKitTests", dependencies: ["MacDeckKit"]),
    ],
    swiftLanguageVersions: [.v5]
)
