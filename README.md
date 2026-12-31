# mdzip-mac-prev

MDZip previewer for the macOS Finder: a Quick Look extension that shows `.mdz` and Markdown files when you press Space, in Finder's preview pane and in column view.

**Status: released.** The preview is part of MDZip Studio for Mac since 1.11.0: see [docs/milestone-3.md](docs/milestone-3.md). Thumbnails for `.mdz` files are in its beta versions: see [docs/thumbnails.md](docs/thumbnails.md). Spotlight search inside them isn't in a release yet: see [docs/search.md](docs/search.md).

## What it will be

The Mac counterpart of [mdzip-win-prev](https://github.com/mdzip-project/mdzip-win-prev), the File Explorer preview handler.

- **A Quick Look Preview Extension** (`.appex`), written in Swift, that previews `.mdz` (document and project mode) and plain Markdown (`.md`, `.markdown` and the other Markdown extensions MDZip Studio opens).
- **A Quick Look Thumbnail Extension** beside it, which shows an `.mdz` file in Finder as a page with its title and author, or as its cover image.
- **A Spotlight importer** (`.mdimporter`), so that Spotlight and Finder's search find an `.mdz` file by the words inside it.
- **The same reading view as MDZip Studio:** [`@mdzip/editor`](https://www.npmjs.com/package/@mdzip/editor), shown in a WebKit view, as the Windows preview does in WebView2. A preview looks as the document does in Studio.
- **Archives are read in memory** with [mdzip-core-swift](https://github.com/mdzip-project/mdzip-core-swift). Nothing is extracted to a temporary folder.
- **Images from the web are never loaded.** Each one shows as a labeled box, and a bar at the top says why. Its link opens the file in MDZip Studio. On Windows and Linux a second link goes straight to saving the images in an `.mdz` file; macOS drops the arguments a sandboxed app passes, so here those words are plain text.
- **Shipped inside MDZip Studio for Mac.** Studio's release build checks this repository out, builds the extension and puts it in `MDZip Studio.app/Contents/PlugIns/` (the importer in `Contents/Library/Spotlight/`), as it does with the Windows preview. Installing Studio installs the preview; there's nothing to register.

## The first question, answered

Studio's Mac app is ad-hoc signed, without an Apple Developer ID or notarization. Ad-hoc signed Quick Look extensions are known to load on the Mac that built them. Nobody we found has shown one loading from a copy built elsewhere and downloaded with a browser, which is how Studio reaches its users. The first milestone tested it, and it works: see [docs/milestone-1.md](docs/milestone-1.md).

## Build and test

```bash
swift test
scripts/build.sh --dev
```

The second makes `build/MDZip Preview Dev.app`. Copy it to `/Applications`, open it once, then press Space on a file in Finder, or look at a folder of `.mdz` files as icons. After changing `web/`, run `npm ci && npm run build` there and commit `Resources/`.

## Documents

- [docs/setup.md](docs/setup.md): setting up a Mac to work on this, starting with the Claude desktop app.
- [docs/brief.md](docs/brief.md): the plan, the milestones and what's known so far. A Claude session working here starts by reading it.
- [docs/thumbnails.md](docs/thumbnails.md): how the thumbnails work.
- [docs/search.md](docs/search.md): how Spotlight search works.

## License

[Apache License 2.0](LICENSE)
