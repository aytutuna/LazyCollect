#!/bin/bash
# The Apple jobs, run on the MacBook by SharedKit's mac/run.sh (see mac/remote.sh for the environment).
#   mac_ci.sh <ios-kit|ios-app|test>
# test runs ios-kit and ios-app in turn.
set -euo pipefail

cd "$(dirname "$0")/.."
root=$PWD
job=${1:?usage: mac_ci.sh <job>}
. "$SHAREDKIT/mac/xcode.sh" 27.2

kit_build() {
  local sha
  sha=$(sed -n 's/^commit //p' "$root/ios/kit.pin" | tr -d '\r')
  [ -d "$root/kit/.git" ] || git clone -q https://github.com/aytutuna/LazyKit.git "$root/kit"
  git -C "$root/kit" fetch -q origin "$sha"
  git -C "$root/kit" checkout -q -f --detach "$sha"
  git -C "$root/kit" clean -fdq
  bash "$root/ios/scripts/rust_scan_apple.sh" "$root/kit"
}

ios_kit() {
  bash ios/scripts/fetch_docaligner.sh
  kit_build
  cd ios
  swift test --filter CollectKitTests
  bash ../kit/rust/lazy-scan-model/scripts/fetch.sh "$PWD/.scratch/ort-mac"
  LAZYKIT_ROOT=$root/kit LAZYCOLLECT_REQUIRE_SCANNER_DATA=1 swift test --filter CollectScanTests
  LAZYCOLLECT_REQUIRE_CORNER_MODEL=1 LAZYCOLLECT_ORT_LIBRARY=$root/ios/.scratch/ort-mac/libonnxruntime.dylib \
    swift test --filter CollectScanModelTests
  cd "$root"
}

ios_app() {
  udid=$(bash "$SHAREDKIT/mac/sim.sh" "Lazy Collect CI" "iPhone 17 Pro Max" 26.5)
  trap 'xcrun simctl shutdown "$udid" || true' EXIT
  xcrun simctl bootstatus "$udid" -b
  bash ios/scripts/fetch_docaligner.sh
  kit_build
  # The corner model through the linked ONNX Runtime, run as the package's tests, so before the app's project is written
  # (a project beside the package hides its schemes, so the one an earlier run left goes).
  rm -rf ios/LazyCollectiOS.xcodeproj
  (cd ios && TEST_RUNNER_LAZYCOLLECT_REQUIRE_CORNER_MODEL=1 xcodebuild test \
    -scheme LazyCollect-Package \
    -only-testing:CollectScanModelTests \
    -destination "platform=iOS Simulator,id=$udid" \
    -derivedDataPath "$root/.scratch/package-build" \
    CODE_SIGNING_ALLOWED=NO)
  xcodegen generate --spec ios/project.yml
  rm -rf "$root/.scratch/ios-tests.xcresult"
  xcodebuild test \
    -project ios/LazyCollectiOS.xcodeproj \
    -scheme LazyCollectiOS \
    -destination "platform=iOS Simulator,id=$udid" \
    -derivedDataPath "$root/.scratch/app-build" \
    -resultBundlePath "$root/.scratch/ios-tests.xcresult" \
    CODE_SIGN_IDENTITY=- CODE_SIGNING_REQUIRED=YES CODE_SIGNING_ALLOWED=YES
}

case $job in
  ios-kit) ios_kit ;;
  ios-app) ios_app ;;
  test) ios_kit; ios_app ;;
  *) echo "unknown job: $job" >&2; exit 2 ;;
esac
