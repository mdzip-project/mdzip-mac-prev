// Titles as plain text on one line. Works on Unicode scalars: one Character can be any length.
import Foundation

enum Text {
    /// More of a title or author than any thumbnail has room for.
    static let maxLine = 300
    /// More of a heading than `maxLine` needs, with its marks.
    static let maxHeading = 2000

    typealias Scalars = [Unicode.Scalar]

    private static func string(_ scalars: some Sequence<Unicode.Scalar>) -> String {
        var view = String.UnicodeScalarView()
        view.append(contentsOf: scalars)
        return String(view)
    }

    private static func isSpace(_ c: Unicode.Scalar) -> Bool {
        c.properties.isWhitespace || c.properties.generalCategory == .control
    }

    /// The text with each run of whitespace made one space, and cut at `maxLine`; nil when nothing
    /// is left.
    static func oneLine(_ text: String) -> String? {
        var line: Scalars = []
        for word in text.unicodeScalars.lazy.split(whereSeparator: isSpace) {
            if !line.isEmpty { line.append(" ") }
            line += word.prefix(maxLine)
            if line.count >= maxLine { break }
        }
        return line.isEmpty ? nil : string(line)
    }

    /// The first `# heading` outside a code fence, as plain text.
    static func firstHeading(_ text: String) -> String? {
        var scalars = text.unicodeScalars[...]
        if scalars.first == "\u{FEFF}" { scalars.removeFirst() }
        var inFence = false
        for line in scalars.split(whereSeparator: { $0 == "\n" || $0 == "\r" }) {
            let stripped = trimmed(line)
            if stripped.starts(with: "```".unicodeScalars) || stripped.starts(with: "~~~".unicodeScalars) {
                inFence.toggle()
                continue
            }
            let unindented = line.drop { $0 == " " }
            guard !inFence, line.prefix(4).prefix(while: { $0 == " " }).count <= 3, unindented.first == "#",
                let after = unindented.dropFirst().first, isSpace(after)
            else { continue }
            let rest = trimmed(unindented.dropFirst())
            // A closing "#" run stands apart from the text: "# About C#" has none.
            var open = rest
            while open.last == "#" { open.removeLast() }
            let heading = open.last.map(isSpace) ?? true ? open : rest
            if let heading = oneLine(string(plainText(Array(heading.prefix(maxHeading))[...]))) { return heading }
        }
        return nil
    }

    private static func trimmed(_ line: Substring.UnicodeScalarView) -> Substring.UnicodeScalarView {
        var line = line.drop(while: isSpace)
        while let last = line.last, isSpace(last) { line.removeLast() }
        return line
    }

    /// Markdown's inline text without its marks: emphasis, code, and links and images, of which
    /// only the text stays. An underscore inside a word is part of the word.
    private static func plainText(_ text: ArraySlice<Unicode.Scalar>) -> Scalars {
        var plain: Scalars = []
        func inWord(_ i: Int) -> Bool {
            guard text.indices.contains(i) else { return false }
            return text[i].properties.isAlphabetic || text[i].properties.numericType != nil
        }
        var i = text.startIndex
        while i < text.endIndex {
            let c = text[i]
            let next = i + 1 < text.endIndex ? text[i + 1] : nil
            switch c {
            case "\\" where next.map { $0.isASCII && (33...126).contains($0.value) && !inWord(i + 1) } ?? false:
                plain.append(next!)
                i += 1
            case "*", "`": break
            case "_": if inWord(i - 1), inWord(i + 1) { plain.append(c) }
            case "!" where next == "[" && link(text, i + 1) != nil: break
            case "[":
                if let (labelEnd, end) = link(text, i) {
                    plain += plainText(text[(i + 1)..<labelEnd])
                    i = end
                } else {
                    plain.append(c)
                }
            default: plain.append(c)
            }
            i += 1
        }
        return plain
    }

    /// For the "[" of a `[label](target)`, where its "]" and its ")" are.
    private static func link(_ text: ArraySlice<Unicode.Scalar>, _ start: Int) -> (Int, Int)? {
        func closing(_ from: Int, _ open: Unicode.Scalar, _ close: Unicode.Scalar) -> Int? {
            var depth = 0
            return text[from...].firstIndex {
                depth += $0 == open ? 1 : $0 == close ? -1 : 0
                return depth == 0
            }
        }
        guard let labelEnd = closing(start, "[", "]"), labelEnd + 1 < text.endIndex, text[labelEnd + 1] == "(",
            let end = closing(labelEnd + 1, "(", ")")
        else { return nil }
        return (labelEnd, end)
    }

    /// A file name without its last extension.
    static func fileStem(_ name: String) -> String {
        guard let dot = name.lastIndex(of: "."), dot != name.startIndex else { return name }
        return String(name[..<dot])
    }

    static func isMarkdown(_ path: String) -> Bool {
        let path = path.lowercased()
        return path.hasSuffix(".md") || path.hasSuffix(".markdown")
    }

    /// The spec's support files, which aren't pages of a project.
    static func isSupportFile(_ path: String) -> Bool {
        !path.contains("/") && isMarkdown(path)
            && ["readme", "agents", "license", "changelog", "contributing"].contains(fileStem(path).lowercased())
    }
}
