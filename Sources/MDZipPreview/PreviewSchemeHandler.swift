// Serves everything a preview's page loads, from memory: the page, its scripts, the file's bytes,
// and for a Markdown file the images and media of its folder. Every other request gets a 404.
import Foundation
import os
import WebKit

final class PreviewSchemeHandler: NSObject, WKURLSchemeHandler {
    private static let log = Logger(subsystem: "org.mdzip.preview", category: "serve")
    private let host: String
    private let scripts: URL
    private let queue = DispatchQueue(label: "org.mdzip.preview.serve", qos: .userInitiated, attributes: .concurrent)
    /// Requests not yet answered or stopped. Main thread only: WebKit raises an exception when a
    /// stopped task is answered.
    private var live: Set<ObjectIdentifier> = []
    var content: PreviewContent?

    init(host: String, scripts: URL) {
        self.host = host
        self.scripts = scripts
    }

    func webView(_ webView: WKWebView, start task: WKURLSchemeTask) {
        guard let url = task.request.url, url.host == host, let content,
            let path = URLComponents(url: url, resolvingAgainstBaseURL: false)?.percentEncodedPath.removingPercentEncoding
        else { return respond(task, nil) }

        switch Rules.route(documentPath: content.documentPath, hasFolder: content.hasFolder, decodedPath: path) {
        case .page: respond(task, (content.html, "text/html; charset=utf-8"), isPage: true)
        case .file: respond(task, content.file.map { ($0, "application/octet-stream") })
        case .script(let name): read(task, scripts.appendingPathComponent(name), "text/javascript; charset=utf-8")
        case .asset(let path, _):
            // The type is that of the file itself: a symbolic link named x.png mustn't serve
            // another kind of file.
            let file = URL(fileURLWithPath: path).resolvingSymlinksInPath()
            guard let type = Rules.assetType(file.path) else { return respond(task, nil) }
            read(task, file, type)
        case .none: respond(task, nil)
        }
    }

    func webView(_ webView: WKWebView, stop task: WKURLSchemeTask) {
        live.remove(ObjectIdentifier(task))
    }

    private func read(_ task: WKURLSchemeTask, _ url: URL, _ type: String) {
        let id = ObjectIdentifier(task)
        live.insert(id)
        queue.async {
            let data: Data?
            do {
                data = try PreviewContent.readCapped(url, max: Rules.maxAssetBytes)
                Self.log.info("served \(type, privacy: .public)")
            } catch {
                data = nil
                Self.log.notice("not read: \(type, privacy: .public), \((error as NSError).code)")
            }
            DispatchQueue.main.async {
                // The closure keeps the task, so its identity can't have been reused.
                guard self.live.remove(id) != nil else { return }
                self.respond(task, data.map { ($0, type) })
            }
        }
    }

    private func respond(_ task: WKURLSchemeTask, _ body: (data: Data, type: String)?, isPage: Bool = false) {
        guard let url = task.request.url else { return }
        var headers = [
            "Content-Type": body?.type ?? "text/plain",
            "Content-Length": String(body?.data.count ?? 0),
            "Cache-Control": "no-store",
            "X-Content-Type-Options": "nosniff",
        ]
        if isPage { headers["Content-Security-Policy"] = Rules.contentSecurityPolicy }
        guard let response = HTTPURLResponse(
            url: url, statusCode: body == nil ? 404 : 200, httpVersion: "HTTP/1.1", headerFields: headers)
        else { return }
        task.didReceive(response)
        task.didReceive(body?.data ?? Data())
        task.didFinish()
    }
}
