// Milestone 1: a fixed page in a WKWebView, to find out whether macOS loads an ad-hoc signed
// Quick Look extension from a downloaded app. It never opens the file it is asked to preview.
import AppKit
import os
import QuickLookUI
import UniformTypeIdentifiers
import WebKit

@objc(PreviewViewController)
final class PreviewViewController: NSViewController, QLPreviewingController,
    WKNavigationDelegate, WKScriptMessageHandler
{
    private let log = Logger(subsystem: "org.mdzip.quicklook-probe", category: "preview")
    private var webView: WKWebView!

    override func loadView() {
        let configuration = WKWebViewConfiguration()
        configuration.userContentController.add(self, name: "rendered")
        webView = WKWebView(
            frame: NSRect(x: 0, y: 0, width: 640, height: 480), configuration: configuration)
        webView.navigationDelegate = self
        view = webView
    }

    func preparePreviewOfFile(at url: URL, completionHandler handler: @escaping (Error?) -> Void) {
        let type = (try? url.resourceValues(forKeys: [.contentTypeKey]))?.contentType?.identifier
        let build = Bundle.main.infoDictionary?["MDZProbeBuild"] as? String ?? "unknown"
        log.notice("asked to preview; type=\(type ?? "unknown", privacy: .public) build=\(build, privacy: .public)")
        webView.loadHTMLString(Self.page(type: type ?? "unknown", build: build), baseURL: nil)
        // Answer straight away: Quick Look shows the view, and the page fills it in.
        handler(nil)
    }

    // The page's script posts this after two frames, so it means the page was drawn.
    func userContentController(
        _ controller: WKUserContentController, didReceive message: WKScriptMessage
    ) {
        log.notice("rendered: \(String(describing: message.body), privacy: .public)")
    }

    func webView(_ webView: WKWebView, didFinish navigation: WKNavigation!) {
        log.notice("page loaded")
    }

    func webView(
        _ webView: WKWebView, didFailProvisionalNavigation navigation: WKNavigation!,
        withError error: Error
    ) {
        log.error("page failed: \(error.localizedDescription, privacy: .public)")
    }

    func webViewWebContentProcessDidTerminate(_ webView: WKWebView) {
        log.error("web content process ended")
    }

    private static func escape(_ text: String) -> String {
        text.replacingOccurrences(of: "&", with: "&amp;")
            .replacingOccurrences(of: "<", with: "&lt;")
    }

    private static func page(type: String, build: String) -> String {
        """
        <!doctype html><meta charset="utf-8">
        <style>
          :root { color-scheme: light dark; }
          body { font: 15px -apple-system; margin: 3em; }
          td { padding: .2em 1em .2em 0; }
        </style>
        <h1>MDZip preview probe</h1>
        <p>The extension loaded and WebKit drew this page.</p>
        <table>
          <tr><td>Script<td id="script">did not run
          <tr><td>Appearance<td id="scheme">unknown
          <tr><td>File type<td>\(escape(type))
          <tr><td>Build<td>\(escape(build))
        </table>
        <script>
          const scheme = matchMedia('(prefers-color-scheme: dark)').matches ? 'dark' : 'light';
          document.getElementById('script').textContent = 'ran';
          document.getElementById('scheme').textContent = scheme;
          requestAnimationFrame(() => requestAnimationFrame(() =>
            webkit.messageHandlers.rendered.postMessage(`script ran, ${scheme}, ${innerWidth}x${innerHeight}`)));
        </script>
        """
    }
}
