#!/bin/bash
# Builds LazyKit's scanner (lazy-scan-ffi) for iPhone, iPad and Mac as an XCFramework with its Swift bindings, into
# ios/.scratch/rust-scan-apple, where Package.swift reads them. The iPhone and arm64 Simulator slices link the ONNX Runtime
# xcframework that Vendor/onnxruntime brings (the crate's ort-linked route, which only has arm64 iOS targets); the arm64 Mac slice
# loads the ONNX Runtime library by path. Needs a Mac with Xcode and cargo (with the Apple targets in rustup).
#   rust_scan_apple.sh <path to the LazyKit checkout>
set -euo pipefail

ios="$(cd "$(dirname "$0")/.." && pwd)"
kit="$(cd "${1:?usage: rust_scan_apple.sh <LazyKit checkout>}" && pwd)"
out="$ios/.scratch/rust-scan-apple"

# A build is noted with the commit of the checkout, so one made from another commit, or from changes not committed, is made again.
state="$(git -C "$kit" rev-parse HEAD)"
if [ -n "$(git -C "$kit" status --porcelain -- rust)" ]; then state="$state-dirty-$(date +%s)"; fi
if [ "$(cat "$out/built-from" 2>/dev/null)" = "$state" ] && [ -d "$out/LazyScanFfi.xcframework" ]; then
  echo "rust-scan-apple is up to date ($state)"
  exit 0
fi

set -a
eval "$(bash "$kit/rust/scripts/build-env.sh")"
set +a

targets="aarch64-apple-ios aarch64-apple-ios-sim aarch64-apple-darwin"
rustup target add $targets
rm -rf "$out"
mkdir -p "$out/lib/ios" "$out/lib/sim" "$out/lib/macos" "$out/headers" "$out/Swift"
# The ONNX Runtime xcframework of the Microsoft.ML.OnnxRuntime package, which LazyKit's fetch script checks against its pinned
# digest. It is kept beside the build folder, which is cleared at every build, so the download is made once.
ort="$ios/.scratch/ort-ios"
bash "$kit/rust/lazy-scan-model/scripts/fetch.sh" "$ort" ios
cd "$kit/rust"
for target in $targets; do
  case "$target" in
    aarch64-apple-ios | aarch64-apple-ios-sim)
      ORT_IOS_XCFWK_LOCATION="$ort/ios/onnxruntime.xcframework" \
        cargo build --locked --release -p lazy-scan-ffi --no-default-features --features ort-linked --target "$target" ;;
    *)
      cargo build --locked --release -p lazy-scan-ffi --target "$target" ;;
  esac
done
release="${CARGO_TARGET_DIR:-$kit/rust/target}"
cp "$release/aarch64-apple-ios/release/liblazy_scan_ffi.a" "$out/lib/ios/"
cp "$release/aarch64-apple-ios-sim/release/liblazy_scan_ffi.a" "$out/lib/sim/"
cp "$release/aarch64-apple-darwin/release/liblazy_scan_ffi.a" "$out/lib/macos/"

cargo run --locked -q -p uniffi-bindgen -- generate --library "$release/aarch64-apple-darwin/release/liblazy_scan_ffi.dylib" --language swift --out-dir "$out/gen"
cp "$out/gen/lazy_scan_ffiFFI.h" "$out/headers/"
cp "$out/gen/lazy_scan_ffiFFI.modulemap" "$out/headers/module.modulemap"
cp "$out/gen/lazy_scan_ffi.swift" "$out/Swift/"
# The notices of the crates go into the app as a resource of the bindings target.
cp "$kit/THIRD-PARTY-NOTICES.txt" "$out/Swift/RUST-THIRD-PARTY-NOTICES.txt"
xcodebuild -create-xcframework \
  -library "$out/lib/ios/liblazy_scan_ffi.a" -headers "$out/headers" \
  -library "$out/lib/sim/liblazy_scan_ffi.a" -headers "$out/headers" \
  -library "$out/lib/macos/liblazy_scan_ffi.a" -headers "$out/headers" \
  -output "$out/LazyScanFfi.xcframework"
for lib in ios sim macos; do ls -l "$out/lib/$lib/liblazy_scan_ffi.a" | awk '{print $9, $5}'; done
du -sk "$out/LazyScanFfi.xcframework" | awk '{print "xcframework", $1 " KB"}'
echo "$state" > "$out/built-from"
