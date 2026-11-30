// swift-tools-version: 6.0
import PackageDescription
let package = Package(
    name: "Tatanda", platforms: [.iOS(.v17), .macOS(.v14)],
    products: [.library(name: "FoldCore", targets: ["FoldCore"])],
    targets: [.target(name: "FoldCore"), .testTarget(name: "FoldCoreTests", dependencies: ["FoldCore"])])
