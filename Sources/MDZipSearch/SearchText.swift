// What a search looks through: the manifest's title, description, authors and keywords, then every
// Markdown document. A port of mdzip-win-prev's rust/search/src/text.rs, so that the same words
// find a file on both. The archive is read in memory; nothing is extracted or written.
import Foundation
import MDZip

struct SearchError: Error, Equatable {
    var message: String
}

public struct SearchText: Equatable {
    public var title: String?
    public var about: String?
    public var authors: [String] = []
    public var keywords: [String] = []
    /// The documents' text, one after the other.
    public var text = ""

    /// A larger file is found by its name only.
    static let maxArchiveBytes = 128 * 1024 * 1024
    /// An archive with a longer manifest is refused.
    static let maxManifest: UInt64 = 1024 * 1024
    /// A longer document is left out.
    static let maxDocument: UInt64 = 16 * 1024 * 1024
    /// Once the documents have given this much, the rest are left out.
    static let maxTotal = 64 * 1024 * 1024

    public static func read(_ link: URL) throws -> SearchText {
        let url = link.resolvingSymlinksInPath()
        let values = try url.resourceValues(forKeys: [.isRegularFileKey, .fileSizeKey])
        guard values.isRegularFile == true, let size = values.fileSize else {
            throw SearchError(message: "not a file")
        }
        let tooLarge = SearchError(message: "larger than \(maxArchiveBytes / (1024 * 1024)) MB")
        if size > maxArchiveBytes { throw tooLarge }
        let bytes = try Data(contentsOf: url)
        if bytes.count > maxArchiveBytes { throw tooLarge }
        return try SearchText(bytes)
    }

    init(_ bytes: Data) throws {
        let archive = try MDZipArchive(data: bytes)
        if let manifest = archive.entry(at: "manifest.json"), manifest.uncompressedSize > Self.maxManifest {
            throw SearchError(message: "manifest.json is larger than \(Self.maxManifest / (1024 * 1024)) MB")
        }
        // Without a manifest that can be read, the documents are still searched.
        let fields = (try? archive.manifest())?.fields
        title = fields?["title"]?.stringValue
        about = fields?["description"]?.stringValue
        authors = ["author", "authors"].flatMap { Self.strings(fields?[$0]) }
        keywords = Self.strings(fields?["keywords"])

        var given = 0
        for file in archive.files where Self.isDocument(file.path) && file.uncompressedSize <= Self.maxDocument {
            if given >= Self.maxTotal { break }
            // A damaged document doesn't keep the others from being found.
            guard let data = try? archive.data(at: file.path) else { continue }
            given += data.count
            text += Self.searchable(String(decoding: data, as: UTF8.self))
            text += "\n"
        }
    }

    /// A string, an author's name, or a list of either.
    private static func strings(_ value: MDZipJSON?) -> [String] {
        func one(_ value: MDZipJSON) -> String? {
            value.stringValue ?? value.objectValue?["name"]?.stringValue
        }
        return (value?.arrayValue ?? value.map { [$0] } ?? []).compactMap(one).filter { !$0.isEmpty }
    }

    /// The archive's own README.md and AGENTS.md explain the format, and would make every archive
    /// match the same words.
    static func isDocument(_ path: String) -> Bool {
        let name = path.lowercased()
        return (name.hasSuffix(".md") || name.hasSuffix(".markdown")) && name != "readme.md" && name != "agents.md"
    }

    /// Markdown without the images kept in the text (`data:`), which are thousands of letters that
    /// mean nothing, and without the underscores around a word: `_lighthouse_` would be a word of
    /// its own.
    static func searchable(_ markdown: String) -> String {
        let source = Array(markdown.utf8)
        var out = [UInt8]()
        out.reserveCapacity(source.count)
        // Bytes above ASCII are parts of letters, or of signs that can be taken for one.
        func isWord(_ byte: UInt8) -> Bool {
            byte >= 0x80 || (0x30...0x39).contains(byte) || (0x41...0x5A).contains(byte) || (0x61...0x7A).contains(byte)
        }
        let space = UInt8(ascii: " ")
        var at = 0
        var previous = space
        while at < source.count {
            let byte = source[at]
            if byte == UInt8(ascii: "d"), !isWord(previous), let end = dataURI(source, at) {
                out.append(space)
                previous = space
                at = end
                continue
            }
            let keep: Bool
            switch byte {
            case UInt8(ascii: "_"): keep = isWord(previous) && at + 1 < source.count && isWord(source[at + 1])
            case 0x09, 0x0A, 0x0D: keep = true
            default: keep = byte >= 0x20 && byte != 0x7F
            }
            out.append(keep ? byte : space)
            previous = byte
            at += 1
        }
        return String(decoding: out, as: UTF8.self)
    }

    /// The end of the base64 `data:` address that starts at `start`.
    private static func dataURI(_ source: [UInt8], _ start: Int) -> Int? {
        guard source[start...].starts(with: "data:".utf8) else { return nil }
        let mark = Array(";base64,".utf8)
        let head = source[start..<min(source.count, start + 100)]
        guard let found = head.indices.first(where: { head[$0...].starts(with: mark) }),
            !head[..<found].contains(where: { [0x09, 0x0A, 0x0D, 0x20].contains($0) })
        else { return nil }
        let isData = { (byte: UInt8) in
            (0x30...0x39).contains(byte) || (0x41...0x5A).contains(byte) || (0x61...0x7A).contains(byte)
                || "+/=%-_".utf8.contains(byte)
        }
        return source[(found + mark.count)...].firstIndex { !isData($0) } ?? source.count
    }
}
