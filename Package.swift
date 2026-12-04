// swift-tools-version: 6.2
import PackageDescription

let package = Package(
    name: "Tidy",
    platforms: [.macOS(.v26)],
    targets: [
        .target(name: "TidyCore", resources: [.copy("Web")]),
        .executableTarget(name: "Tidy", dependencies: ["TidyCore"]),
        .testTarget(name: "TidyCoreTests", dependencies: ["TidyCore"]),
    ],
    swiftLanguageModes: [.v5]
)
