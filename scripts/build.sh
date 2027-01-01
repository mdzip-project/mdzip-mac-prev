#!/usr/bin/env bash
# Builds the two Quick Look extensions, universal and ad-hoc signed: the preview in
# build/MDZipPreview.appex and the thumbnails in build/MDZipThumbnails.appex. Then Spotlight's
# importer, in build/MDZip.mdimporter.
#
#   scripts/build.sh          the extensions, for an app whose bundle id is HOST_BUNDLE_ID
#                             (org.mdzip.studio unless set), with that app's version if
#                             HOST_VERSION is set
#   scripts/build.sh --dev    the same inside "MDZip Preview Dev.app", to try them without Studio
#
# An app that takes them must sign each first, with Extension/Extension.entitlements or
# ThumbnailExtension/Extension.entitlements, and then itself, without --deep: --deep drops the
# extensions' entitlements, and macOS then refuses them without saying so. The extensions go in the
# app's Contents/PlugIns, and the importer in Contents/Library/Spotlight.
set -euo pipefail
cd "$(dirname "$0")/.."

dev=false
[[ "${1:-}" == --dev ]] && dev=true
host="${HOST_BUNDLE_ID:-org.mdzip.studio}"
$dev && host=org.mdzip.preview-dev
out=build
app="$out/MDZip Preview Dev.app"

rm -rf "$out"/MDZip{Preview,Thumbnails}.appex "$out/MDZip.mdimporter" "$app"
# A build folder for each architecture: some versions of SwiftPM put both in the same one.
build_slice() {
  for product in MDZipPreviewExtension MDZipThumbnailExtension MDZipSpotlight; do
    swift build -c release --triple "$1-apple-macosx12.0" --scratch-path ".build/$1" --product "$product"
  done
}
build_slice arm64 & arm64=$!
build_slice x86_64 & x86_64=$!
wait "$arm64"
wait "$x86_64"

# bundle <name.appex> <product> <folder with its Info.plist and entitlements> <id suffix> <resources...>
bundle() {
  local appex="$out/$1" product="$2" source="$3" suffix="$4" slices=() arch key
  local binary="$appex/Contents/MacOS/${1%.*}" sign=(--force --sign -)
  shift 4
  mkdir -p "$appex/Contents/MacOS" "$appex/Contents/Resources"
  for arch in arm64 x86_64; do
    slices+=("$(swift build -c release --triple "$arch-apple-macosx12.0" --scratch-path ".build/$arch" --show-bin-path)/$product")
  done
  lipo -create "${slices[@]}" -output "$binary"
  strip -x "$binary"
  cp "$source/Info.plist" "$appex/Contents/Info.plist"
  plutil -replace CFBundleIdentifier -string "$host.$suffix" "$appex/Contents/Info.plist"
  if [[ -n "${HOST_VERSION:-}" ]]; then
    # Where two copies of an app are installed, macOS takes the extension with the higher version.
    for key in CFBundleShortVersionString CFBundleVersion; do
      plutil -replace "$key" -string "$HOST_VERSION" "$appex/Contents/Info.plist"
    done
  fi
  [[ $# -eq 0 ]] || cp "$@" "$appex/Contents/Resources/"
  [[ ! -f "$source/Extension.entitlements" ]] || sign+=(--entitlements "$source/Extension.entitlements")
  codesign "${sign[@]}" "$appex"
}
bundle MDZipPreview.appex MDZipPreviewExtension Extension preview Resources/preview.js Resources/mermaid.min.js Resources/math.min.js
bundle MDZipThumbnails.appex MDZipThumbnailExtension ThumbnailExtension thumbnails Resources/mdz.png
bundle MDZip.mdimporter libMDZipSpotlight.dylib Importer importer
folder="$out" importer="$out/MDZip.mdimporter"

if $dev; then
  mkdir -p "$app/Contents/MacOS" "$app/Contents/PlugIns" "$app/Contents/Library/Spotlight"
  for arch in arm64 x86_64; do
    xcrun --sdk macosx swiftc -O -target "$arch-apple-macos12.0" -o "$out/devhost-$arch" DevHost/main.swift
  done
  lipo -create "$out"/devhost-{arm64,x86_64} -output "$app/Contents/MacOS/MDZipPreviewDevHost"
  rm "$out"/devhost-*
  cp DevHost/Info.plist "$app/Contents/Info.plist"
  folder="$app/Contents/PlugIns"
  mv "$out"/MDZip{Preview,Thumbnails}.appex "$folder/"
  importer="$app/Contents/Library/Spotlight/MDZip.mdimporter"
  mv "$out/MDZip.mdimporter" "$importer"
  codesign --force --sign - "$app"
  codesign --verify --deep --strict "$app"
fi
scripts/verify.sh "$folder"/MDZip{Preview,Thumbnails}.appex "$importer"
