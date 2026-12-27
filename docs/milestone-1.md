# Milestone 1: does an ad-hoc extension load from a downloaded copy?

**Status: not answered yet.** The probe works when built on the same Mac. The test that decides it, a CI build downloaded with a browser, hasn't been run.

## The probe

`probe/` builds a small app with a view-based Quick Look extension, universal and ad-hoc signed. The extension shows a fixed page in a `WKWebView` and never opens the file. The page says whether its script ran, light or dark, the file's type and which build it is.

- `probe/build.sh` builds, signs and checks it, with `swiftc` and no Xcode project.
- Local builds are named "MDZip Preview Probe Local" and have their own bundle id, so they can't affect the test of the downloaded one.
- `.github/workflows/probe.yml` builds the one to download, on `macos-15`.

## Results

### Built on this Mac (2026-12-26, macOS 27.3.1, Apple silicon)

| Step | Result |
|---|---|
| `pluginkit -a` on the extension in the build folder | Refused. `pkd`: "plug-ins outside containing apps must be protected by SIP" |
| App copied to `/Applications` and opened | Registered, without switching anything on |
| `qlmanage -p` on `everyday/trip-plan.mdz` | Rendered. Log: `rendered: script ran, dark, 800x600` |

The page followed the system's dark appearance, so `colorScheme` may not need passing in.

Not checked here: Space in Finder, the preview pane, and what the page looks like on screen (this was read from the log).

### Built by CI, downloaded with a browser

Not run yet.

## What decides an .mdz file's type

An extension is only asked about the types it lists, and `.mdz` isn't always `org.mdzip.mdz`. On this Mac the LoveMarkDown app exports its own type for `.mdz`, `com.ngsense.markdown-archive`. Launch Services marks its declaration *trusted* and Studio's *untrusted*.

| Installed | Type of an `.mdz` file |
|---|---|
| LoveMarkDown, SoloMD, Studio | `com.ngsense.markdown-archive` |
| The same, and the local probe | `org.mdzip.mdz` |

So the winner can change with what's installed, and a preview that lists only `org.mdzip.mdz` can go unused without an error. The probe lists both. The real extension should too.

SoloMD also has a Quick Look extension, for Markdown files (`net.daringfireball.markdown`). In milestone 2 it will compete with ours on this Mac.

## The deciding test

1. In a browser, open the run of **Quick Look probe** under the repository's **Actions** tab and download **MDZip-Preview-Probe**.
2. Unzip it, and the zip inside it, by double-clicking in Finder.
3. Check that the app has the quarantine flag: `xattr -p com.apple.quarantine "MDZip Preview Probe.app"`.
4. Move it to `/Applications` in Finder and open it. When macOS blocks it, choose **System Settings → Privacy & Security → Open Anyway**.
5. Press Space on an `.mdz` file in Finder. Try the preview pane too.
6. Record what happened, with:

```bash
pluginkit -mAvvv -i org.mdzip.quicklook-probe.preview
log show --last 10m --style compact --predicate 'subsystem == "org.mdzip.quicklook-probe" OR (process == "pkd" AND eventMessage CONTAINS "mdzip")'
```
