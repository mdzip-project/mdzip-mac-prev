#!/usr/bin/env bash
# Checks a built extension, alone or inside an app: universal, ad-hoc signed, with its
# entitlements and scripts.
set -euo pipefail
appex="$1"
fail() { echo "::error::$1"; exit 1; }

archs=" $(lipo -archs "$appex/Contents/MacOS/MDZipPreview") "
[[ "$archs" == *" arm64 "* && "$archs" == *" x86_64 "* ]] || fail "The extension isn't universal:$archs"
codesign --verify --strict "$appex" || fail "The extension's signature isn't valid"
grep -q '^Signature=adhoc' <<<"$(codesign -dv --verbose=4 "$appex" 2>&1)" || fail "The extension isn't ad-hoc signed"
entitlements="$(codesign -d --entitlements - --xml "$appex" 2>/dev/null | plutil -convert json -o - -)"
for key in com.apple.security.app-sandbox com.apple.security.network.client; do
  grep -q "\"$key\":true" <<<"$entitlements" || fail "The extension's signature lacks $key"
done
# Without it a Markdown file's pictures are missing.
grep -q 'files.absolute-path.read-only' <<<"$entitlements" || fail "The extension's signature lacks its read-only exception"
# Without it a clicked web link does nothing.
grep -q '(allow lsopen)' <<<"$entitlements" || fail "The extension's signature lacks its exception for opening links"
for script in preview.js mermaid.min.js; do
  [[ -s "$appex/Contents/Resources/$script" ]] || fail "The extension lacks $script"
done
echo "Verified: $appex"
