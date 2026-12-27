// The web view a preview is shown in.
import AppKit
import os
import WebKit

public final class PreviewView: WKWebView, WKNavigationDelegate, WKUIDelegate {
    /// What became of a preview, as read from its page.
    public enum Outcome: Equatable, Sendable {
        case shown
        /// The page shows this message in place of the document.
        case message(String)
        case failed(String)
    }

    private let handler: PreviewSchemeHandler
    private let origin: String
    private var pageURL: URL?
    private var outcome: ((Outcome) -> Void)?

    /// Opens a link outside the preview. Tests replace it.
    var openExternally: (URL) -> Void = {
        if !NSWorkspace.shared.open($0) {
            Logger(subsystem: "org.mdzip.preview", category: "preview").error("a link wasn't opened")
        }
    }

    /// `scripts` is the folder with preview.js and mermaid.min.js.
    public init(frame: NSRect, scripts: URL) {
        let host = UUID().uuidString.lowercased()
        origin = "\(Rules.scheme)://\(host)"
        handler = PreviewSchemeHandler(host: host, scripts: scripts)
        let configuration = WKWebViewConfiguration()
        // Nothing the page stores reaches the disk.
        configuration.websiteDataStore = .nonPersistent()
        configuration.setURLSchemeHandler(handler, forURLScheme: Rules.scheme)
        // A new window needs a click, so one that is asked for can count as the user's.
        configuration.preferences.javaScriptCanOpenWindowsAutomatically = false
        LinkHint.install(in: configuration.userContentController)
        super.init(frame: frame, configuration: configuration)
        navigationDelegate = self
        uiDelegate = self
        allowsMagnification = true
    }

    @available(*, unavailable)
    required init?(coder: NSCoder) { fatalError("not used") }

    /// Shows a file. `outcome` is called once, when the page has shown it or said why it can't.
    public func show(_ url: URL, outcome: @escaping (Outcome) -> Void = { _ in }) {
        self.outcome = outcome
        let origin = origin
        DispatchQueue.global(qos: .userInitiated).async {
            let content = PreviewContent.load(url, origin: origin)
            DispatchQueue.main.async {
                self.handler.content = content
                guard let page = URL(string: origin + Rules.escapePath(content.documentPath)) else {
                    return self.finish(.failed("no URL for the page"))
                }
                self.pageURL = page
                self.load(URLRequest(url: page))
            }
        }
    }

    private func finish(_ result: Outcome) {
        outcome?(result)
        outcome = nil
    }

    // preview.js removes #mdz-preview-loading once the document is open, or shows
    // #mdz-preview-error. Timers rather than animation frames: a covered window has none.
    private static let waitForOutcome = """
        for (let i = 0; i < 600; i++) {
          const error = document.getElementById('mdz-preview-error');
          if (error && !error.hidden) return error.querySelector('p').textContent;
          if (!document.getElementById('mdz-preview-loading')) return '';
          await new Promise(resolve => setTimeout(resolve, 50));
        }
        throw new Error('the page did not finish');
        """

    // MARK: WKNavigationDelegate

    public func webView(_ webView: WKWebView, didFinish navigation: WKNavigation!) {
        callAsyncJavaScript(Self.waitForOutcome, arguments: [:], in: nil, in: .defaultClient) { [weak self] result in
            switch result {
            case .success(let value):
                let message = value as? String ?? ""
                self?.finish(message.isEmpty ? .shown : .message(message))
            case .failure(let error): self?.finish(.failed(error.localizedDescription))
            }
        }
    }

    public func webView(
        _ webView: WKWebView, didFailProvisionalNavigation navigation: WKNavigation!, withError error: Error
    ) {
        finish(.failed(error.localizedDescription))
    }

    public func webViewWebContentProcessDidTerminate(_ webView: WKWebView) {
        finish(.failed("the web content process ended"))
    }

    public func webView(
        _ webView: WKWebView, decidePolicyFor action: WKNavigationAction,
        decisionHandler: @escaping (WKNavigationActionPolicy) -> Void
    ) {
        // A link that asks for a new window comes to createWebViewWith.
        if action.targetFrame == nil { return decisionHandler(.allow) }
        let decision = Rules.decideNavigation(
            action.request.url, pageURL: pageURL, userInitiated: action.navigationType == .linkActivated)
        if decision == .external, let url = action.request.url { openExternally(url) }
        decisionHandler(decision == .allow ? .allow : .cancel)
    }

    // MARK: WKUIDelegate

    public func webView(
        _ webView: WKWebView, createWebViewWith configuration: WKWebViewConfiguration,
        for action: WKNavigationAction, windowFeatures: WKWindowFeatures
    ) -> WKWebView? {
        if Rules.decideNavigation(action.request.url, pageURL: nil, userInitiated: true) == .external,
            let url = action.request.url
        {
            openExternally(url)
        }
        return nil
    }

    /// No menu of WebKit's own (Reload, Open Link in New Window): the reading view has its own.
    public override func willOpenMenu(_ menu: NSMenu, with event: NSEvent) {
        menu.removeAllItems()
    }
}
