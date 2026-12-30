# Thumbnails

Finder shows an `.mdz` file as a small page with its title, and its author or page count, or as its cover image with the title below. The Mac counterpart of mdzip-win-prev's `thumbnail.rs`, with the same layout.

A second extension beside the preview, `MDZipThumbnails.appex`: a Quick Look Thumbnail Extension, `QLThumbnailProvider`. It can't be part of the preview's, since an extension has one extension point. It's native drawing, with no web view, so it starts fast and its only entitlement is the sandbox.

- `Sources/MDZipThumbnail/Page.swift` and `Text.swift` find what to show.
- `Thumbnail.swift` draws the page and `Cover.swift` the cover.
- `SVGCheck.swift` decides whether an SVG cover can be drawn.
- `Sources/MDZipThumbnailExtension` is the extension itself.

## What it does

- **The title** is the manifest's, or the entry point's first `# heading` as plain text, or the file name.
- **A cover** is any image macOS reads, or an SVG. A cover that can't be drawn is left out, and the plain page is shown.
- **A broken file,** one over 128 MB, or one with a manifest over 1 MB gets an error, and Finder shows the document icon.
- **Below 32 points** (`QLThumbnailMinimumDimension`), as in Finder's list view, macOS uses the document icon.
- **Two types are listed,** `org.mdzip.mdz` and `com.ngsense.markdown-archive`, for the reason in [milestone-1.md](milestone-1.md).

## SVG covers

macOS draws nearly all of SVG, unlike Windows: text, style sheets, masks, patterns and filters. It never loads anything from outside the file; an image that isn't in the file is drawn as a red cross, so such a cover is left out. It draws nothing inside a `switch`.

Nothing can stop a drawing that has started, and a small file can take minutes. Two things guard against that:

1. **`SVGCheck` adds up the work first,** counting each shape as often as it's drawn. Costs measured on a Mac mini M4 at 799 × 1024 pixels, for one use that covers the page:

   | What | Time |
   |---|---|
   | A plain shape | 0.005 ms |
   | A gradient | 1.7 ms |
   | A mask, or opacity on a group | 3 ms |
   | A blur | 5 to 11 ms |

2. **A cover gets three seconds.** Some costs can't be told beforehand: a filled path that crosses itself takes 0.2 s with 1,000 lines, 2.3 s with 2,000 and far longer with 4,000, while an ordinary traced drawing of the same length is quick. After three seconds Finder gets the plain page. Nothing can stop the drawing, but macOS suspends the extension as soon as it has no thumbnail to make, so it uses no processor time after that. Ending the process instead was tried, and loses thumbnails: it's suspended before it can end, and does so when the next request wakes it.

## The entry point

The binary must start in Foundation's `NSExtensionMain`, which `Package.swift` tells the linker. The preview calls `NSExtensionMain` from its `main.swift`, which works for an extension with a view. For one without, `NSExtensionMain` calls the binary's own entry point again, and the process crashes with its stack full.

## Trying it

`scripts/build.sh --dev`, as for the preview. Finder keeps thumbnails it has made: `qlmanage -r cache` clears them. `qlmanage -t` hangs over SSH; a few lines with `QLThumbnailGenerator`, which Finder uses, work there. A Mac that nobody is using sleeps between commands, which looks like a hang: keep it awake with `caffeinate -i -s`.

## Result (2026-12-29, macOS 27.3.1, Apple silicon)

69 sample files through `QLThumbnailGenerator`, from the extension in an ad-hoc signed app: half took 0.03 s or less, a 90-megapixel cover 1 s, and files made to be slow 3 s, without holding up the ones after them. The 6 broken ones got an error, and so the document icon.

## Not done yet

- MDZip Studio doesn't include it: `scripts/build-quick-look.cjs`, `add-quick-look.cjs` and `verify-mac-build.sh` there know only the preview.
- Not checked: a downloaded copy, an Intel Mac, and macOS before 27.
