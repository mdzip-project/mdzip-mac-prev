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
        /// Another file was asked for before this one was shown.
        case replaced
    }

    private let handler: PreviewSchemeHandler
    private let origin: String
    private var pageURL: URL?
    /// The file on screen.
    private var file: URL?
    private var outcome: ((Outcome) -> Void)?
    /// Counts the files asked for. What belongs to an earlier one is dropped: files load at the
    /// same time, and a large one can finish after a small one asked for later.
    private var request = 0
    /// The current file's page load, once it has begun.
    private var navigation: WKNavigation?

    /// Opens a link outside the preview. Tests replace it.
    var openExternally: (URL) -> Void = {
        if !NSWorkspace.shared.open($0) {
            Logger(subsystem: "org.mdzip.preview", category: "preview").error("a link wasn't opened")
        }
    }

    /// MDZip Studio: the app this preview is part of, or else the installed one.
    static let studio: URL? = {
        let id = "org.mdzip.studio"
        // Studio.app/Contents/PlugIns/MDZipPreview.appex
        let app = Bundle.main.bundleURL.deletingLastPathComponent().deletingLastPathComponent()
            .deletingLastPathComponent()
        if app.pathExtension == "app", Bundle(url: app)?.bundleIdentifier == id { return app }
        return NSWorkspace.shared.urlForApplication(withBundleIdentifier: id)
    }()

    /// Opens a file in MDZip Studio. Tests replace it.
    var openInStudio: (URL) -> Void = { file in
        guard let studio = PreviewView.studio else { return }
        NSWorkspace.shared.open([file], withApplicationAt: studio, configuration: .init()) { _, error in
            guard let error else { return }
            Logger(subsystem: "org.mdzip.preview", category: "preview")
                .error("MDZip Studio didn't open the file: \(error.localizedDescription, privacy: .public)")
        }
    }

    /// Reads a file, off the main thread. Tests replace it, to make one slow.
    var loadContent: @Sendable (URL, String) -> PreviewContent = {
        PreviewContent.load($0, origin: $1, hasStudio: PreviewView.studio != nil)
    }

    /// `scripts` is the folder with preview.js, mermaid.min.js and math.min.js.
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
        super.init(frame: frame, configuration: configuration)
        navigationDelegate = self
        uiDelegate = self
        allowsMagnification = true
    }

    @available(*, unavailable)
    required init?(coder: NSCoder) { fatalError("not used") }

    /// Shows a file. `outcome` is called once: when the page has shown it or said why it can't, or
    /// when another file is asked for first.
    public func show(_ url: URL, outcome: @escaping (Outcome) -> Void = { _ in }) {
        request += 1
        let request = request
        // An earlier file's page must not finish this one.
        navigation = nil
        stopLoading()
        finish(.replaced)
        self.outcome = outcome
        let origin = origin
        let loadContent = loadContent
        DispatchQueue.global(qos: .userInitiated).async {
            let content = loadContent(url, origin)
            DispatchQueue.main.async {
                guard request == self.request else { return }
                self.handler.content = content
                guard let page = URL(string: origin + Rules.escapePath(content.documentPath)) else {
                    return self.finish(.failed("no URL for the page"))
                }
                self.pageURL = page
                self.file = url
                self.navigation = self.load(URLRequest(url: page))
            }
        }
    }

    private func finish(_ result: Outcome) {
        // Cleared first: the callback may ask for another file.
        let outcome = outcome
        self.outcome = nil
        outcome?(result)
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
        guard let navigation, navigation === self.navigation else { return }
        let request = request
        callAsyncJavaScript(Self.waitForOutcome, arguments: [:], in: nil, in: .defaultClient) { [weak self] result in
            guard let self, request == self.request else { return }
            switch result {
            case .success(let value):
                let message = value as? String ?? ""
                self.finish(message.isEmpty ? .shown : .message(message))
            case .failure(let error): self.finish(.failed(error.localizedDescription))
            }
        }
    }

    public func webView(
        _ webView: WKWebView, didFailProvisionalNavigation navigation: WKNavigation!, withError error: Error
    ) {
        guard let navigation, navigation === self.navigation else { return }
        finish(.failed(error.localizedDescription))
    }

    public func webViewWebContentProcessDidTerminate(_ webView: WKWebView) {
        // Without a page of its own yet, the current file starts a new process.
        guard navigation != nil else { return }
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
        if decision == .studio, let file { openInStudio(file) }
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
