# Milestone 3: the preview in MDZip Studio

On Studio's `quick-look-preview` branch:

- `scripts/build-quick-look.cjs` runs this repository's `scripts/build.sh` with Studio's bundle id and version (`HOST_BUNDLE_ID`, `HOST_VERSION`).
- electron-builder's `afterPack` hook, `scripts/add-quick-look.cjs`, puts the extension in `Contents/PlugIns` after the two architectures are merged and before the app is signed. electron-builder doesn't sign anything in that folder, so the extension keeps its signature and entitlements.
- `scripts/verify-mac-build.sh` compares the entitlements with the built extension's.
- Studio declares `org.mdzip.markdown`.
- The release and test workflows check out this repository's `main`.

## Result (2026-12-27, macOS 27.3.1, Apple silicon)

A universal Studio 1.11.0 built on this Mac started, macOS registered its preview, and `qlmanage -p` showed `trip-plan.mdz`, `svg-links-test.mdz` and `sample.mkd` through Studio's copy.

## Not checked yet

- Studio downloaded from a CI build, in Finder, with Gatekeeper's quarantine.
- Updating from a Studio without the preview.
- An Intel Mac.
