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
            url: "https://github.com/samir145samir/khutba-app/releases/download/engine-b13700/llama-ios.zip",
            checksum: "9d0461f97a046e1b8d93aa548745a9e45fc22e11c2dfa4df70dcef65291438d3"),
        .target(name: "CSpeech", dependencies: ["llama"]),
    ]
)
