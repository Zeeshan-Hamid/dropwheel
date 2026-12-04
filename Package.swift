// swift-tools-version: 6.2
import PackageDescription

let package = Package(
    name: "Tidy",
    platforms: [.macOS(.v26)],
    products: [
        .executable(name: "TidyApp", targets: ["Tidy"]),
        .executable(name: "tidy", targets: ["tidy-cli"]),
    ],
    targets: [
        .target(name: "TidyCore", resources: [.copy("Web")]),
        .executableTarget(name: "Tidy", dependencies: ["TidyCore"]),
        .executableTarget(name: "tidy-cli", dependencies: ["TidyCore"]),
        .testTarget(name: "TidyCoreTests", dependencies: ["TidyCore"]),
    ],
    swiftLanguageModes: [.v5]
)
