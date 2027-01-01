# Spotlight search

Spotlight and Finder's search find an `.mdz` file by the words inside it: the manifest's title, description, authors and keywords, and the text of every Markdown document in the archive. A result is the archive, not the document inside it. The Mac counterpart of mdzip-win-prev's `rust/search`, with the same limits.

`MDZip.mdimporter` is a Spotlight importer, in the app's `Contents/Library/Spotlight`.

- `Sources/MDZipSearch/SearchText.swift` finds the words.
- `Sources/MDZipImporter` gives them to Spotlight.
- `Sources/MDZipImporterPlugIn/PlugIn.c` is the plug-in's entry point, a COM object, as Spotlight expects.

## What it does

- **The archive is read in memory.** Nothing is extracted or written.
- **Left out:** the root `README.md` and `AGENTS.md`, which explain the format and would make every archive match the same words, and images kept in the text as `data:` addresses.
- **Limits:** 128 MB for a file, 1 MB for the manifest, 16 MB for a document (a longer one is left out) and 64 MB of text in all. A file it can't read is still found by its name.
- **Two types are listed,** `org.mdzip.mdz` and `com.ngsense.markdown-archive`, for the reason in [milestone-1.md](milestone-1.md).

- **Turned off** for one person, while `~/Library/Application Support/mdzip-studio/search-off` is there: the importer then gives no words. Studio's Help > System Integration makes the file and removes it, and runs `mdimport -r` on the importer, which has Spotlight read the files again.

## Why not the newer kind

macOS 12 brought a Spotlight import extension, `CSImportExtension`, which is an app extension like the preview. It was built first. macOS 27.3.1 registers it, and `mdimport -e` lists it, but Spotlight doesn't call it: files are imported "with no plugIn". Apple's own PDF files go through the older `PDF.mdimporter` too, although there is an extension for them.

## Trying it

`scripts/build.sh --dev`, as for the preview. Copy the app to `/Applications` and open it once. Some seconds later:

```bash
mdimport -L | grep MDZip          # Spotlight knows the importer
mdimport -t -d3 file.mdz          # what it gives for a file
mdfind -onlyin ~/folder someword
```

A folder whose name ends in `.noindex` isn't searched.

## Result (2026-12-31, macOS 27.3.1, Apple silicon)

From an ad-hoc signed app:

- A new file was found after 3 seconds, by words in any of its documents, its title, author and keywords. A deleted one was gone after 2.
- Files from before the importer were read again without being touched.
- A file with a 90 MB picture was found.
- Spotlight takes about 130,000 different words from one file, and not those after them. 8 million characters with fewer different words were found to the end.

Not checked: a downloaded copy, an Intel Mac, and macOS before 27.
