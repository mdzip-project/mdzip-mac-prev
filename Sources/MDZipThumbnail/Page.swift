// What a thumbnail shows: the title, a line with the author or the page count, and the cover image.
// A port of mdzip-win-prev's thumbnail.rs, so the two look alike. The archive is read in memory;
// nothing is extracted or written.
import Foundation
import MDZip

struct ThumbnailError: Error, Equatable {
    var message: String
}

public struct Page: Equatable {
    public var title = ""
    /// The author, and a project's page count.
    public var meta: String?
    /// The cover image's bytes, as stored.
    public var cover: Data?

    static let maxArchiveBytes = 128 * 1024 * 1024
    /// A longer entry point isn't searched for a title, and an archive with a longer manifest is
    /// refused.
    static let maxText: UInt64 = 1024 * 1024
    /// A larger cover image is left out.
    static let maxCover: UInt64 = 20 * 1024 * 1024

    /// Reads a file's page. An error means Finder should show the file type's icon.
    public static func read(_ link: URL) throws -> Page {
        let url = link.resolvingSymlinksInPath()
        let values = try url.resourceValues(forKeys: [.isRegularFileKey, .fileSizeKey])
        guard values.isRegularFile == true, let size = values.fileSize else {
            throw ThumbnailError(message: "not a file")
        }
        let tooLarge = ThumbnailError(message: "larger than \(maxArchiveBytes / (1024 * 1024)) MB")
        if size > maxArchiveBytes { throw tooLarge }
        let bytes = try Data(contentsOf: url)
        if bytes.count > maxArchiveBytes { throw tooLarge }
        return try describe(bytes, fileName: link.lastPathComponent)
    }

    /// `fileName` gives the title when the document has none.
    static func describe(_ bytes: Data, fileName: String) throws -> Page {
        let archive = try MDZipArchive(data: bytes)
        if let manifest = archive.entry(at: "manifest.json"), manifest.uncompressedSize > maxText {
            throw ThumbnailError(message: "manifest.json is larger than \(maxText / (1024 * 1024)) MB")
        }
        let manifest = try archive.manifest()
        func read(_ path: String, max: UInt64) -> Data? {
            guard let entry = archive.entry(at: path), entry.uncompressedSize <= max else { return nil }
            return try? archive.data(at: path)
        }

        var page = Page()
        page.title =
            manifest?.fields["title"]?.stringValue.flatMap(Text.oneLine)
            ?? (try? archive.entryPoint()).flatMap { read($0, max: maxText) }
                .flatMap { Text.firstHeading(String(decoding: $0, as: UTF8.self)) }
            ?? Text.oneLine(Text.fileStem(fileName)) ?? ""

        page.meta = manifest?.fields["author"].flatMap(author)
        if manifest?.mode == .project {
            let pages = archive.files.filter { Text.isMarkdown($0.path) && !Text.isSupportFile($0.path) }.count
            page.meta = [page.meta, pages == 1 ? "1 page" : "\(pages) pages"].compactMap { $0 }
                .joined(separator: " · ")
        }
        page.cover = manifest?.cover.flatMap { read($0, max: maxCover) }
        return page
    }

    /// The spec's author object, or a plain string, or a list of either.
    static func author(_ value: MDZipJSON) -> String? {
        if let name = value.stringValue { return Text.oneLine(name) }
        if let object = value.objectValue { return object["name"]?.stringValue.flatMap(Text.oneLine) }
        guard let authors = value.arrayValue else { return nil }
        return Text.oneLine(authors.filter { $0.arrayValue == nil }.compactMap(author).joined(separator: ", "))
    }
}
