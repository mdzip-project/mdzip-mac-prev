// The cases of mdzip-win-prev's text.rs.
import Foundation
import MDZip
import XCTest

@testable import MDZipSearch

final class SearchTextTests: XCTestCase {
    private func archive(_ files: [String: String], _ fields: MDZipJSONObject = [:]) throws -> SearchText {
        var builder = MDZipBuilder()
        builder.mode = .project
        builder.metadata = fields
        for (path, text) in files { try builder.addFile(path, text: text) }
        return try SearchText(try builder.build())
    }

    func testEveryDocumentIsRead() throws {
        let found = try archive(["index.md": "One", "deep/er/two.markdown": "Two", "UPPER.MD": "Three", "a.txt": "no"])
        for word in ["One", "Two", "Three"] { XCTAssertTrue(found.text.contains(word), word) }
        XCTAssertFalse(found.text.contains("no"))
    }

    func testSupportFilesAreLeftOutAtTheRootOnly() throws {
        let found = try archive(["index.md": "x", "README.md": "root", "AGENTS.md": "root", "docs/README.md": "inner"])
        XCTAssertFalse(found.text.contains("root"))
        XCTAssertTrue(found.text.contains("inner"))
    }

    func testTheManifest() throws {
        let found = try archive(["index.md": "x"], [
            "title": "Harbor", "description": "About boats", "author": ["name": "Sam"],
            "authors": ["Kim", ["name": "Lee"], 4], "keywords": ["tide", "rope"],
        ])
        XCTAssertEqual(found.title, "Harbor")
        XCTAssertEqual(found.about, "About boats")
        XCTAssertEqual(found.authors, ["Sam", "Kim", "Lee"])
        XCTAssertEqual(found.keywords, ["tide", "rope"])
    }

    func testMarkdownAsWords() {
        for (markdown, words) in [
            ("a _lighthouse_ and __more__", "a  lighthouse  and   more  "),
            ("snake_case stays", "snake_case stays"),
            ("naïve _été_ 灯台", "naïve  été  灯台"),
            ("![x](data:image/png;base64,iVBORw0KGgo=) end", "![x]( ) end"),
            ("data: not one; base64, really", "data: not one; base64, really"),
            ("metadata:image/png;base64,abc", "metadata:image/png;base64,abc"),
            ("null\u{0}byte\tand\nline", "null byte\tand\nline"),
            ("data:a;base64,", " "),
        ] {
            XCTAssertEqual(SearchText.searchable(markdown), words)
        }
    }

    func testALongDocumentIsLeftOutAndTheRestIsNot() throws {
        let long = String(repeating: "word ", count: Int(SearchText.maxDocument) / 5 + 1)
        let found = try archive(["index.md": "short", "long.md": long])
        XCTAssertEqual(found.text, "short\n")
    }

    func testNotAnArchive() {
        XCTAssertThrowsError(try SearchText(Data("hello".utf8)))
    }
}
