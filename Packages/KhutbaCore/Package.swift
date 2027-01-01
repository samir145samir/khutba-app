// swift-tools-version:5.9
import PackageDescription

let package = Package(
    name: "KhutbaCore",
    platforms: [.iOS(.v17), .macOS(.v14)],
    products: [
        .library(name: "KhutbaCore", targets: ["KhutbaCore"])
    ],
    targets: [
        .target(
            name: "KhutbaCore",
            resources: [.copy("Resources/quran.json"), .copy("Resources/formulas.json"), .copy("Resources/hadiths.json"), .copy("Resources/translations")]
        ),
        .testTarget(
            name: "KhutbaCoreTests",
            dependencies: ["KhutbaCore"],
            resources: [.copy("search-cases.json")]
        )
    ]
)
