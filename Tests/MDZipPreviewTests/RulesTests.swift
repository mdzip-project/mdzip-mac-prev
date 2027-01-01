// The cases follow mdzip-linux-prev's core.test.mjs.
import XCTest

@testable import MDZipPreview

final class RulesTests: XCTestCase {
    func testAssetTypes() {
        XCTAssertEqual(Rules.assetType("a/b.PNG"), "image/png")
        XCTAssertEqual(Rules.assetType("x.svg"), "image/svg+xml")
        for path in ["x.md", "x.js", "x.html", "x.png.", "dir.png/file", "png"] { XCTAssertNil(Rules.assetType(path), path) }
    }

    func testAssetPathsResolveDotsAndNeverLeaveTheRoot() {
        XCTAssertEqual(Rules.assetFilePath("/Users/kyle/notes/pics/a.png"), "/Users/kyle/notes/pics/a.png")
        XCTAssertEqual(Rules.assetFilePath("/Users/kyle/notes/../shared/./b.jpg"), "/Users/kyle/shared/b.jpg")
        XCTAssertEqual(Rules.assetFilePath("/../../../etc/x.png"), "/etc/x.png")
        for path in ["/Users/kyle/a.png/..", "/etc/passwd", "/Users/kyle/.ssh/id_ed25519", "/Users/kyle/a\nb.png", "/"] {
            XCTAssertNil(Rules.assetFilePath(path), path)
        }
    }

    func testRoutes() {
        func archive(_ path: String) -> Rules.Route {
            Rules.route(documentPath: Rules.archiveDocumentPath, hasFolder: false, decodedPath: path)
        }
        XCTAssertEqual(archive("/preview.html"), .page)
        XCTAssertEqual(archive("/.mdzip-preview/file"), .file)
        XCTAssertEqual(archive("/.mdzip-preview/preview.js"), .script("preview.js"))
        XCTAssertEqual(archive("/.mdzip-preview/mermaid.min.js"), .script("mermaid.min.js"))
        XCTAssertEqual(archive("/.mdzip-preview/math.min.js"), .script("math.min.js"))
        XCTAssertEqual(archive("/.mdzip-preview/Info.plist"), .none)
        // An archive's own images come from the archive, in the page: never the disk.
        XCTAssertEqual(archive("/Users/kyle/a.png"), .none)

        func markdown(_ path: String) -> Rules.Route {
            Rules.route(documentPath: "/Users/kyle/notes/README.md", hasFolder: true, decodedPath: path)
        }
        XCTAssertEqual(markdown("/Users/kyle/notes/README.md"), .page)
        XCTAssertEqual(
            markdown("/Users/kyle/notes/pics/a.png"), .asset(path: "/Users/kyle/notes/pics/a.png", type: "image/png"))
        XCTAssertEqual(markdown("/Users/kyle/notes/other.md"), .none)
        XCTAssertEqual(markdown("/Users/kyle/.zshrc"), .none)
        XCTAssertEqual(markdown("/.mdzip-preview/a.png"), .none)
    }

    func testNavigation() {
        let origin = "mdzip-preview://0b5e1c2a-0000-4000-8000-000000000000"
        let page = origin + Rules.escapePath("/Users/kyle/My notes/a.md")
        XCTAssertEqual(page, origin + "/Users/kyle/My%20notes/a.md")
        let cases: [(String, Bool, Rules.Navigation)] = [
            (page, false, .allow),
            (page + "#section", true, .allow),
            (origin + "/Users/kyle/My%20notes/b.md", true, .block),
            (origin + "/.mdzip-preview/file", true, .block),
            // The web images bar's link, which WebKit doesn't report as a click.
            (origin + "/.mdzip-preview/open-in-studio", false, .studio),
            (origin + "/.mdzip-preview/open-in-studio?x", true, .block),
            ("mdzip-preview://another/.mdzip-preview/open-in-studio", true, .block),
            ("https://mdzip.org/", true, .external),
            ("http://example.com/a?b", true, .external),
            ("mailto:someone@example.com", true, .external),
            ("https://mdzip.org/", false, .block),
            ("file:///etc/passwd", true, .block),
            ("javascript:alert(1)", true, .block),
            ("https:///nohost", true, .block),
        ]
        for (url, user, expected) in cases {
            XCTAssertEqual(
                Rules.decideNavigation(URL(string: url), pageURL: URL(string: page), userInitiated: user), expected, url)
        }
        XCTAssertEqual(Rules.decideNavigation(nil, pageURL: nil, userInitiated: true), .block)
    }

    func testMarkdownNames() {
        XCTAssertEqual(Rules.markdownName("README.md"), "README.md")
        XCTAssertEqual(Rules.markdownName("Notes.MARKDOWN"), "Notes.MARKDOWN")
        XCTAssertEqual(Rules.markdownName("notes.mkd"), "notes.md")
        XCTAssertEqual(Rules.markdownName("CHANGELOG"), "CHANGELOG.md")
        XCTAssertEqual(Rules.fileStem("a.b.mdz"), "a.b")
        XCTAssertEqual(Rules.fileStem(".hidden"), ".hidden")
    }

    func testAFileNameCantCloseItsScriptElement() {
        let name = "</script><script>alert(1)</script>"
        let page = Pages.shell(title: "\"x\"<y>", config: .init(file: "f", fileName: name, mermaid: "m", math: "k"), script: "a\"b.js")
        XCTAssertFalse(page.contains("</script><script>alert"))
        XCTAssertTrue(page.contains("<title>&quot;x&quot;&lt;y&gt;</title>"))
        XCTAssertTrue(page.contains("src=\"a&quot;b.js\""))
        XCTAssertTrue(Pages.message(heading: "<b>", detail: "a & b").contains("<h2>&lt;b&gt;</h2><p>a &amp; b</p>"))
    }

    func testThePolicyAllowsNothingFromOutside() {
        XCTAssertTrue(Rules.contentSecurityPolicy.contains("default-src 'none'"))
        XCTAssertFalse(Rules.contentSecurityPolicy.contains("http"))
        XCTAssertFalse(Rules.contentSecurityPolicy.contains("unsafe-eval"))
        XCTAssertEqual(
            Rules.tooLargeMessage(Rules.maxArchiveBytes), "This file is larger than 128 MB, too large to preview.")
    }
}
