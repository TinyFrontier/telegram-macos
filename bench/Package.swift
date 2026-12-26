// swift-tools-version:5.9
import PackageDescription
let package = Package(name: "Bench", platforms: [.macOS(.v10_13)], dependencies: [.package(path: "../packages/PlatformServices")],
    targets: [.executableTarget(name: "Bench", dependencies: [.product(name: "PlatformServices", package: "PlatformServices")])])
