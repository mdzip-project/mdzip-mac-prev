# Milestone 1: does an ad-hoc extension load from a downloaded copy?

**Yes: it loads and renders.** macOS ran the extension from a CI build downloaded with a browser, with its quarantine flag, after the app was allowed with **Open Anyway**. No Apple Developer ID was needed.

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

[CI run 1](https://github.com/mdzip-project/mdzip-mac-prev/actions/runs/52068369039), commit `3067f67`, tested by Kyle on 2026-12-26 on the same Mac.

| Step | Result |
|---|---|
| Downloaded with Brave and unzipped | App, extension and its binary all have the quarantine flag |
| Opened | Gatekeeper blocked it, then it was allowed. macOS ran it from a translocated path, as the app was still in `~/Downloads` |
| `pluginkit` | Registered, at its path in `~/Downloads`, without switching anything on |
| Space on an `.mdz` in Finder | Rendered: script ran, dark, type `com.ngsense.markdown-archive`, build `ci run 1` (Kyle's screenshot) |
| Finder's preview pane | Rendered, the same (the same screenshot) |
| After restarting the Mac | Still registered, and still launched by `qlmanage -p` |

The file's type was LoveMarkDown's, so listing only `org.mdzip.mdz` would have failed here.

### Still open

- **The `rendered` log line can't be relied on.** It's missing for the downloaded build, though the page was drawn with its script run. Why isn't known. A test in milestone 2 that a preview renders needs a better signal.
- **Not tested from `/Applications`,** where Studio is installed.

## What decides an .mdz file's type

An extension is only asked about the types it lists, and `.mdz` isn't always `org.mdzip.mdz`. On this Mac the LoveMarkDown app exports its own type for `.mdz`, `com.ngsense.markdown-archive`. Launch Services marks its declaration *trusted* and Studio's *untrusted*.

| Installed | Type of an `.mdz` file |
|---|---|
| LoveMarkDown, SoloMD, Studio | `com.ngsense.markdown-archive` |
| The same, and the local probe | `org.mdzip.mdz` |

So the winner can change with what's installed, and a preview that lists only `org.mdzip.mdz` can go unused without an error. The probe lists both. The real extension should too.

SoloMD also has a Quick Look extension, for Markdown files (`net.daringfireball.markdown`). In milestone 2 it will compete with ours on this Mac.

## How to repeat the test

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
