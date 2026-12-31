#!/usr/bin/env bash
# small-engine.sh <commit> <zip to write>: TinyASR as an xcframework. Runs on
# Linux: the library needs nothing of Apple's to be built.
set -euo pipefail
COMMIT=$1 ZIP=$2 HERE=$(cd "$(dirname "$0")/../.." && pwd)
[[ "$COMMIT" =~ ^[0-9a-f]{40}$ ]]
W=$(mktemp -d)
git init -q "$W/src" && cd "$W/src"
git remote add origin https://github.com/dkaraush/tinyasr
git config remote.origin.promisor true && git config remote.origin.partialclonefilter blob:none
git sparse-checkout set --no-cone "/*" "!/models" "!/web"   # not the models of all languages
git fetch -q --depth 1 --filter=blob:none origin "$COMMIT" && git checkout -q FETCH_HEAD
git apply "$HERE/Packages/LocalSpeech/tinyasr-sure.patch"
export RUSTUP_TOOLCHAIN=1.100.1 IPHONEOS_DEPLOYMENT_TARGET=17.0
rustup toolchain install "$RUSTUP_TOOLCHAIN" --profile minimal
rustup target add aarch64-apple-ios aarch64-apple-ios-sim x86_64-apple-ios
export RUSTFLAGS="--remap-path-prefix=$W/src=tinyasr"
for T in aarch64-apple-ios aarch64-apple-ios-sim x86_64-apple-ios; do
  cargo rustc -q --release --target "$T" --features c-api --crate-type staticlib
done
X=$W/tinyasr.xcframework
mkdir -p "$X/ios-arm64/Headers" "$X/ios-arm64_x86_64-simulator/Headers"
cp target/aarch64-apple-ios/release/libtinyasr.a "$X/ios-arm64/"
# Both simulator parts in one file, as lipo does (Linux has none that reads them).
python3 - "$X/ios-arm64_x86_64-simulator/libtinyasr.a" target/x86_64-apple-ios/release/libtinyasr.a target/aarch64-apple-ios-sim/release/libtinyasr.a <<'P'
import struct, sys
parts = [(0x01000007, 3, open(sys.argv[2], "rb").read()), (0x0100000C, 0, open(sys.argv[3], "rb").read())]   # x86_64, arm64
head, body, at = struct.pack(">II", 0xCAFEBABE, len(parts)), b"", 8 + 20 * len(parts)
for cpu, sub, data in parts:
    pad = -at % 8
    head += struct.pack(">IIIII", cpu, sub, at + pad, len(data), 3)
    body += b"\0" * pad + data
    at += pad + len(data)
open(sys.argv[1], "wb").write(head + body)
P
for D in "$X"/*/Headers; do cp include/tinyasr.h "$D/"; done
cp LICENSE "$X/LICENSE"
python3 - "$X/Info.plist" <<'P'
import plistlib, sys
def part(name, archs, sim):
    d = dict(BinaryPath="libtinyasr.a", HeadersPath="Headers", LibraryIdentifier=name, LibraryPath="libtinyasr.a", SupportedArchitectures=archs, SupportedPlatform="ios")
    return d | ({"SupportedPlatformVariant": "simulator"} if sim else {})
plistlib.dump(dict(AvailableLibraries=[part("ios-arm64", ["arm64"], False), part("ios-arm64_x86_64-simulator", ["arm64", "x86_64"], True)],
                   CFBundlePackageType="XFWK", XCFrameworkFormatVersion="1.0"), open(sys.argv[1], "wb"))
P
# The same bytes every time.
find "$X" -exec touch -t 202601010000 {} +
rm -f "$ZIP"; cd "$W" && find tinyasr.xcframework -type f | LC_ALL=C sort | TZ=UTC zip -qX "$ZIP" -@
ls -la "$ZIP"; echo "CHECKSUM $(sha256sum "$ZIP" | cut -d' ' -f1)"
rm -rf "$W"
