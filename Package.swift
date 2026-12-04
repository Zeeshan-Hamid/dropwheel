// swift-tools-version: 6.2
import PackageDescription

let package = Package(
    name: "Tidy",
    platforms: [.macOS(.v26)],
    products: [
        .executable(name: "TidyApp", targets: ["Tidy"]),
        .executable(name: "tidy", targets: ["TidyCLIExecutable"]),
    ],
    targets: [
        .target(name: "TidyCore", resources: [.copy("Web")]),
        .executableTarget(name: "Tidy", dependencies: ["TidyCore"]),
        .target(name: "TidyCLI", dependencies: ["TidyCore"]),
        .executableTarget(name: "TidyCLIExecutable", dependencies: ["TidyCLI"]),
        .testTarget(name: "TidyCoreTests", dependencies: ["TidyCore"]),
        .testTarget(name: "TidyCLITests", dependencies: ["TidyCLI", "TidyCore"]),
    ],
    swiftLanguageModes: [.v5]
)
