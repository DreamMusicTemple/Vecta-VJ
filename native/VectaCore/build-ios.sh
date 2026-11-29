#!/usr/bin/env bash
# Builds libvecta_core for iPad devices and the iOS simulator, then packages an
# XCFramework the Xcode project links against. Run on a Mac with Xcode and rustup.
set -euo pipefail
cd "$(dirname "$0")"

rustup target add aarch64-apple-ios aarch64-apple-ios-sim >/dev/null

export IPHONEOS_DEPLOYMENT_TARGET=16.0
cargo build --release --target aarch64-apple-ios
cargo build --release --target aarch64-apple-ios-sim

OUT=../Frameworks/VectaCore.xcframework
rm -rf "$OUT"
mkdir -p ../Frameworks
xcodebuild -create-xcframework \
  -library target/aarch64-apple-ios/release/libvecta_core.a -headers include \
  -library target/aarch64-apple-ios-sim/release/libvecta_core.a -headers include \
  -output "$OUT"
echo "Built $OUT"
