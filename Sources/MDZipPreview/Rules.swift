// The preview's rules: what each URL of a preview serves, which paths of a Markdown file's folder
// may be read, and where the preview may navigate. A port of mdzip-linux-prev's core.js.
import Foundation

public enum Rules {
    public static let scheme = "mdzip-preview"

    /// The extension's own files are under this path of every preview. No real folder can be
    /// reached through it.
    public static let appPrefix = "/.mdzip-preview/"
    public static let filePath = appPrefix + "file"
    public static let previewScript = "preview.js"
    public static let mermaidScript = "mermaid.min.js"
    public static let mathScript = "math.min.js"
    /// Where the web images bar's link goes. Nothing is served there: the view cancels the move and
    /// opens the file in MDZip Studio.
    static let openInStudioPath = appPrefix + "open-in-studio"

    /// The page of an archive. A Markdown file's page is at the file's own path, so its relative
    /// images resolve against its folder.
    public static let archiveDocumentPath = "/preview.html"

    public static let maxArchiveBytes = 128 * 1024 * 1024
    public static let maxMarkdownBytes = 16 * 1024 * 1024
    public static let maxAssetBytes = 64 * 1024 * 1024

    /// 'self' is this preview's own origin: mdzip-preview://<its random host>.
    public static let contentSecurityPolicy = [
        "default-src 'none'",
        "script-src 'self'",
        "style-src 'self' 'unsafe-inline'",
        "img-src 'self' data: blob:",
        "font-src 'self' data:",
        "media-src 'self' blob:",
        "connect-src 'self'",
        "worker-src 'none'",
        "object-src 'none'",
        "frame-src 'none'",
        "form-action 'none'",
        "base-uri 'none'",
    ].joined(separator: "; ")

    static let assetTypes = [
        "png": "image/png", "jpg": "image/jpeg", "jpeg": "image/jpeg", "gif": "image/gif",
        "webp": "image/webp", "avif": "image/avif", "bmp": "image/bmp", "ico": "image/x-icon",
        "svg": "image/svg+xml", "css": "text/css", "woff": "font/woff", "woff2": "font/woff2",
        "ttf": "font/ttf", "otf": "font/otf", "mp4": "video/mp4", "webm": "video/webm",
        "mp3": "audio/mpeg", "ogg": "audio/ogg", "wav": "audio/wav",
    ]

    /// The extension of a path's last segment, without its dot, or nil.
    static func pathExtension(_ path: String) -> String? {
        let name = path.split(separator: "/", omittingEmptySubsequences: false).last ?? ""
        guard let dot = name.lastIndex(of: "."), name.index(after: dot) != name.endIndex else { return nil }
        return String(name[name.index(after: dot)...])
    }

    /// The content type of an image, style sheet, font or media file, or nil.
    static func assetType(_ path: String) -> String? {
        pathExtension(path).flatMap { assetTypes[$0.lowercased()] }
    }

    /// A decoded URL path as an absolute file path, with `.` and `..` resolved (never above /), or
    /// nil if it isn't a file a page may load.
    static func assetFilePath(_ decodedPath: String) -> String? {
        var segments: [Substring] = []
        for segment in decodedPath.split(separator: "/") where segment != "." {
            if segment == ".." {
                _ = segments.popLast()
                continue
            }
            if segment.unicodeScalars.contains(where: { $0.value < 0x20 || $0.value == 0x7F }) { return nil }
            segments.append(segment)
        }
        guard assetType(decodedPath) != nil, let last = segments.last, assetType(String(last)) != nil else { return nil }
        return "/" + segments.joined(separator: "/")
    }

    private static let unescaped = CharacterSet(
        charactersIn: "ABCDEFGHIJKLMNOPQRSTUVWXYZabcdefghijklmnopqrstuvwxyz0123456789-_.!~*'()/")

    /// An absolute path, each segment percent-encoded for a URL.
    static func escapePath(_ path: String) -> String {
        path.addingPercentEncoding(withAllowedCharacters: unescaped) ?? "/"
    }

    /// The name the view opens a Markdown file under: it must end in .md or .markdown for the view
    /// to read it as Markdown.
    static func markdownName(_ fileName: String) -> String {
        if let ext = pathExtension(fileName)?.lowercased(), ext == "md" || ext == "markdown" { return fileName }
        return fileStem(fileName) + ".md"
    }

    /// A file name without its last extension.
    static func fileStem(_ fileName: String) -> String {
        guard let dot = fileName.lastIndex(of: "."), dot != fileName.startIndex else { return fileName }
        return String(fileName[..<dot])
    }

    enum Route: Equatable {
        case page
        case file
        case script(String)
        case asset(path: String, type: String)
        case none
    }

    /// What a request to one preview serves.
    static func route(documentPath: String, hasFolder: Bool, decodedPath: String) -> Route {
        if decodedPath == documentPath { return .page }
        if decodedPath == filePath { return .file }
        for script in [previewScript, mermaidScript, mathScript] where decodedPath == appPrefix + script { return .script(script) }
        guard hasFolder, !decodedPath.hasPrefix(appPrefix), let path = assetFilePath(decodedPath),
            let type = assetType(path)
        else { return .none }
        return .asset(path: path, type: type)
    }

    enum Navigation: Equatable {
        case allow
        case external
        case studio
        case block
    }

    /// Where the preview may go. It shows its one page, and the view moves between an archive's
    /// documents within it. A link the user clicks to a web page or an email address opens outside
    /// the preview; anything else is blocked. `pageURL` is nil for a new window, which is never
    /// the page itself.
    ///
    /// The web images bar's link opens the file in MDZip Studio. It's a move by the page's script, which
    /// WebKit doesn't report as a click. Only that script can make it: a document's own scripts never
    /// run, and it can't know the page's random host.
    static func decideNavigation(_ url: URL?, pageURL: URL?, userInitiated: Bool) -> Navigation {
        guard let url else { return .block }
        if let pageURL, url.absoluteString.prefix(while: { $0 != "#" }) == pageURL.absoluteString { return .allow }
        if let pageURL, url.scheme == scheme, url.host == pageURL.host, url.path == openInStudioPath,
            url.query == nil
        {
            return .studio
        }
        guard userInitiated else { return .block }
        switch url.scheme?.lowercased() {
        case "mailto": return .external
        case "http", "https": return url.host?.isEmpty == false ? .external : .block
        default: return .block
        }
    }

    static func tooLargeMessage(_ max: Int) -> String {
        "This file is larger than \(max / (1024 * 1024)) MB, too large to preview."
    }
}
