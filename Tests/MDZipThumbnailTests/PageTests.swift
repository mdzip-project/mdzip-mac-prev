// The cases of mdzip-win-prev's thumbnail.rs.
import Foundation
import MDZip
import XCTest

@testable import MDZipThumbnail

final class PageTests: XCTestCase {
    private func zip(_ files: [String: String], manifest: String? = nil) -> Data {
        var entries = files.sorted { $0.key < $1.key }.map { (name: $0.key, data: Data($0.value.utf8)) }
        if let manifest { entries.append(("manifest.json", Data(manifest.utf8))) }
        return RawZip.build(entries)
    }

    private func page(_ files: [String: String], _ fields: String? = nil) throws -> Page {
        let manifest = fields.map { #"{"spec":{"version":"1.1.0"},\#($0)}"# }
        return try Page.describe(zip(files, manifest: manifest), fileName: "My file.v2.mdz")
    }

    func testManifestTitleAndAuthor() throws {
        let page = try page(["index.md": "# Other"], #""title":" Lake trip\n plan ","author":{"name":"Sam"}"#)
        XCTAssertEqual(page, Page(title: "Lake trip plan", meta: "Sam"))
    }

    func testHeadingWhenTheManifestHasNoTitle() throws {
        let text = "```\n# not this\n```\n#nor this\n    # nor this\n## Sub\n# Real *title* #\n"
        XCTAssertEqual(try page(["doc.md": text], #""entryPoint":"doc.md""#).title, "Real title")
        XCTAssertEqual(try page(["doc.md": text], #""title":"  ""#).title, "Real title")
        XCTAssertEqual(try page(["doc.md": "\u{FEFF}# First line"]).title, "First line")
        XCTAssertEqual(try page(["doc.md": "Text\r\n\r\n# Windows lines\r\nMore"]).title, "Windows lines")
    }

    func testHeadingsAsPlainText() {
        for (markdown, plain) in [
            ("my_file_name", "my_file_name"),
            ("_All_ **of** `it`, __and__ more", "All of it, and more"),
            ("The [Guide](https://a.b/c_(d)) to ![a *logo*](x.png) it", "The Guide to a logo it"),
            ("[![badge](b.svg)](https://a.b) Tool", "badge Tool"),
            ("[draft] [ ] plan (v2)", "[draft] [ ] plan (v2)"),
            ("About C#", "About C#"),
            ("Closed ##", "Closed"),
            (#"snake\_case \*starred\*"#, "snake_case *starred*"),
        ] {
            XCTAssertEqual(Text.firstHeading("# \(markdown)"), plain)
        }
        // Many brackets are cut short rather than searched over and over.
        XCTAssertNotNil(Text.firstHeading("# " + String(repeating: "[", count: 1_000_000)))
    }

    func testAHugeManifestIsRefusedUnread() throws {
        func padded(_ size: Int) -> Data {
            zip(["index.md": "# A"], manifest: #"{"spec":{"version":"1.1.0"},"title":"Big"}"# + String(repeating: " ", count: size))
        }
        XCTAssertEqual(try Page.describe(padded(1000), fileName: "a.mdz").title, "Big")
        XCTAssertThrowsError(try Page.describe(padded(Int(Page.maxText)), fileName: "a.mdz")) {
            XCTAssertTrue(($0 as? ThumbnailError)?.message.contains("manifest.json is larger") ?? false)
        }
    }

    func testEntryPointDiscoveryWithoutAManifest() throws {
        XCTAssertEqual(try page(["README.md": "# Support file", "notes.md": "# The notes"]).title, "The notes")
    }

    func testFileNameLast() throws {
        XCTAssertEqual(try page(["a.md": "no heading", "b.md": "none here"]).title, "My file.v2")
        let long = "# Too far in\n" + String(repeating: "x", count: Int(Page.maxText))
        XCTAssertEqual(try page(["index.md": long]).title, "My file.v2")
    }

    func testProjectCountsPagesButNotSupportFiles() throws {
        let files = ["index.md": "", "guide/a.md": "", "guide/b.markdown": "", "README.md": "", "AGENTS.md": "", "x.png": ""]
        XCTAssertEqual(try page(files, #""mode":"project","title":"Help","author":"Docs team""#).meta, "Docs team · 3 pages")
        XCTAssertEqual(try page(["index.md": ""], #""mode":"project","title":"Help""#).meta, "1 page")
        // A document's other files aren't pages.
        XCTAssertNil(try page(files, #""title":"Help""#).meta)
    }

    func testAuthors() {
        XCTAssertEqual(Page.author([["name": "A"], "B", ["email": "c"], 4]), "A, B")
        XCTAssertNil(Page.author(["name": ""]))
        XCTAssertNil(Page.author(7))
    }

    func testCover() throws {
        let files = ["index.md": "", "images/c.png": "the image"]
        func cover(_ path: String) throws -> Data? { try page(files, #""title":"T","cover":"\#(path)""#).cover }
        XCTAssertEqual(try cover("images/c.png"), Data("the image".utf8))
        XCTAssertEqual(try cover("./images/c.png"), Data("the image".utf8))
        XCTAssertNil(try cover("images/none.png"))
    }

    func testLongTextIsCut() {
        XCTAssertLessThan(Text.oneLine(String(repeating: "word ", count: 100_000))!.count, Text.maxLine + 6)
        XCTAssertEqual(Text.oneLine(String(repeating: "é", count: 100_000))!.count, Text.maxLine)
        // One character, however many accents it has.
        XCTAssertLessThanOrEqual(Text.oneLine("e" + String(repeating: "\u{301}", count: 100_000))!.unicodeScalars.count, Text.maxLine)
        XCTAssertNil(Text.oneLine(" \n\t"))
    }

    func testBrokenArchivesAreRefused() throws {
        let good = zip(["index.md": "# A"])
        for bytes in [
            Data("not a zip".utf8), Data(), good.prefix(good.count / 2),
            zip(["index.md": "# A"], manifest: #"{"spec":{"version":"1.1.0"},"mode":"slides"}"#),
            zip(["index.md": "# A"], manifest: "{no"),
        ] {
            XCTAssertThrowsError(try Page.describe(Data(bytes), fileName: "a.mdz"))
        }
    }

    func testReadingAFile() throws {
        let folder = FileManager.default.temporaryDirectory.appendingPathComponent(UUID().uuidString)
        try FileManager.default.createDirectory(at: folder, withIntermediateDirectories: true)
        defer { try? FileManager.default.removeItem(at: folder) }
        let file = folder.appendingPathComponent("Real.mdz"), link = folder.appendingPathComponent("Link.mdz")
        try zip(["index.md": "no heading"]).write(to: file)
        try FileManager.default.createSymbolicLink(at: link, withDestinationURL: file)
        XCTAssertEqual(try Page.read(file).title, "Real")
        XCTAssertEqual(try Page.read(link).title, "Link")
        XCTAssertThrowsError(try Page.read(folder))
        let large = folder.appendingPathComponent("Large.mdz")
        XCTAssertTrue(FileManager.default.createFile(atPath: large.path, contents: nil))
        try FileHandle(forWritingTo: large).truncate(atOffset: UInt64(Page.maxArchiveBytes) + 1)
        XCTAssertEqual((try? Page.read(large)), nil)
    }
}
