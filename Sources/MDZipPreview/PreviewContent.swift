// One file's preview: its page and its bytes, held in memory. Nothing is extracted or written.
import Foundation
import MDZip

struct PreviewError: Error, Equatable {
    var message: String
}

struct PreviewContent {
    /// The page's path on the preview's origin.
    var documentPath: String
    var html: Data
    /// The file's bytes, for the page to fetch.
    var file: Data?
    /// Whether the page may load images and media from the file system (a Markdown file's folder).
    var hasFolder: Bool

    static func load(_ url: URL, origin: String, hasStudio: Bool = false) -> PreviewContent {
        let fileName = url.lastPathComponent
        do {
            let isArchive = Rules.pathExtension(fileName)?.lowercased() == "mdz"
            let bytes = try readCapped(url, max: isArchive ? Rules.maxArchiveBytes : Rules.maxMarkdownBytes)
            if isArchive { try checkArchive(bytes) }
            let config = Pages.Config(
                file: origin + Rules.filePath,
                fileName: isArchive ? fileName : Rules.markdownName(fileName),
                mermaid: origin + Rules.appPrefix + Rules.mermaidScript,
                math: origin + Rules.appPrefix + Rules.mathScript,
                openInStudio: hasStudio ? origin + Rules.openInStudioPath : nil)
            let html = Pages.shell(
                title: Rules.fileStem(fileName), config: config,
                script: origin + Rules.appPrefix + Rules.previewScript)
            return PreviewContent(
                documentPath: isArchive ? Rules.archiveDocumentPath : url.path,
                html: Data(html.utf8), file: bytes, hasFolder: !isArchive)
        } catch {
            let detail = (error as? PreviewError)?.message ?? "The file could not be read."
            return PreviewContent(
                documentPath: "/message.html",
                html: Data(Pages.message(heading: "Preview unavailable", detail: detail).utf8),
                file: nil, hasFolder: false)
        }
    }

    /// Follows symbolic links, as the Windows and Linux previews do.
    static func readCapped(_ link: URL, max: Int) throws -> Data {
        let url = link.resolvingSymlinksInPath()
        let values = try url.resourceValues(forKeys: [.isRegularFileKey, .fileSizeKey])
        guard values.isRegularFile == true else { throw PreviewError(message: "Not a file.") }
        if let size = values.fileSize, size > max { throw PreviewError(message: Rules.tooLargeMessage(max)) }
        let data = try Data(contentsOf: url)
        if data.count > max { throw PreviewError(message: Rules.tooLargeMessage(max)) }
        return data
    }

    static let noEntryPoint =
        "No unambiguous entry point found in the .mdz archive. The archive must contain an 'index.md', "
        + "a single root-level Markdown file, or a manifest.json with an 'entryPoint' field."

    /// The checks, and messages, of mdzip-win-prev's archive_check.rs. Document mode (the default)
    /// needs an entry point; a project needs none; any other mode is refused, never shown as a
    /// document.
    static func checkArchive(_ bytes: Data) throws {
        do {
            let archive = try MDZipArchive(data: bytes)
            guard try archive.mode() == .document else { return }
            do {
                _ = try archive.entryPoint()
            } catch {
                throw PreviewError(message: noEntryPoint)
            }
        } catch let error as MDZipError {
            throw PreviewError(
                message: error.code == .modeUnsupported ? unsupportedMode(in: bytes) : error.message)
        }
    }

    private static func unsupportedMode(in bytes: Data) -> String {
        let defined = "(\"document\" or \"project\", in lower case), so it can't be previewed."
        let manifest = try? MDZipArchive(data: bytes).data(at: "manifest.json")
        let object = manifest.flatMap { try? JSONSerialization.jsonObject(with: $0) } as? [String: Any]
        guard let mode = object?["mode"] as? String else {
            return "This archive's manifest declares a mode MDZip doesn't define \(defined)"
        }
        return "This archive's manifest declares mode \"\(mode)\", which isn't a mode MDZip defines \(defined)"
    }
}
