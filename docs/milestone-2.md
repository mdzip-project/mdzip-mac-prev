# Milestone 2: the real preview

**Status: built and tested on this Mac, not yet looked at in Finder.** Previews `.mdz` (document and project mode) and Markdown with the same page as the Linux preview: `Resources/preview.js` and `mermaid.min.js` are byte for byte the same.

## How it works

| Part | What it does |
|---|---|
| `web/` | Bundles `@mdzip/editor` into `Resources/`. Copied from mdzip-linux-prev |
| `Sources/MDZipPreview/Rules.swift`, `Pages.swift` | What each URL serves, where the preview may navigate, the page. A port of mdzip-linux-prev's `core.js` |
| `PreviewContent.swift` | Reads the file into memory and checks an archive with mdzip-core-swift: mode and entry point, with the Windows preview's messages |
| `PreviewSchemeHandler.swift` | Serves the page, scripts, file and pictures from memory on `mdzip-preview://<random>`, and refuses the rest |
| `PreviewView.swift` | The web view. Links open in the default app |
| `Sources/MDZipPreviewExtension/` | The Quick Look extension: only a shell around the above |
| `DevHost/` | An app to try the extension without Studio |

`scripts/build.sh --dev` builds the development app. Copy it to `/Applications` and open it once. `scripts/build.sh` alone builds the extension for Studio.

## Tests

`swift test` shows real files in the real web view and reads back what the page holds: text, pictures' sizes, a diagram, project navigation, light and dark, error messages, and that a page can't reach the network or other files.

`MDZ_FILES` (paths, one a line) makes it show files of your own, and `MDZ_SNAPSHOTS` (a folder) saves each page as a PDF. Pictures can be missing from the PDFs: WebKit stops drawing a page that isn't on screen.

In Quick Look, the extension logs `shown`, `message` or `failed`:

```bash
log show --info --last 5m --style compact --predicate 'subsystem == "org.mdzip.preview"'
```

## Found out here

- **Quick Look gives the extension the previewed file and nothing else.** A Markdown file's pictures were refused (`deny file-read-data`) until the extension had the entitlement `com.apple.security.temporary-exception.files.absolute-path.read-only` for `/`. The extension still serves only images, style sheets, fonts and media.
- **The six rarer Markdown extensions need a type of their own.** macOS keeps one declaration of `net.daringfireball.markdown`, here another app's, so extensions added to ours are lost. `org.mdzip.markdown`, conforming to it, works for `.mdown`, `.mkdn`, `.mkd`, `.mdwn`, `.mdtxt` and `.mdtext`.
- **Another app's extension can win.** With SoloMD installed, `.md` and `.markdown` go to it. The user chooses in **System Settings → General → Login Items & Extensions → Quick Look**.

## For Studio (milestone 3)

- Declare `org.mdzip.markdown` as `DevHost/Info.plist` does, and add it to the Markdown document type.
- Sign the extension with `Extension/Extension.entitlements`, then the app, without `--deep`. Then run `scripts/verify.sh` on the extension inside the app.

## Not checked yet

- How it looks in Finder: Space, the preview pane and column view, with pictures.
- `.md` and `.markdown` through Quick Look, because of SoloMD. The tests cover both.
- That a clicked web link opens the browser from inside the sandbox.
- A Markdown file in Desktop, Documents or Downloads, which macOS protects separately: its pictures may be refused, or macOS may ask.
