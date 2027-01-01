// The preview's HTML pages, the same as mdzip-linux-prev's core.js makes.
import Foundation

enum Pages {
    /// What preview.js reads from the page.
    struct Config: Encodable {
        var file: String
        var fileName: String
        var mermaid: String
        var math: String
        /// Where the web images bar's link goes; nil without MDZip Studio. The bar's other link, to
        /// saving the images, stays plain text: macOS drops the arguments a sandboxed app passes.
        var openInStudio: String? = nil
    }

    /// Encodes text for an element or an attribute value.
    static func encode(_ text: String) -> String {
        var out = ""
        for c in text.unicodeScalars {
            switch c {
            case "<": out += "&lt;"
            case ">": out += "&gt;"
            case "&": out += "&amp;"
            case "\"": out += "&quot;"
            case "'": out += "&#39;"
            default: out.unicodeScalars.append(c)
            }
        }
        return out
    }

    /// JSON that can't close its script element, whatever a string in it holds.
    static func scriptSafeJSON<T: Encodable>(_ value: T) -> String {
        let encoder = JSONEncoder()
        encoder.outputFormatting = [.sortedKeys, .withoutEscapingSlashes]
        guard let data = try? encoder.encode(value) else { return "{}" }
        return String(decoding: data, as: UTF8.self)
            .replacingOccurrences(of: "&", with: "\\u0026")
            .replacingOccurrences(of: "<", with: "\\u003C")
            .replacingOccurrences(of: ">", with: "\\u003E")
    }

    // The view brings its own styles; this only makes it fill the window, and gives the page the
    // view's background before it draws.
    private static let shellStyle = """
        html, body { margin: 0; padding: 0; height: 100%; overflow: hidden; background: #ffffff; }
            @media (prefers-color-scheme: dark) { html, body { background: #1e1e1e; } }
            [hidden] { display: none !important; }
            #mdz-preview-host { position: absolute; inset: 0; }
            #mdz-preview-host > .mdzip-root { position: absolute !important; inset: 0 !important; height: auto !important; min-height: 0 !important; }
            #mdz-preview-host .mdzip-root .toolbar { min-height: 0; }
            #mdz-preview-error { position: absolute; inset: 0; padding: 24px; font-family: system-ui, sans-serif; }
            #mdz-preview-error h2 { color: #b91c1c; margin: 0 0 8px; } #mdz-preview-error p { color: #374151; line-height: 1.6; }
            @media (prefers-color-scheme: dark) { #mdz-preview-error h2 { color: #f87171; } #mdz-preview-error p { color: #c0c0c0; } }
        """

    /// The page the reading view runs in. preview.js reads its settings from the JSON block (a
    /// data block, never run).
    static func shell(title: String, config: Config, script: String) -> String {
        """
        <!DOCTYPE html>
        <html lang="en">
        <head>
          <meta charset="utf-8">
          <meta name="viewport" content="width=device-width, initial-scale=1">
          <meta name="color-scheme" content="light dark">
          <title>\(encode(title))</title>
          <style>
            \(shellStyle)
          </style>
          <script id="mdz-preview-config" type="application/json">\(scriptSafeJSON(config))</script>
          <script src="\(encode(script))" defer></script>
        </head>
        <body>
          <div id="mdz-preview-host"></div>
          <div id="mdz-preview-loading"></div>
          <div id="mdz-preview-error" hidden><h2>Preview unavailable</h2><p></p></div>
        </body>
        </html>
        """
    }

    /// A short page for an error. Its ids are the shell's, so both are read the same way.
    static func message(heading: String, detail: String) -> String {
        """
        <!DOCTYPE html><html lang="en"><head><meta charset="utf-8"><meta name="color-scheme" content="light dark"><style>
        body { font-family: system-ui, sans-serif; padding: 24px; color: #1a1a1a; background: #fff; }
        h2 { color: #b91c1c; margin-bottom: 8px; } p { color: #374151; line-height: 1.6; }
        @media (prefers-color-scheme: dark) { body { color: #d4d4d4; background: #1e1e1e; } h2 { color: #f87171; } p { color: #c0c0c0; } }
        </style></head><body><div id="mdz-preview-error"><h2>\(encode(heading))</h2><p>\(encode(detail))</p></div></body></html>
        """
    }
}
