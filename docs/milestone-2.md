# Milestone 2: the real preview

**Status: built and tested on this Mac, in Finder too.** Previews `.mdz` (document and project mode) and Markdown with the Linux preview's page, `web/link-hint.mjs` included.

## How it works

| Part | What it does |
|---|---|
| `web/` | Bundles `@mdzip/editor` into `Resources/`. The same as mdzip-linux-prev's. `link-hint.mjs` is the highlight and address of the link under the mouse |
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
- **The sandbox stops links from opening.** A clicked web link did nothing (`deny lsopen`), and `NSExtensionContext.open` returns false. `NSWorkspace.open` works with the entitlement `com.apple.security.temporary-exception.sbpl` set to `(allow lsopen)`. Only clicked `http`, `https` and `mailto` links are opened. Kyle has checked it with real clicks.
- **The mouse stays an arrow over links.** In Quick Look the window under the mouse is Finder's, and macOS drops a cursor the extension sets: tried with `NSCursor.set()` on each mouse move, in the Space window and the preview pane, and `NSCursor.currentSystem` never changed. Instead, `web/link-hint.mjs` highlights the link and shows its address in the page's bottom corner.
- **The six rarer Markdown extensions need a type of their own.** macOS keeps one declaration of `net.daringfireball.markdown`, here another app's, so extensions added to ours are lost. `org.mdzip.markdown`, conforming to it, works for `.mdown`, `.mkdn`, `.mkd`, `.mdwn`, `.mdtxt` and `.mdtext`.
- **Another app's extension can win.** With SoloMD installed, `.md` and `.markdown` go to it. The user chooses in **System Settings → General → Login Items & Extensions → Quick Look**.

## For Studio (milestone 3)

- Declare `org.mdzip.markdown` as `DevHost/Info.plist` does, and add it to the Markdown document type.
- Sign the extension with `Extension/Extension.entitlements`, then the app, without `--deep`. Then run `scripts/verify.sh` on the extension inside the app.

## Not checked yet

- A symbolic link to a file, in Finder. The preview follows links (tested), but `qlmanage -p` on a link never starts the extension.
- Column view in Finder. Kyle has seen Space and the preview pane, with pictures.
- `.md` and `.markdown` through Quick Look, because of SoloMD. The tests cover both.
- A Markdown file in Desktop or Downloads, which macOS protects separately: its pictures may be refused, or macOS may ask. In Documents, Kyle saw the picture, and macOS didn't ask (2026-12-27, macOS 27.3.1).
