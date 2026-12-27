#!/usr/bin/env bash
# Builds the Quick Look extension: universal and ad-hoc signed, into build/MDZipPreview.appex.
#
#   scripts/build.sh          the extension, for an app whose bundle id is HOST_BUNDLE_ID
#                             (org.mdzip.studio unless set), with that app's version if
#                             HOST_VERSION is set
#   scripts/build.sh --dev    the same inside "MDZip Preview Dev.app", to try it without Studio
#
# An app that takes the extension must sign it first, with Extension/Extension.entitlements, and
# then itself, without --deep: --deep drops the extension's entitlements, and macOS then refuses
# it without saying so.
set -euo pipefail
cd "$(dirname "$0")/.."

dev=false
[[ "${1:-}" == --dev ]] && dev=true
host="${HOST_BUNDLE_ID:-org.mdzip.studio}"
$dev && host=org.mdzip.preview-dev
out=build
appex="$out/MDZipPreview.appex"
app="$out/MDZip Preview Dev.app"

rm -rf "$appex" "$app"
mkdir -p "$appex/Contents/MacOS" "$appex/Contents/Resources"
# A build folder for each architecture: some versions of SwiftPM put both in the same one.
build_slice() {
  swift build -c release --triple "$1-apple-macosx12.0" --scratch-path ".build/$1" --product MDZipPreviewExtension
}
build_slice arm64 & arm64=$!
build_slice x86_64 & x86_64=$!
wait "$arm64"
wait "$x86_64"
slices=()
for arch in arm64 x86_64; do
  slices+=("$(swift build -c release --triple "$arch-apple-macosx12.0" --scratch-path ".build/$arch" --show-bin-path)/MDZipPreviewExtension")
done
lipo -create "${slices[@]}" -output "$appex/Contents/MacOS/MDZipPreview"
strip -x "$appex/Contents/MacOS/MDZipPreview"
cp Extension/Info.plist "$appex/Contents/Info.plist"
plutil -replace CFBundleIdentifier -string "$host.preview" "$appex/Contents/Info.plist"
if [[ -n "${HOST_VERSION:-}" ]]; then
  # Where two copies of an app are installed, macOS takes the extension with the higher version.
  for key in CFBundleShortVersionString CFBundleVersion; do
    plutil -replace "$key" -string "$HOST_VERSION" "$appex/Contents/Info.plist"
  done
fi
cp Resources/preview.js Resources/mermaid.min.js "$appex/Contents/Resources/"
codesign --force --sign - --entitlements Extension/Extension.entitlements "$appex"
bundle="$appex"

if $dev; then
  mkdir -p "$app/Contents/MacOS" "$app/Contents/PlugIns"
  for arch in arm64 x86_64; do
    xcrun --sdk macosx swiftc -O -target "$arch-apple-macos12.0" -o "$out/devhost-$arch" DevHost/main.swift
  done
  lipo -create "$out"/devhost-{arm64,x86_64} -output "$app/Contents/MacOS/MDZipPreviewDevHost"
  rm "$out"/devhost-*
  cp DevHost/Info.plist "$app/Contents/Info.plist"
  mv "$appex" "$app/Contents/PlugIns/"
  codesign --force --sign - "$app"
  codesign --verify --deep --strict "$app"
  bundle="$app/Contents/PlugIns/MDZipPreview.appex"
fi
scripts/verify.sh "$bundle"
