#!/usr/bin/env bash
# Checks a built probe: both architectures, ad-hoc signatures, and the extension's entitlements.
set -euo pipefail
app="$1"
appex="$app/Contents/PlugIns/MDZipPreviewProbeExtension.appex"
fail() { echo "::error::$1"; exit 1; }

for bin in "$app/Contents/MacOS/MDZipPreviewProbe" "$appex/Contents/MacOS/MDZipPreviewProbeExtension"; do
  archs=" $(lipo -archs "$bin") "
  [[ "$archs" == *" arm64 "* && "$archs" == *" x86_64 "* ]] || fail "$bin isn't universal:$archs"
done
codesign --verify --deep --strict --verbose=2 "$app"
for bundle in "$app" "$appex"; do
  details="$(codesign -dv --verbose=4 "$bundle" 2>&1)"
  grep -q '^Signature=adhoc' <<<"$details" || fail "$bundle isn't ad-hoc signed"
done
entitlements="$(codesign -d --entitlements - --xml "$appex" 2>/dev/null | plutil -convert json -o - -)"
for key in com.apple.security.app-sandbox com.apple.security.network.client; do
  grep -q "\"$key\":true" <<<"$entitlements" || fail "The extension's signature lacks $key"
done
echo "Verified: universal, ad-hoc signed, extension entitlements present"
