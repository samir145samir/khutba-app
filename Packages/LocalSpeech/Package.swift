// swift-tools-version:5.9
import PackageDescription

// Speech recognition on the phone. CSpeech is one C file on top of llama.cpp;
// the same file is compiled and measured on Linux (backend/lab/speech_cli.c).
let package = Package(
    name: "LocalSpeech",
    platforms: [.iOS(.v17), .macOS(.v14)],
    products: [.library(name: "LocalSpeech", targets: ["CSpeech"])],
    targets: [
        .binaryTarget(
            name: "llama",
            url: "https://github.com/samir145samir/khutba-app/releases/download/engine-b13700-2/llama-ios.zip",
            checksum: "8ee55a5a633cd6a54f9d60a5d90427aa608906b314ae8d633eea0793bfbfbb7f"),
        .target(name: "CSpeech", dependencies: ["llama"]),
    ]
)
