#!/usr/bin/env bash
# Builds the milestone 1 probe: a universal, ad-hoc signed app with a Quick Look extension in it.
#
# Local builds get their own name and bundle id, so that one can't leave a registration behind
# that changes how the downloaded CI build behaves. CI sets PROBE_VARIANT=ci.
set -euo pipefail
cd "$(dirname "$0")"

variant="${PROBE_VARIANT:-local}"
case "$variant" in
  ci)    name="MDZip Preview Probe";       id="org.mdzip.quicklook-probe" ;;
  local) name="MDZip Preview Probe Local"; id="org.mdzip.quicklook-probe-local" ;;
  *) echo "PROBE_VARIANT must be ci or local" >&2; exit 1 ;;
esac
build="${PROBE_BUILD:-$variant $(date -u +%Y-%m-%dT%H:%M:%SZ)}"

out=build
app="$out/$name.app"
appex="$app/Contents/PlugIns/MDZipPreviewProbeExtension.appex"
rm -rf "$out"
mkdir -p "$out/obj" "$app/Contents/MacOS" "$appex/Contents/MacOS"

# compile <output> <swiftc arguments...>: one binary for both architectures.
compile() {
  local output="$1" arch slices=()
  shift
  for arch in arm64 x86_64; do
    local slice="$out/obj/$(basename "$output")-$arch"
    xcrun --sdk macosx swiftc -O -swift-version 5 -target "$arch-apple-macos12.0" -o "$slice" "$@"
    slices+=("$slice")
  done
  lipo -create "${slices[@]}" -output "$output"
}

compile "$app/Contents/MacOS/MDZipPreviewProbe" App/main.swift
# An extension has no main(): it starts in Foundation's NSExtensionMain.
compile "$appex/Contents/MacOS/MDZipPreviewProbeExtension" \
  -parse-as-library -application-extension -module-name MDZipPreviewProbeExtension \
  -Xlinker -e -Xlinker _NSExtensionMain Extension/PreviewViewController.swift

cp App/Info.plist "$app/Contents/Info.plist"
cp Extension/Info.plist "$appex/Contents/Info.plist"
plutil -replace CFBundleName -string "$name" "$app/Contents/Info.plist"
plutil -replace CFBundleIdentifier -string "$id" "$app/Contents/Info.plist"
plutil -replace CFBundleDisplayName -string "$name" "$appex/Contents/Info.plist"
plutil -replace CFBundleIdentifier -string "$id.preview" "$appex/Contents/Info.plist"
for plist in "$app/Contents/Info.plist" "$appex/Contents/Info.plist"; do
  plutil -replace MDZProbeBuild -string "$build" "$plist"
done

# The extension first, with its entitlements, then the app around it. Never --deep: that signs
# the extension again without them, and macOS then refuses it without saying so.
codesign --force --sign - --entitlements Extension/Extension.entitlements "$appex"
codesign --force --sign - "$app"

./verify.sh "$app"
# ditto keeps symlinks and permissions. Without extended attributes: some tools unzip those as
# "._" files inside the app, which breaks its signature.
ditto -c -k --norsrc --noextattr --keepParent "$app" "$out/MDZip-Preview-Probe-$variant.zip"
echo "Built $app"
