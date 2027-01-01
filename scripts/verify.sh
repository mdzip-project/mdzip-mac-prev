#!/usr/bin/env bash
# Checks built extensions and the Spotlight importer, alone or inside an app: universal, ad-hoc signed, with their
# entitlements and resources.
#
#   scripts/verify.sh <MDZipPreview.appex, MDZipThumbnails.appex or MDZip.mdimporter>...
set -euo pipefail

verify() {
  local appex="$1" name archs entitlements resources key file
  name="$(basename "${appex%.*}")"
  fail() { echo "::error::$name: $1"; exit 1; }

  archs=" $(lipo -archs "$appex/Contents/MacOS/$name") "
  [[ "$archs" == *" arm64 "* && "$archs" == *" x86_64 "* ]] || fail "It isn't universal:$archs"
  codesign --verify --strict "$appex" || fail "Its signature isn't valid"
  grep -q '^Signature=adhoc' <<<"$(codesign -dv --verbose=4 "$appex" 2>&1)" || fail "It isn't ad-hoc signed"
  if [[ "$appex" == *.mdimporter ]]; then
    grep -q ' _MDZipImporterFactory$' <<<"$(nm -gU "$appex/Contents/MacOS/$name")" || fail "It lacks its factory function"
    echo "Verified: $appex"
    return
  fi
  entitlements="$(codesign -d --entitlements - --xml "$appex" 2>/dev/null | plutil -convert json -o - -)"
  grep -q '"com.apple.security.app-sandbox":true' <<<"$entitlements" || fail "Its signature lacks com.apple.security.app-sandbox"
  case "$name" in
    MDZipPreview)
      resources=(preview.js mermaid.min.js math.min.js)
      grep -q '"com.apple.security.network.client":true' <<<"$entitlements" || fail "Its signature lacks com.apple.security.network.client"
      # Without it a Markdown file's pictures are missing.
      grep -q 'files.absolute-path.read-only' <<<"$entitlements" || fail "Its signature lacks its read-only exception"
      # Without it a clicked web link does nothing.
      grep -q '(allow lsopen)' <<<"$entitlements" || fail "Its signature lacks its exception for opening links"
      ;;
    MDZipThumbnails) resources=(mdz.png) ;;
    *) fail "Not one of our extensions" ;;
  esac
  for file in "${resources[@]}"; do
    [[ -s "$appex/Contents/Resources/$file" ]] || fail "It lacks $file"
  done
  echo "Verified: $appex"
}

[[ $# -gt 0 ]] || { echo "usage: $0 <extension>..." >&2; exit 1; }
for appex in "$@"; do verify "$appex"; done
