# Brief: a Quick Look preview for MDZip

For a Claude session working on this repository on Kyle's Mac. It starts with nothing from the Windows sessions that planned it, so this is what they knew. Check anything here before relying on it: it was written on 2026-12-24, from Windows, without a Mac to try things on.

## Kyle's rules

- **Nothing is extracted to a temporary folder.** Archive contents are read in memory and served to the web view from memory.
- **Pushing, opening pull requests, posting and releasing each need Kyle's explicit word,** one at a time. Work on a branch.
- **Commit messages end with** `Co-Authored-By: Claude Opus 5.5 <noreply@anthropic.com>` (or the trailer for the model doing the work).
- **No change to `mdzip-studio` without Kyle's word.** Studio changes come at milestone 3 and go through a pull request.

## The goal

When a Mac user presses Space on an `.mdz` or Markdown file in Finder, or selects it with Finder's preview pane open, they see it as MDZip Studio shows it: the same reading view, pictures included, light or dark with the system. The extension ships inside MDZip Studio for Mac, so installing Studio installs the preview.

## What exists already

### The Windows preview: mdzip-win-prev

The model for this one. Read its `README.md` and `docs/preview-handler-lessons.md`.

- A Rust DLL that Windows' preview host loads. It shows the preview in WebView2 (Edge's web view).
- **The page:** `web/build.mjs` bundles `@mdzip/editor` (2.8.0) into one `preview.js`, plus `mermaid.min.js`, which loads only for documents with a diagram. This repository should bundle the same package the same way, so both previews look alike and update together.
- **Serving from memory:** the page and the archive's files are served from memory on made-up `.invalid` origins, and every other request is refused, so a document can't reach the network. On the Mac, a `WKURLSchemeHandler` on a custom scheme does the same job.
- **What it shows:** document mode shows the entry point. Project mode shows the entry point, with each document opening from the file list or a link; they are never merged (MDZip spec §5.7.3). A manifest `mode` the spec doesn't define shows a message rather than falling back to document mode. A plain Markdown file's relative images come from its folder. The toolbar switches between the page (eye) and the source (#), and opens the archive's file list.
- **Lesson from 1.11.0:** the Windows preview passed every check that it loaded, then failed to render in Windows Sandbox. Test that the preview *renders*, on a clean machine, not only that it loads.

### mdzip-core-swift

Reads, writes and validates `.mdz` archives in Swift (0.2.1, macOS 12+, Swift Package Manager). It doesn't render Markdown. Use it to read the archive in the extension.

### MDZip Studio for Mac

What its build does today, from `package.json` (`build.mac`) and `.github/workflows/release.yml`:

- Electron, packed by electron-builder as a **universal** (arm64 and x86_64) `.dmg` and `.zip`.
- **Ad-hoc signed:** `identity: "-"`, `hardenedRuntime: false`, `notarize: false`, and `CSC_IDENTITY_AUTO_DISCOVERY=false` in CI. `scripts/verify-mac-build.sh` checks both architectures, `codesign --verify --deep --strict`, and `Signature=adhoc`.
- Built on GitHub's `macos-15` runner, in the `macos` job of the release workflow, which runs after the Linux job.
- **File types** (`extendInfo`):
  - Exports `org.mdzip.mdz` (conforms to `public.zip-archive` and `public.data`; extension `mdz`; MIME `application/vnd.mdzip+zip` and `application/vnd.mdzip`).
  - Imports `net.daringfireball.markdown` (conforms to `public.plain-text`) for `md` and `markdown` only. Studio on Windows also opens `.mdown`, `.mkdn`, `.mkd`, `.mdwn`, `.mdtxt` and `.mdtext`; the Mac declaration may need those added, in Studio, for the preview to claim them.
- **Distribution:** GitHub releases and a Homebrew cask (`mdzip-project/homebrew-mdzip`). The cask's caveats tell users that macOS blocks the first launch and how to choose **Open Anyway** in **System Settings → Privacy & Security**.

## What's known about Quick Look extensions

Found by searching, not tried:

- **It's a Quick Look Preview Extension** (`.appex`) with the extension point `com.apple.quicklook.preview`. Its `Info.plist` lists the file types it previews under `QLSupportedContentTypes`. The older `.qlgenerator` plugins no longer load in current macOS.
- **View-based or data-based:** a view-based extension (`QLPreviewingController` with `preparePreviewOfFile(at:completionHandler:)`) shows its own view, so it can hold a `WKWebView` running the reading view's script. A data-based one (`QLPreviewProvider`) returns finished HTML; check whether Quick Look runs scripts in it before choosing it. The reading view needs its script, so view-based is the likely choice.
- **It must be sandboxed:** `com.apple.security.app-sandbox`, or macOS refuses it ("plug-ins must be sandboxed").
- **A `WKWebView` in it needs `com.apple.security.network.client`,** even with no network use, or WebKit's processes crash.
- **Signing order:** sign the extension with its own entitlements first, then the app around it, without `--deep` (which re-signs nested code without its entitlements). Sign after anything that rewrites binaries, such as `strip`.
- **macOS finds it** only in an app at a real install location (such as `/Applications`), after the app has been opened once. It may then need switching on in **System Settings → General → Login Items & Extensions → Quick Look**, or with `pluginkit -e use -i <bundle id>`.
- **Diagnosing:** `pluginkit -mAvvv -p com.apple.quicklook.preview` lists the extensions macOS knows; `pluginkit -a <path to .appex>` adds one; `qlmanage -r` and `qlmanage -r cache` reset Quick Look; `log stream --predicate 'subsystem == "com.apple.quicklook"'` and `pkd` messages say why one was refused. A refused extension shows nothing in Finder.
- **Ad-hoc signing:** projects that ship ad-hoc extensions report them working on the Mac that built them ([lector-md](https://github.com/sms-ebarbeito/lector-md/issues/1), [mdviewer](https://github.com/cgrudzielanek/mdviewer)). None shows one working from a downloaded, quarantined copy built on another Mac ([chordsketch](https://github.com/koedame/chordsketch/issues/2288) says so). One reports needing `get-task-allow` with a temporary-exception entitlement ([mbr](https://github.com/zmre/mbr-markdown-browser/pull/301)). One reports that swapping between differently signed builds left a stale registration until logging out ([mbr](https://github.com/zmre/mbr-markdown-browser/pull/301)).
- **Risk in Studio:** electron-builder signs the app's nested code itself and may re-sign the extension without its entitlements, so macOS would refuse it without any error shown. Studio may need an `afterSign` step that signs the extension and then the app again, in the right order.

## Milestones

### 1. Does an ad-hoc extension load from a downloaded copy?

The question that decides the rest. Keep it small:

1. A minimal host app with a view-based preview extension for `org.mdzip.mdz` that shows a fixed page in a `WKWebView`, with the entitlements above.
2. Built and ad-hoc signed by a GitHub Actions workflow on `macos-15`, as Studio's would be, and uploaded as a zipped `.app` (a workflow artifact or a draft release).
3. On Kyle's Mac mini: download it **with a browser**, so it gets the quarantine flag as a user's copy does. Unzip, move it to `/Applications`, open it (and allow it with **Open Anyway**), then press Space on an `.mdz` in Finder.
4. Record what happened, step by step, with `pluginkit` output and any `log stream` messages, in `docs/milestone-1.md`.

If the page shows, go on. If it doesn't, find out why from the logs before concluding. If ad-hoc signing really can't work, the answer is an Apple Developer ID ($99 a year) and notarization: that's Kyle's decision, so stop and tell him.

### 2. The real preview

The extension shows `.mdz` and Markdown files with `@mdzip/editor`, matching the Windows preview's behaviour listed above, with tests. Build `preview.js` the way `mdzip-win-prev/web/build.mjs` does. Read archives in memory with mdzip-core-swift. Serve the page and the archive's files from memory with a `WKURLSchemeHandler`, refusing everything else.

### 3. Into MDZip Studio

On a Studio branch, with Kyle's word:
- The `macos` release job checks out `mdzip-mac-prev` and builds the extension (universal).
- electron-builder puts it in `Contents/PlugIns/`, and the signing order is fixed.
- `verify-mac-build.sh` checks the extension is there, signed with its entitlements.
- The Markdown file types are completed if needed.

Then test it as in milestone 1: a CI build, downloaded with a browser, on the Mac mini.

### 4. Documentation

This README, Studio's changelog, and mdzip.org's Studio pages (with Kyle's word for anything that publishes).
