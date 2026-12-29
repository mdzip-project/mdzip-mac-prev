# Milestone 3: the preview in MDZip Studio

In MDZip Studio since 1.11.0, released 2026-12-28:

- `scripts/build-quick-look.cjs` runs this repository's `scripts/build.sh` with Studio's bundle id and version (`HOST_BUNDLE_ID`, `HOST_VERSION`).
- electron-builder's `afterPack` hook, `scripts/add-quick-look.cjs`, puts the extension in `Contents/PlugIns` after the two architectures are merged and before the app is signed. electron-builder doesn't sign anything in that folder, so the extension keeps its signature and entitlements.
- `scripts/verify-mac-build.sh` compares the entitlements with the built extension's.
- Studio declares `org.mdzip.markdown`.
- The release and test workflows check out the commit of this repository recorded in Studio's `preview-versions.json`. After merging a change here, run `node scripts/preview-versions.mjs update` in Studio and commit the file, or the change won't ship. (1.11.0 was built from `main`, at the first commit recorded there.)

## Result (2026-12-27, macOS 27.3.1, Apple silicon)

A universal Studio 1.11.0 built on this Mac started, macOS registered its preview, and `qlmanage -p` showed `trip-plan.mdz`, `svg-links-test.mdz` and `sample.mkd` through Studio's copy.

**From a download, the same day:** Studio's **Mac build (test)** workflow built the app on GitHub. Kyle downloaded it with Brave, installed it over Studio 1.8.0 and allowed it with **Open Anyway**. macOS registered the preview once Studio had been opened, with the quarantine flag still on. Space on `sample.mkd` in Documents showed the document and its picture, and `trip-plan.mdz` looked right with Space and in Finder's preview pane.

## Not checked yet

- An Intel Mac.
