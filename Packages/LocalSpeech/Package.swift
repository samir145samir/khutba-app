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
            url: "https://github.com/ggml-org/llama.cpp/releases/download/b13700/llama-b13700-xcframework.zip",
            checksum: "f2c076ce7234e5fad575b4729ca7cdf2806021ca3c33f2e1c3090a84fdf040e1"),
        .target(name: "CSpeech", dependencies: ["llama"]),
    ]
)
