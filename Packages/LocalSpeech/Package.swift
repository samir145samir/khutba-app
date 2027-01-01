// swift-tools-version:5.9
import PackageDescription

// Speech recognition on the phone. CSpeech has one C file on top of llama.cpp
// (Arabic) and one on top of TinyASR (Turkish); the same files are compiled and
// measured on Linux (backend/lab/speech_cli.c and small_cli.c). clean.c takes
// echo out of the sound and needs no library (clean_cli.c).
let package = Package(
    name: "LocalSpeech",
    platforms: [.iOS(.v17), .macOS(.v14)],
    products: [.library(name: "LocalSpeech", targets: ["CSpeech"])],
    targets: [
        .binaryTarget(
            name: "llama",
            url: "https://github.com/samir145samir/khutba-app/releases/download/engine-b13700-2/llama-ios.zip",
            checksum: "8ee55a5a633cd6a54f9d60a5d90427aa608906b314ae8d633eea0793bfbfbb7f"),
        .binaryTarget(
            name: "tinyasr",
            url: "https://github.com/samir145samir/khutba-app/releases/download/small-engine-c2e03f2-1/small-engine-ios.zip",
            checksum: "8a15eef695f8bf2e455da73d12571d937eeb07535b001c7970deeb9c41885c4e"),
        .target(name: "CSpeech", dependencies: ["llama", "tinyasr"],
                // clean.c calculates a lot: without this it takes ten times as long in a debug build.
                cSettings: [.unsafeFlags(["-O3", "-fno-math-errno"])],
                linkerSettings: [.linkedLibrary("z"), .linkedFramework("Accelerate")]),
    ]
)
