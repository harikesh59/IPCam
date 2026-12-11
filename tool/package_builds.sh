#!/usr/bin/env bash
set -euo pipefail

# Build development installers; iOS remains unsigned and macOS is ad-hoc signed.
project_dir=$(cd "$(dirname "$0")/.." && pwd)
cd "$project_dir"
platform=${1:-all}
case "$platform" in
  android|macos|ios|all) ;;
  *) echo 'Usage: tool/package_builds.sh [android|macos|ios|all]' >&2; exit 64 ;;
esac
version=$(awk '/^version:/{split($2, parts, "+"); print parts[1]; exit}' pubspec.yaml)
[[ -n "$version" ]] || { echo 'Missing pubspec version' >&2; exit 1; }
out="$project_dir/dist"
mkdir -p "$out"
if command -v fvm >/dev/null 2>&1; then
  flutter_cmd=(fvm flutter)
else
  flutter_cmd=(flutter)
fi

if [[ "$platform" == android || "$platform" == all ]]; then
  "${flutter_cmd[@]}" build apk --release --split-per-abi
  for abi in armeabi-v7a arm64-v8a x86_64; do
    case "$abi" in armeabi-v7a) label=armv7 ;; arm64-v8a) label=arm64 ;; *) label=x86_64 ;; esac
    cp "build/app/outputs/flutter-apk/app-$abi-release.apk" "$out/IPCam-$version-android-$label.apk"
  done
fi

if [[ "$platform" == macos || "$platform" == all ]]; then
  "${flutter_cmd[@]}" build macos --release
  bundle=build/macos/Build/Products/Release/IPCam.app
  # Flutter may refresh App.framework after Xcode's incremental outer signing.
  codesign --force --sign - --preserve-metadata=entitlements,requirements,flags,runtime "$bundle"
  codesign --verify --deep --strict "$bundle"
  ditto -c -k --sequesterRsrc --keepParent "$bundle" "$out/IPCam-$version-macOS.zip"
fi

if [[ "$platform" == ios || "$platform" == all ]]; then
  "${flutter_cmd[@]}" build ios --release --no-codesign
  # A fresh staging directory prevents stale files entering the IPA.
  stage=$(mktemp -d "$project_dir/build/ios-package.XXXXXX")
  trap 'rm -rf "$stage"' EXIT
  mkdir -p "$stage/Payload"
  ditto build/ios/iphoneos/Runner.app "$stage/Payload/IPCam.app"
  ditto -c -k --keepParent "$stage/Payload" "$out/IPCam-$version-ios-unsigned.ipa"
  rm -rf "$stage"
  trap - EXIT
fi

shopt -s nullglob
artifacts=("$out/IPCam-$version-"*.apk "$out/IPCam-$version-"*.zip "$out/IPCam-$version-"*.ipa)
( cd "$out"; for artifact in "${artifacts[@]}"; do shasum -a 256 "$(basename "$artifact")"; done ) \
  > "$out/IPCam-$version-SHA256SUMS.txt"
printf 'Packaged %s build(s) in %s\n' "${#artifacts[@]}" "$out"
