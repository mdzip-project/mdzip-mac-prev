// Whether an SVG cover can be drawn as a browser would, and soon.
//
// macOS draws nearly all of SVG and never loads anything from outside the file, but nothing can stop
// it once it has started, and a drawing can be small as a file and endless to draw: shapes that
// reuse shapes that reuse shapes, or a filter on each of a thousand shapes. So the work is added up
// beforehand. The costs below are measured (docs/thumbnails.md). What this misses, such as a path
// that crosses itself thousands of times, runs into the time limit in Thumbnail.swift. A port of
// mdzip-win-prev's svg_check.rs, for a renderer that can do more.
import Foundation

enum SVGCheck {
    /// The most work a drawing may be, in bytes of markup, each counted as often as it is drawn. No
    /// more than two or three seconds' worth, for the worst files.
    static let maxWork = 8_000_000
    /// What drawing any element costs, however short its markup.
    static let elementWork = 50
    /// Effects are drawn on a layer of their own, as large as the page.
    static let effectWork = [
        "mask": 20_000, "linearGradient": 4_000, "radialGradient": 4_000, "pattern": 4_000,
    ]
    static let filterStepWork = 60_000
    static let opacityWork = 10_000
    /// How many of an embedded image's pixels are one byte's work.
    static let pixelsPerWork = 64
    /// The longest path from the root through the elements inside each other and those they use.
    static let maxPath = 200
    /// Drawn wrongly: macOS draws nothing in a `switch`.
    static let missing: Set = ["switch", "feImage"]

    private static let dashes = Data("stroke-dasharray".utf8)
    /// As long as `dashes`, and nothing to the renderer.
    private static let noDashes = Data("data-dasharray-x".utf8)

    /// The SVG with its dashed lines made solid. At a thumbnail's size the two hardly differ, and a
    /// line can have any number of dashes.
    static func withoutDashes(_ svg: Data) -> Data {
        var svg = svg
        var from = svg.startIndex
        while let found = svg.range(of: dashes, in: from..<svg.endIndex) {
            svg.replaceSubrange(found, with: noDashes)
            from = found.upperBound
        }
        return svg
    }

    /// Whether to draw this SVG, which has been through `withoutDashes`. `pixels` tells how many
    /// pixels an embedded image has, nil for one that can't be read.
    static func isDrawable(_ svg: Data, pixels: @escaping (Data) -> Int?) -> Bool {
        // XMLParser doesn't report an entity kept in another file. macOS doesn't read it either.
        guard svg.range(of: Data("<!ENTITY".utf8)) == nil else { return false }
        let reader = Reader(pixels: pixels)
        let parser = XMLParser(data: svg)
        parser.shouldProcessNamespaces = true
        parser.shouldResolveExternalEntities = false
        parser.delegate = reader
        guard parser.parse(), !reader.refused, !reader.elements.isEmpty, reader.applyStyleSheet() else { return false }
        var drawing = Drawing(elements: reader.elements, ids: reader.ids)
        return drawing.work(0, path: 0) != nil
    }

    fileprivate struct Element {
        var name: String
        var work: Int
        var children: [Int] = []
        /// The ids its attributes name, as `#id` or `url(#id)`.
        var uses: [String] = []
    }

    private struct Drawing {
        let elements: [Element]
        let ids: [String: [Int]]
        private enum Known { case looking, work(Int), tooMuch }
        private var known: [Int: Known] = [:]

        init(elements: [Element], ids: [String: [Int]]) {
            self.elements = elements
            self.ids = ids
        }

        /// The work of an element with all it holds and uses, or nil when that is over `maxWork` or
        /// the element uses itself.
        mutating func work(_ index: Int, path: Int) -> Int? {
            guard path <= maxPath else { return nil }
            switch known[index] {
            case .work(let work): return work
            case .looking, .tooMuch: return nil
            case nil: break
            }
            known[index] = .looking
            let element = elements[index]
            var total = element.work
            for part in element.children + element.uses.flatMap({ ids[$0] ?? [] }) {
                guard let work = work(part, path: path + 1), total + work <= maxWork else {
                    known[index] = .tooMuch
                    return nil
                }
                total += work
            }
            known[index] = total <= maxWork ? .work(total) : .tooMuch
            return total <= maxWork ? total : nil
        }
    }

    /// Reads the elements, the root first, and which have each id.
    private final class Reader: NSObject, XMLParserDelegate {
        var elements: [Element] = []
        var ids: [String: [Int]] = [:]
        var refused = false
        private var open: [Int] = []
        private var styleSheet = ""
        private let pixels: (Data) -> Int?

        init(pixels: @escaping (Data) -> Int?) { self.pixels = pixels }

        private func refuse(_ parser: XMLParser) {
            refused = true
            parser.abortParsing()
        }

        func parser(
            _ parser: XMLParser, didStartElement name: String, namespaceURI: String?, qualifiedName: String?,
            attributes: [String: String]
        ) {
            guard !missing.contains(name), open.count < maxPath, !elements.isEmpty || name == "svg" else {
                return refuse(parser)
            }
            let index = elements.count
            var element = Element(name: name, work: elementWork + name.utf8.count)
            element.work += name.hasPrefix("fe") ? filterStepWork : effectWork[name] ?? 0
            for (qualified, value) in attributes {
                let attribute = qualified.split(separator: ":").last.map(String.init) ?? qualified
                element.work += attribute.utf8.count + value.utf8.count
                // Dashes that `withoutDashes` missed, in another encoding say; and CSS can write
                // any name with a backslash.
                if attribute == "stroke-dasharray" || !isPlain(value, isCSS: attribute == "style") { return refuse(parser) }
                if attribute == "id" {
                    ids[value, default: []].append(index)
                } else if name == "image", attribute == "href" {
                    // An image outside the file would be drawn as a red cross.
                    guard let image = embedded(value), let count = pixels(image) else { return refuse(parser) }
                    element.work += count / pixelsPerWork
                } else {
                    if attribute == "opacity" || attribute == "style" && value.contains("opacity") {
                        element.work += opacityWork
                    }
                    element.uses += value.split(separator: "#", omittingEmptySubsequences: false).dropFirst().map {
                        String($0.prefix { !$0.isWhitespace && !")'\";".contains($0) })
                    }
                }
            }
            elements.append(element)
            if let parent = open.last { elements[parent].children.append(index) }
            open.append(index)
        }

        func parser(_ parser: XMLParser, didEndElement: String, namespaceURI: String?, qualifiedName: String?) {
            _ = open.popLast()
        }

        func parser(_ parser: XMLParser, foundCharacters text: String) {
            guard let index = open.last else { return }
            elements[index].work += text.utf8.count
            if elements[index].name == "style" { styleSheet += text }
        }

        func parser(_ parser: XMLParser, foundCDATA block: Data) {
            self.parser(parser, foundCharacters: String(decoding: block, as: UTF8.self))
        }

        // Entities can hold any amount of text, and a default attribute isn't seen above.
        func parser(
            _ parser: XMLParser, foundInternalEntityDeclarationWithName: String, value: String?
        ) { refuse(parser) }
        func parser(
            _ parser: XMLParser, foundAttributeDeclarationWithName: String, forElement: String, type: String?,
            defaultValue: String?
        ) { refuse(parser) }

        /// Whether a value has nothing that hides what it says.
        private func isPlain(_ value: String, isCSS: Bool) -> Bool {
            !value.contains("stroke-dasharray") && !(isCSS && (value.contains("\\") || value.contains("/*")))
        }

        /// Which rule goes with which element isn't worked out: any element may have what the sheet
        /// has. False when that could be too much.
        func applyStyleSheet() -> Bool {
            guard !styleSheet.isEmpty else { return true }
            guard !styleSheet.contains("\\"), !styleSheet.contains("stroke-dasharray") else { return false }
            if styleSheet.contains("url") {
                // Gradients and clips by a class are common, and harmless. The others can be nested.
                let nestable: Set = ["mask", "pattern", "filter", "marker"]
                if elements.contains(where: { nestable.contains($0.name) }) { return false }
                for index in elements.indices { elements[index].work += effectWork["linearGradient"]! }
            }
            if styleSheet.contains("opacity") || styleSheet.contains("filter") {
                for index in elements.indices { elements[index].work += opacityWork }
            }
            return true
        }

        /// The bytes of a `data:…;base64,…` address.
        private func embedded(_ address: String) -> Data? {
            let address = address.drop { $0.isWhitespace }
            guard address.hasPrefix("data:"), let comma = address.firstIndex(of: ","),
                address[..<comma].hasSuffix(";base64")
            else { return nil }
            var data = address[address.index(after: comma)...].filter { !$0.isWhitespace && $0 != "=" }
            data += String(repeating: "=", count: (4 - data.utf8.count % 4) % 4)
            return Data(base64Encoded: data)
        }
    }
}
