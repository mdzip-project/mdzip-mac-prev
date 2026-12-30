// Draws thumbnails and looks at their pixels. The cases of mdzip-win-prev's thumbnail_draw.rs and
// svg_check.rs, and those where macOS differs.
import CoreGraphics
import Foundation
import XCTest

@testable import MDZipThumbnail

final class DrawingTests: XCTestCase {
    private static let tests = URL(fileURLWithPath: #filePath).deletingLastPathComponent()
    private static let resources = tests.deletingLastPathComponent().deletingLastPathComponent()
        .appendingPathComponent("Resources")

    /// Left half red, right half blue, stored on its side: upright, red is on top.
    private let turnedJPEG = try! Data(contentsOf: tests.appendingPathComponent("Files/turned.jpg"))
    private let webP = try! Data(contentsOf: tests.appendingPathComponent("Files/red.webp"))
    private let png = "iVBORw0KGgoAAAANSUhEUgAAAAEAAAABCAYAAAAfFcSJAAAADUlEQVR42mNk+M9QDwADhgGAWjR9awAAAABJRU5ErkJggg=="

    private struct Picture: Equatable {
        var width: Int, height: Int, pixels: [UInt8]

        /// Red, green, blue and alpha at a point given as fractions of the size.
        func at(_ x: Double, _ y: Double) -> [UInt8] {
            let column = Int((x * Double(width - 1)).rounded()), row = Int((y * Double(height - 1)).rounded())
            let i = (row * width + column) * 4
            return Array(pixels[i..<(i + 4)])
        }

        /// How many pixels between two heights are darker than `below`.
        func dark(_ from: Double, _ to: Double, _ below: UInt8) -> Int {
            let start = Int(from * Double(height)) * width * 4, end = Int(to * Double(height)) * width * 4
            return stride(from: start, to: end, by: 4).filter { pixels[$0 + 3] == 255 && pixels[$0 + 1] < below }.count
        }
    }

    private func draw(
        _ title: String, _ meta: String? = nil, _ cover: Data? = nil, points: Double = 256, scale: Double = 1,
        seconds: Double = 20, overrun: () -> Void = { XCTFail("too slow") }
    ) throws -> Picture {
        let size = Thumbnail.size(fitting: CGSize(width: points, height: points))
        let image = try XCTUnwrap(Thumbnail.image(
            Page(title: title, meta: meta, cover: cover), size: size, scale: scale, resources: Self.resources,
            seconds: seconds, overrun: overrun))
        var pixels = [UInt8](repeating: 0, count: image.width * image.height * 4)
        let context = CGContext(
            data: &pixels, width: image.width, height: image.height, bitsPerComponent: 8, bytesPerRow: image.width * 4,
            space: CGColorSpace(name: CGColorSpace.sRGB)!, bitmapInfo: CGImageAlphaInfo.premultipliedLast.rawValue)!
        context.draw(image, in: CGRect(x: 0, y: 0, width: image.width, height: image.height))
        return Picture(width: image.width, height: image.height, pixels: pixels)
    }

    private func isRed(_ p: [UInt8]) -> Bool { p[0] > 180 && p[1] < 80 && p[2] < 80 && p[3] == 255 }
    private func isBlue(_ p: [UInt8]) -> Bool { p[2] > 180 && p[0] < 80 && p[1] < 80 && p[3] == 255 }

    func testPageWithTitleAuthorAndIcon() throws {
        let page = try draw("A title", "An author"), without = try draw("A title")
        XCTAssertEqual([page.width, page.height], [200, 256])
        XCTAssertEqual(page.at(0, 0)[3], 0, "round corner")
        XCTAssertEqual(page.at(0.5, 0.05), [255, 255, 255, 255], "white page")
        XCTAssertGreaterThan(page.dark(0.1, 0.23, 100), 50, "title")
        XCTAssertGreaterThan(page.dark(0.255, 0.35, 160), 50, "author")
        XCTAssertEqual(without.dark(0.255, 0.31, 160), 0, "no author")
        XCTAssertNotEqual(page.at(0.8, 0.85), [255, 255, 255, 255], "icon")
    }

    func testLongTitlesStopAtThreeLines() throws {
        let line = 0.1 * 1.25
        for title in [String(repeating: "many words that wrap ", count: 20), String(repeating: "x", count: 300), String(repeating: "字", count: 300)] {
            let page = try draw(title)
            XCTAssertGreaterThan(page.dark(0.1 + 2 * line, 0.1 + 3 * line, 100), 50, "third line: \(title)")
            XCTAssertEqual(page.dark(0.1 + 3 * line + 0.01, 0.1 + 3 * line + 0.08, 100), 0, "no fourth: \(title)")
        }
    }

    func testEverySizeDraws() throws {
        for (points, scale) in [(1, 1), (16, 1), (32, 2), (48, 1), (96, 2), (256, 2), (1024, 2)] as [(Double, Double)] {
            XCTAssertEqual(try draw("Title", "Author", nil, points: points, scale: scale).height, Int(points * scale))
        }
        _ = try draw("")
        XCTAssertEqual(Thumbnail.size(fitting: CGSize(width: 78, height: 500)), CGSize(width: 78, height: 100))
    }

    func testImageCoversFillThePageUpright() throws {
        let page = try draw("T", nil, turnedJPEG)
        for x in [0.1, 0.6] { XCTAssertTrue(isRed(page.at(x, 0.3)), "\(page.at(x, 0.3))") }
        for x in [0.1, 0.9] { XCTAssertTrue(isBlue(page.at(x, 0.65)), "\(page.at(x, 0.65))") }
        // The title's strip.
        XCTAssertGreaterThan(page.at(0.9, 0.93)[0], 200)
        XCTAssertGreaterThan(page.dark(0.8, 0.97, 100), 10)
        XCTAssertTrue(isRed(try draw("T", nil, webP).at(0.1, 0.5)))
    }

    // MARK: SVG

    private let red = "<rect width='78' height='100' fill='#dc1414'/>"

    private func svg(_ inner: String, _ root: String = "viewBox='0 0 78 100'") -> String {
        "<svg xmlns='http://www.w3.org/2000/svg' xmlns:xlink='http://www.w3.org/1999/xlink' \(root)>\(inner)</svg>"
    }

    private func drawable(_ svg: String) -> Bool {
        SVGCheck.isDrawable(SVGCheck.withoutDashes(Data(svg.utf8))) { _ in 0 }
    }

    func testSVGCoversFillThePage() throws {
        let shapes = "<rect width='100' height='100' fill='#dc1414'/><rect x='100' width='100' height='100' fill='#1414dc'/>"
        for root in [
            "viewBox='0 0 200 100'", "width='200' height='100'", "width='400px' height='200px' viewBox='0 0 200 100'",
            "width='100%' height='100%' viewBox='0 0 200 100'",
        ] {
            let page = try draw("T", nil, Data(svg(shapes, root).utf8))
            XCTAssertTrue(isRed(page.at(0.05, 0.05)) && isRed(page.at(0.45, 0.5)), root)
            XCTAssertTrue(isBlue(page.at(0.55, 0.5)) && isBlue(page.at(0.95, 0.6)), root)
        }
    }

    func testWhatMacOSDraws() throws {
        for inner in [
            "<style>.a{fill:#dc1414}</style><rect class='a' width='78' height='100'/>",
            "<style><![CDATA[.a{fill:url(#g)}]]></style><defs><linearGradient id='g'><stop stop-color='#dc1414'/></linearGradient></defs><rect class='a' width='78' height='100'/>",
            "<defs><mask id='m'><rect width='78' height='100' fill='white'/></mask></defs><rect mask='url(#m)' width='78' height='100' fill='#dc1414'/>",
            "<defs><pattern id='p' width='10' height='10' patternUnits='userSpaceOnUse'>\(red)</pattern></defs><rect width='78' height='100' fill='url(#p)'/>",
            "<defs><filter id='f'><feOffset dx='0'/></filter></defs><g filter='url(#f)'>\(red)</g>",
            red + "<image width='1' height='1' xlink:href='data:image/png;base64,\(png)'/>",
        ] {
            XCTAssertTrue(isRed(try draw("T", nil, Data(svg(inner).utf8)).at(0.2, 0.5)), inner)
        }
        let plain = try draw("T", nil, Data(svg(red).utf8))
        XCTAssertNotEqual(try draw("T", nil, Data(svg(red + "<text x='9' y='50' fill='white'>Words</text>").utf8)), plain, "text")
    }

    func testCoversThatCannotBeDrawnAreLeftOut() throws {
        let plain = try draw("T", "A")
        let outside = Self.tests.appendingPathComponent("Files/turned.jpg")
        let bomb = "<!DOCTYPE svg [<!ENTITY a \"\(String(repeating: "x", count: 1000))\"><!ENTITY b \"\(String(repeating: "&a;", count: 1000))\">]>"
            + svg("<desc>\(String(repeating: "&b;", count: 1000))</desc>\(red)")
        for cover in [
            "not an image", "", "%PDF-1.4", "<html/>", bomb,
            svg("<rect").replacingOccurrences(of: "</svg>", with: ""),
            svg(red, "width='1e30' height='1e-30' viewBox='0 0 78 100'"),
            svg("<g id='a'><use href='#a'/></g>" + red),
            svg("<switch><g>\(red)</g></switch>"),
            svg("<g/>"),
            svg(red + "<image width='78' height='60' xlink:href='\(outside.path)'/>"),
            svg(red + "<image width='78' height='60' href='\(outside.absoluteString)'/>"),
            svg(red + "<image width='78' height='60' href='https://example.com/a.png'/>"),
            // An image that is itself an SVG isn't looked into.
            svg(red + "<image width='78' height='60' href='data:image/svg+xml;base64,\(Data(svg(red).utf8).base64EncodedString())'/>"),
        ] {
            XCTAssertEqual(try draw("T", "A", Data(cover.utf8)), plain, String(cover.prefix(250)))
        }
        XCTAssertEqual(try draw("T", "A", turnedJPEG.prefix(200)), plain)
    }

    /// `levels` of groups, each holding ten of the one before.
    private func nested(_ levels: Int, _ group: String, _ part: (Int) -> String) -> String {
        var defs = "<\(group) id='g0'><rect width='9' height='9'/></\(group)>"
        for level in 1...levels {
            defs += "<\(group) id='g\(level)'>\(String(repeating: part(level - 1), count: 10))</\(group)>"
        }
        return svg("<defs>\(defs)</defs>\(part(levels))")
    }

    func testShapesMayBeReusedButNotWithoutEnd() {
        let glyphs = String(repeating: "<use xlink:href='#a' x='9'/>", count: 5000)
        XCTAssertTrue(drawable(svg("<defs><path id='a' d='M0 0L9 9z'/></defs>\(glyphs)")))
        let parts: [(Int) -> String] = [
            { "<use xlink:href='#g\($0)'/>" }, { "<use href='#g\($0)'/>" }, { "<use href='&#35;g\($0)'/>" },
            { "<g style=\"clip-path: url( '#g\($0)' )\"/>" },
        ]
        for part in parts {
            XCTAssertTrue(drawable(nested(3, "g", part)))
            XCTAssertFalse(drawable(nested(6, "g", part)))
            XCTAssertFalse(drawable(nested(60, "g", part)))
        }
        XCTAssertFalse(drawable(nested(6, "g") { "<use href='#g\($0)'/><!-- <g id='g\($0)'/> -->" }), "comments")
        XCTAssertFalse(drawable(nested(3, "mask") { "<rect width='9' height='9' mask='url(#g\($0))'/>" }))
        // An id given twice counts twice.
        XCTAssertFalse(drawable(nested(6, "g") { "<use href='#g\($0)'/>" }.replacingOccurrences(of: "</defs>", with: "<g id='g3'/></defs>")))
    }

    func testEffectsCostMoreThanTheirMarkup() {
        let blurs = { (count: Int) in
            self.svg("<defs><filter id='f'><feGaussianBlur stdDeviation='5'/></filter></defs>" + String(repeating: "<rect filter='url(#f)' width='78' height='100'/>", count: count))
        }
        XCTAssertTrue(drawable(blurs(50)) && !drawable(blurs(500)))
        let faded = { (count: Int) in self.svg(String(repeating: "<g opacity='.5'>\(self.red)</g>", count: count)) }
        XCTAssertTrue(drawable(faded(300)) && !drawable(faded(3000)))
        let byClass = { (count: Int) in
            self.svg("<style>.a{opacity:.5}</style>" + String(repeating: "<g class='a'>\(self.red)</g>", count: count))
        }
        XCTAssertTrue(drawable(byClass(100)) && !drawable(byClass(3000)))
    }

    func testElementsMayNotNestTooDeep() {
        let deep = { (count: Int) in
            self.svg(String(repeating: "<g>", count: count) + String(repeating: "</g>", count: count))
        }
        XCTAssertTrue(drawable(deep(100)) && !drawable(deep(300)) && !drawable(deep(200_000)))
        // A long chain of uses, which the depth alone doesn't show.
        XCTAssertFalse(drawable(svg((1..<20_000).map { "<g id='c\($0 - 1)'><use href='#c\($0)'/></g>" }.joined())))
    }

    func testACoverThatTakesTooLongIsLeftOut() throws {
        // Lines that cross each other everywhere.
        let lines = (0..<2000).map { "L\($0 * 37 % 78) \($0 * 61 % 100)" }.joined()
        let cover = Data(svg("<path fill='#dc1414' d='M0 0\(lines)'/>").utf8)
        var overran = false
        let start = Date()
        let page = try draw("T", "A", cover, scale: 4, seconds: 0.02) { overran = true }
        XCTAssertLessThan(Date().timeIntervalSince(start), 1)
        XCTAssertTrue(overran)
        XCTAssertEqual(page, try draw("T", "A", scale: 4))
    }

    func testDashesBecomeSolid() {
        let dashed = svg("<style>g{stroke-dasharray:1}</style><path stroke-dasharray='1 1' d='M0 0L9 9'/><path style='stroke-dasharray:1' d='M0 0L9 9'/>")
        XCTAssertFalse(String(decoding: SVGCheck.withoutDashes(Data(dashed.utf8)), as: UTF8.self).contains("stroke-dash"))
        XCTAssertTrue(drawable(dashed))
        XCTAssertFalse(SVGCheck.isDrawable(Data(dashed.utf8)) { _ in 0 })
        XCTAssertFalse(drawable(svg("<style>g{stroke-d\\61sharray:1}</style>")), "escaped")
        let utf16 = "<?xml version='1.0' encoding='UTF-16'?>\(svg("<path stroke-dasharray='1' d='M0 0L9 9'/>"))"
        XCTAssertFalse(SVGCheck.isDrawable(SVGCheck.withoutDashes(utf16.data(using: .utf16)!)) { _ in 0 }, "UTF-16")
    }

    func testEmbeddedImagesCountByTheirPixels() {
        let with = { (href: String, pixels: Int?) in
            SVGCheck.isDrawable(Data(self.svg("<image xlink:href='\(href)'/>").utf8)) {
                XCTAssertEqual($0, Data("hello".utf8))
                return pixels
            }
        }
        XCTAssertTrue(with("data:image/png;base64,aGVsbG8=", 100_000_000))
        XCTAssertTrue(with("data:image/png;base64,aGVs&#xA;bG8", 0))
        XCTAssertFalse(with("data:image/png;base64,aGVsbG8=", 1_000_000_000))
        XCTAssertFalse(with("data:image/png;base64,aGVsbG8=", nil))
        XCTAssertFalse(with("data:image/svg+xml,%3Csvg/%3E", 0))
    }

    func testDeclarationsInTheFileAreRefused() {
        XCTAssertTrue(drawable("<!DOCTYPE svg PUBLIC '-//W3C//DTD SVG 1.1//EN' 'http://www.w3.org/Graphics/SVG/1.1/DTD/svg11.dtd'>" + svg(red)))
        for declaration in ["<!ENTITY a 'x'>", "<!ENTITY a SYSTEM 'file:///etc/hosts'>", "<!ATTLIST g filter CDATA 'url(#f)'>"] {
            XCTAssertFalse(drawable("<!DOCTYPE svg [\(declaration)]>" + svg(red)), declaration)
        }
    }
}
