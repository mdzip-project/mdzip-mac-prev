# mdzip-mac-prev

MDZip previewer for the macOS Finder: a Quick Look extension that shows `.mdz` and Markdown files when you press Space, in Finder's preview pane and in column view.

**Status: milestone 1 in progress.** `probe/` is a test app that finds out whether macOS loads an ad-hoc signed Quick Look extension from a downloaded copy: see [docs/milestone-1.md](docs/milestone-1.md). The preview itself isn't started.

## What it will be

The Mac counterpart of [mdzip-win-prev](https://github.com/mdzip-project/mdzip-win-prev), the File Explorer preview handler.

- **A Quick Look Preview Extension** (`.appex`), written in Swift, that previews `.mdz` (document and project mode) and plain Markdown (`.md`, `.markdown` and the other Markdown extensions MDZip Studio opens).
- **The same reading view as MDZip Studio:** [`@mdzip/editor`](https://www.npmjs.com/package/@mdzip/editor), shown in a WebKit view, as the Windows preview does in WebView2. A preview looks as the document does in Studio.
- **Archives are read in memory** with [mdzip-core-swift](https://github.com/mdzip-project/mdzip-core-swift). Nothing is extracted to a temporary folder.
- **Shipped inside MDZip Studio for Mac.** Studio's release build checks this repository out, builds the extension and puts it in `MDZip Studio.app/Contents/PlugIns/`, as it does with the Windows preview. Installing Studio installs the preview; there's nothing to register.

## The open question

Studio's Mac app is ad-hoc signed, without an Apple Developer ID or notarization. Ad-hoc signed Quick Look extensions are known to load on the Mac that built them. Nobody we found has shown one loading from a copy built elsewhere and downloaded with a browser, which is how Studio reaches its users. The first milestone settles that before anything else is built: see [docs/brief.md](docs/brief.md).

## Documents

- [docs/setup.md](docs/setup.md): setting up a Mac to work on this, starting with the Claude desktop app.
- [docs/brief.md](docs/brief.md): the plan, the milestones and what's known so far. A Claude session working here starts by reading it.

## License

[Apache License 2.0](LICENSE)
