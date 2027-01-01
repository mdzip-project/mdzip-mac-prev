// Shows files in the real web view and reads back what it shows: that a preview renders, not only
// that it loads. With MDZ_SNAPSHOTS set to a folder, each test also saves a PDF of its page there.
import AppKit
import MDZip
import WebKit
import XCTest

@testable import MDZipPreview

@MainActor
final class RenderTests: XCTestCase {
    private var folder: URL!
    private var view: PreviewView!
    private var window: NSWindow!
    private var opened: [URL] = []

    private static let scripts = URL(fileURLWithPath: #filePath)
        .deletingLastPathComponent().deletingLastPathComponent().deletingLastPathComponent()
        .appendingPathComponent("Resources")

    override func setUp() async throws {
        folder = FileManager.default.temporaryDirectory.appendingPathComponent(UUID().uuidString)
        try FileManager.default.createDirectory(at: folder, withIntermediateDirectories: true)
        _ = NSApplication.shared
        view = PreviewView(frame: NSRect(x: 0, y: 0, width: 800, height: 600), scripts: Self.scripts)
        view.openExternally = { [unowned self] in opened.append($0) }
        window = NSWindow(contentRect: view.frame, styleMask: [.borderless], backing: .buffered, defer: false)
        window.isReleasedWhenClosed = false
        window.contentView = view
    }

    override func tearDown() async throws {
        try await snapshot(name.filter { $0.isLetter || $0.isNumber })
        window.close()
        try FileManager.default.removeItem(at: folder)
    }

    // MARK: Helpers

    /// Saves the page as a PDF. A snapshot of a page that isn't on screen can lack its pictures.
    private func snapshot(_ name: String) async throws {
        guard let path = ProcessInfo.processInfo.environment["MDZ_SNAPSHOTS"] else { return }
        try await view.pdf(configuration: WKPDFConfiguration())
            .write(to: URL(fileURLWithPath: path).appendingPathComponent(name + ".pdf"))
    }

    private func write(_ name: String, _ data: Data) throws -> URL {
        let url = folder.appendingPathComponent(name)
        try FileManager.default.createDirectory(
            at: url.deletingLastPathComponent(), withIntermediateDirectories: true)
        try data.write(to: url)
        return url
    }

    private func write(_ name: String, _ text: String) throws -> URL { try write(name, Data(text.utf8)) }

    private func archive(_ files: [String: String], images: [String] = [], mode: MDZipMode = .document) throws -> URL {
        var builder = MDZipBuilder()
        builder.mode = mode
        for (path, text) in files.sorted(by: { $0.key < $1.key }) { try builder.addFile(path, text: text) }
        for path in images { try builder.addFile(path, data: Self.png) }
        return try write("test.mdz", builder.build())
    }

    /// An archive MDZipBuilder refuses to write.
    private func invalidArchive(_ name: String, _ files: [String: String]) throws -> URL {
        let source = folder.appendingPathComponent(name + "-files")
        for (path, text) in files { _ = try write("\(name)-files/\(path)", text) }
        let zip = folder.appendingPathComponent(name + ".mdz")
        let process = Process()
        process.executableURL = URL(fileURLWithPath: "/usr/bin/zip")
        process.arguments = ["-qr", zip.path, "."]
        process.currentDirectoryURL = source
        try process.run()
        process.waitUntilExit()
        return zip
    }

    /// A 20x10 picture.
    private static let png: Data = {
        let bitmap = NSBitmapImageRep(
            bitmapDataPlanes: nil, pixelsWide: 20, pixelsHigh: 10, bitsPerSample: 8, samplesPerPixel: 4,
            hasAlpha: true, isPlanar: false, colorSpaceName: .deviceRGB, bytesPerRow: 0, bitsPerPixel: 0)!
        for x in 0..<20 { for y in 0..<10 { bitmap.setColor(.systemRed, atX: x, y: y) } }
        return bitmap.representation(using: .png, properties: [:])!
    }()

    private func show(_ url: URL) async -> PreviewView.Outcome {
        await withCheckedContinuation { continuation in
            view.show(url) { continuation.resume(returning: $0) }
        }
    }

    private func js(_ body: String) async throws -> Any? {
        try await view.callAsyncJavaScript(body, arguments: [:], in: nil, contentWorld: .defaultClient)
    }

    /// Waits for a JavaScript expression to be true.
    private func waitFor(_ expression: String, file: StaticString = #filePath, line: UInt = #line) async throws {
        for _ in 0..<100 {
            if try await js("return Boolean(\(expression))") as? Bool == true { return }
            try await Task.sleep(nanoseconds: 50_000_000)
        }
        let text = try await js("return document.body.innerText") as? String ?? ""
        XCTFail("never true: \(expression)\nThe page shows: \(text.prefix(500))", file: file, line: line)
    }

    private let heading = "document.querySelector('#mdz-preview-host h1')?.innerText.trim()"

    // MARK: What it shows

    func testAnArchiveWithItsImage() async throws {
        let url = try archive(["index.md": "# Hello\n\n![Red](images/red.png)\n"], images: ["images/red.png"])
        let outcome = await show(url)
        XCTAssertEqual(outcome, .shown)
        try await waitFor("\(heading) === 'Hello'")
        try await waitFor("document.querySelector('#mdz-preview-host img[alt=Red]')?.naturalWidth === 20")
    }

    func testAMarkdownFileWithImagesFromItsFolder() async throws {
        _ = try write("pics/a b.png", Self.png)
        _ = try write("shared.png", Self.png)
        let url = try write("notes/My notes é.md", "# Notes\n\n![A](../pics/a%20b.png) ![B](../shared.png)\n")
        let outcome = await show(url)
        XCTAssertEqual(outcome, .shown)
        try await waitFor("\(heading) === 'Notes'")
        try await waitFor("[...document.querySelectorAll('#mdz-preview-host img')].filter(i => i.naturalWidth === 20).length === 2")
    }

    func testEveryMarkdownExtension() async throws {
        for ext in ["md", "markdown", "mdown", "mkdn", "mkd", "mdwn", "mdtxt", "mdtext"] {
            let outcome = await show(try write("sample.\(ext)", "# Sample \(ext)\n"))
            XCTAssertEqual(outcome, .shown, ext)
            try await waitFor("\(heading) === 'Sample \(ext)'")
        }
    }

    /// Files of your own: MDZ_FILES holds their paths, one a line.
    func testGivenFiles() async throws {
        guard let paths = ProcessInfo.processInfo.environment["MDZ_FILES"] else { throw XCTSkip("MDZ_FILES isn't set") }
        for path in paths.split(separator: "\n") {
            let url = URL(fileURLWithPath: String(path))
            let outcome = await show(url)
            XCTAssertEqual(outcome, .shown, url.lastPathComponent)
            try await waitFor("document.querySelector('#mdz-preview-host .mdzip-root')?.innerText.trim().length > 20")
            // The view fills in an archive's pictures after the text.
            try await waitFor("[...document.querySelectorAll('#mdz-preview-host img')].every(i => i.naturalWidth > 0)")
            try await snapshot(url.lastPathComponent)
        }
    }

    func testAProjectShowsItsEntryPointAndNotTheOthers() async throws {
        let url = try archive(["index.md": "# First\n\n[Next](guide/b.md)\n", "guide/b.md": "# Second\n"], mode: .project)
        let outcome = await show(url)
        XCTAssertEqual(outcome, .shown)
        try await waitFor("\(heading) === 'First'")
        let both = try await js("return document.querySelectorAll('#mdz-preview-host h1').length") as? Int
        XCTAssertEqual(both, 1)
        _ = try await js("[...document.querySelectorAll('#mdz-preview-host a')].find(a => a.innerText === 'Next').click()")
        try await waitFor("\(heading) === 'Second'")
    }

    func testADiagram() async throws {
        let url = try write("diagram.md", "# D\n\n```mermaid\nflowchart LR\n  A[Start] --> B[End]\n```\n")
        let outcome = await show(url)
        XCTAssertEqual(outcome, .shown)
        try await waitFor("document.querySelector('#mdz-preview-host svg[id*=mermaid], #mdz-preview-host .mermaid svg, #mdz-preview-host svg .node')")
    }

    func testAFormula() async throws {
        let url = try write("formula.md", "# F\n\nSay $x^2$, or:\n\n$$\\frac{a}{b}$$\n\nIt cost $5 and then $10.\n")
        let outcome = await show(url)
        XCTAssertEqual(outcome, .shown)
        try await waitFor("document.querySelectorAll('#mdz-preview-host .mdzip-math .katex-html').length === 2")
        // Its own font, which comes inside math.min.js.
        try await waitFor("[...document.fonts].some(f => f.family.includes('KaTeX') && f.status === 'loaded')")
        try await waitFor("document.querySelector('#mdz-preview-host').innerText.includes('$5 and then $10')")
    }

    func testDarkAndLight() async throws {
        let url = try write("a.md", "# A\n")
        for (appearance, scheme) in [(NSAppearance.Name.darkAqua, "dark"), (.aqua, "light")] {
            window.appearance = NSAppearance(named: appearance)
            _ = await show(url)
            try await waitFor("matchMedia('(prefers-color-scheme: \(scheme))').matches")
            try await waitFor("\(heading) === 'A'")
            // The text is light on dark or dark on light, whatever the exact colours.
            let red = try await js("return Number(getComputedStyle(document.querySelector('#mdz-preview-host h1')).color.match(/\\d+/)[0])") as? Int ?? -1
            XCTAssertEqual(red > 128, scheme == "dark", "\(scheme): \(red)")
        }
    }

    // MARK: One file after another in the same view

    /// Makes one file slow to read.
    private func delay(_ slow: URL) {
        view.loadContent = { url, origin in
            if url == slow { Thread.sleep(forTimeInterval: 1) }
            return PreviewContent.load(url, origin: origin)
        }
    }

    func testASlowFileDoesntReplaceALaterOne() async throws {
        let slow = try write("slow.md", "# Slow\n")
        let fast = try write("fast.md", "# Fast\n")
        delay(slow)
        var first: [PreviewView.Outcome] = []
        view.show(slow) { first.append($0) }
        let outcome = await show(fast)
        XCTAssertEqual(outcome, .shown)
        try await Task.sleep(nanoseconds: 1_500_000_000)  // the slow file has been read by now
        try await waitFor("\(heading) === 'Fast'")
        XCTAssertEqual(first, [.replaced])
    }

    func testAnEarlierPageDoesntFinishALaterFile() async throws {
        let early = try write("early.md", "# Early\n")
        let late = try write("late.md", "# Late\n")
        delay(late)
        var first: [PreviewView.Outcome] = []
        view.show(early) { first.append($0) }
        // Its page is loading, and would finish while the later file is read.
        for _ in 0..<2000 where !view.isLoading { try await Task.sleep(nanoseconds: 1_000_000) }
        XCTAssertTrue(view.isLoading)
        let outcome = await show(late)
        XCTAssertEqual(outcome, .shown)
        let shown = try await js("return \(heading)") as? String
        XCTAssertEqual(shown, "Late")
        XCTAssertEqual(first, [.replaced])
    }

    // MARK: Symbolic links

    private func link(_ name: String, to target: URL) throws -> URL {
        let url = folder.appendingPathComponent(name)
        try FileManager.default.createSymbolicLink(at: url, withDestinationURL: target)
        return url
    }

    func testSymbolicLinks() async throws {
        let picture = try write("elsewhere/real.png", Self.png)
        let secret = try write("elsewhere/secret.txt", Self.png)
        _ = try link("linked.png", to: picture)
        _ = try link("disguised.png", to: secret)
        let target = try write("elsewhere/target.md", "# Linked\n\n![A](linked.png)\n")
        let outcome = await show(try link("note.md", to: target))
        XCTAssertEqual(outcome, .shown)
        try await waitFor("\(heading) === 'Linked'")
        // A picture is found beside the link, as for any other file there.
        try await waitFor("document.querySelector('#mdz-preview-host img[alt=A]')?.naturalWidth === 20")
        // A link can't pass off another kind of file as a picture.
        let status = { (name: String) in
            try await self.js("return fetch(new URL('\(name)', location.href)).then(r => r.status)") as? Int
        }
        let linked = try await status("linked.png")
        let disguised = try await status("disguised.png")
        XCTAssertEqual(linked, 200)
        XCTAssertEqual(disguised, 404)
    }

    // MARK: What it refuses

    func testMessages() async throws {
        let cases: [(URL, String)] = [
            (try write("bad.mdz", "not a zip"), "ZIP"),
            (try invalidArchive("two", ["a.md": "# A", "b.md": "# B"]), "No unambiguous entry point"),
            (folder.appendingPathComponent("missing.md"), "could not be read"),
        ]
        for (url, expected) in cases {
            guard case .message(let message) = await show(url) else { return XCTFail(url.lastPathComponent) }
            XCTAssertTrue(message.contains(expected) && !message.isEmpty, message)
        }
    }

    func testAModeMDZipDoesntDefine() async throws {
        for mode in ["slides", "PROJECT"] {
            let zip = try invalidArchive(
                mode,
                [
                    "index.md": "# A\n",
                    "manifest.json": #"{"spec":{"name":"mdzip-spec","version":"1.2.2"},"mode":"\#(mode)"}"#,
                ])
            guard case .message(let message) = await show(zip) else { return XCTFail(mode) }
            XCTAssertTrue(message.contains("declares mode \"\(mode)\""), message)
        }
    }

    func testFilesOverTheLimit() async throws {
        let url = try write("big.md", "")
        let handle = try FileHandle(forWritingTo: url)
        try handle.truncate(atOffset: UInt64(Rules.maxMarkdownBytes) + 1)
        try handle.close()
        let outcome = await show(url)
        XCTAssertEqual(outcome, .message("This file is larger than 16 MB, too large to preview."))
    }

    func testAPageCantReachTheNetworkOrOtherFiles() async throws {
        let secret = try write("secret.txt", "x")
        let url = try write("a.md", "# A\n\n<script>window.ran = true</script><img src=x onerror=\"window.ran = true\">\n")
        _ = await show(url)
        try await waitFor("\(heading) === 'A'")
        // In the page's own world, where its Content-Security-Policy applies.
        func page(_ body: String) async throws -> String? {
            try await view.callAsyncJavaScript(body, arguments: [:], in: nil, contentWorld: .page) as? String
        }
        let ran = try await page("return String(window.ran)")
        XCTAssertEqual(ran, "undefined")
        let web = try await page("return fetch('https://mdzip.org/').then(() => 'reached', () => 'refused')")
        XCTAssertEqual(web, "refused")
        let violated = try await page("""
            return new Promise(resolve => {
              document.addEventListener('securitypolicyviolation', e => resolve(e.effectiveDirective), { once: true });
              new Image().src = 'https://mdzip.org/favicon.ico';
              setTimeout(() => resolve('no violation'), 3000);
            })
            """)
        XCTAssertEqual(violated, "img-src")
        let file = try await page("return fetch(location.origin === 'null' ? new URL('\(secret.path)', location.href) : '\(secret.path)').then(r => String(r.status), () => 'refused')")
        XCTAssertEqual(file, "404")
    }

    func testAWebLinkOpensOutsideThePreview() async throws {
        let url = try write("a.md", "# A\n\n[Site](https://mdzip.org/)\n")
        _ = await show(url)
        try await waitFor("\(heading) === 'A'")
        _ = try await js("document.querySelector('#mdz-preview-host a[href*=\"mdzip.org\"]').click()")
        for _ in 0..<40 where opened.isEmpty { try await Task.sleep(nanoseconds: 50_000_000) }
        XCTAssertEqual(opened.map(\.absoluteString), ["https://mdzip.org/"])
        try await waitFor("\(heading) === 'A'")
    }

    func testWebImagesAreBoxesWithABarThatOpensStudio() async throws {
        var inStudio: [URL] = []
        view.openInStudio = { inStudio.append($0) }
        for hasStudio in [true, false] {
            view.loadContent = { PreviewContent.load($0, origin: $1, hasStudio: hasStudio) }
            let url = try write("web \(hasStudio).md", "# Web\n\n![Chart](https://example.com/a.png)\n")
            _ = await show(url)
            try await waitFor("document.querySelector('#mdz-web-images-bar')")
            let box = try await js("return document.querySelector('.mdz-web-image').textContent") as? String
            XCTAssertEqual(box, "Chart")
            let links = try await js("return [...document.querySelectorAll('#mdz-web-images-bar .link')].map(l => l.textContent)") as? [String]
            // Saving the images can't be asked for here, so those words are never a link.
            XCTAssertEqual(links, hasStudio ? ["Open in MDZip Studio"] : [])
            guard hasStudio else { continue }
            _ = try await js("document.querySelector('#mdz-web-images-bar .link').click()")
            for _ in 0..<40 where inStudio.isEmpty { try await Task.sleep(nanoseconds: 50_000_000) }
            XCTAssertEqual(inStudio, [url])
            try await waitFor("\(heading) === 'Web'")
        }
    }

    /// Moves the mouse over an element found by JavaScript, and returns the hint and whether the
    /// element's link is highlighted, by its computed style.
    private func hover(_ element: String) async throws -> [String] {
        try await js("""
            const e = \(element);
            e.dispatchEvent(new MouseEvent('mousemove', { bubbles: true, composed: true, clientX: 300, clientY: 100 }));
            const hint = document.getElementById('mdz-link-hint');
            const style = getComputedStyle(e.closest('a') ?? e);
            const lit = style.opacity === '0.7' || style.boxShadow !== 'none';
            return [getComputedStyle(hint).display === 'none' ? '' : hint.textContent, String(lit)];
            """) as? [String] ?? []
    }

    func testALinkShowsItsAddressAndAHighlight() async throws {
        let markdown = """
            # A

            [Site](https://mdzip.org/a?b=c) [Mail](mailto:someone@example.com) [Next](guide/my%20b.md#top)

            ![Diagram](d.svg)
            """
        let svg = """
            <svg xmlns="http://www.w3.org/2000/svg" width="200" height="50"><a href="https://mdzip.org/svg">\
            <rect width="90" height="40" fill="#eee" stroke="#333"/></a></svg>
            """
        let outcome = await show(
            try archive(["index.md": markdown, "guide/my b.md": "# B\n", "d.svg": svg], mode: .project))
        XCTAssertEqual(outcome, .shown)
        try await waitFor("\(heading) === 'A'")
        let link = { (text: String) in "[...document.querySelectorAll('#mdz-preview-host a')].find(a => a.innerText === '\(text)')" }
        let root = "[...document.querySelectorAll('#mdz-preview-host *')].find(e => e.shadowRoot?.querySelector('svg a rect'))?.shadowRoot"
        try await waitFor("\(link("Site")) && \(root)")

        var result = try await hover(link("Site"))
        XCTAssertEqual(result, ["https://mdzip.org/a?b=c", "true"])
        result = try await hover(link("Mail"))
        XCTAssertEqual(result, ["mailto:someone@example.com", "true"])
        result = try await hover(link("Next"))
        XCTAssertEqual(result, ["guide/my b.md#top", "true"])
        result = try await hover("\(root).querySelector('svg a rect')")
        XCTAssertEqual(result, ["https://mdzip.org/svg", "true"])
        result = try await hover("document.querySelector('#mdz-preview-host h1')")
        XCTAssertEqual(result, ["", "false"])
        // Nothing stays lit behind the mouse.
        let lit = try await js("return document.querySelectorAll('[data-mdz-hover]').length + \(root).querySelectorAll('[data-mdz-hover]').length") as? Int
        XCTAssertEqual(lit, 0)
    }
}
