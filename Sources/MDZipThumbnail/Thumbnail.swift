// Draws a page as a thumbnail, with the layout and colors of mdzip-win-prev's thumbnail_draw.rs.
import AppKit
import CoreText
import ImageIO

public enum Thumbnail {
    static let aspect = 0.78
    static let icon = "mdz.png"

    private static func gray(_ shade: CGFloat, _ alpha: CGFloat = 1) -> CGColor {
        CGColor(srgbRed: shade, green: shade, blue: shade, alpha: alpha)
    }
    private static let paper = gray(1), panel = gray(1, 0.92), edge = gray(0, 0.3)
    private static let ink = gray(0.17), muted = gray(0.37), rule = gray(0.82)

    /// The size of a page, in points, that fits in `space`.
    public static func size(fitting space: CGSize) -> CGSize {
        let height = min(space.height, space.width / aspect).rounded(.down)
        return CGSize(width: max(1, (height * aspect).rounded()), height: max(1, height))
    }

    static func context(width: Int, height: Int) -> CGContext? {
        CGContext(
            data: nil, width: width, height: height, bitsPerComponent: 8, bytesPerRow: 0,
            space: CGColorSpace(name: CGColorSpace.sRGB)!, bitmapInfo: CGImageAlphaInfo.premultipliedLast.rawValue)
    }

    /// The page as an image of `size` points at `scale` pixels to the point. `resources` is the
    /// folder with the MDZip icon.
    ///
    /// A cover that takes longer than `seconds` is left out, and `overrun` is called. Nothing can stop
    /// its drawing, but macOS suspends the extension whenever it has no thumbnail to make. (Don't end
    /// the process instead: suspended first, it would do so when the next request wakes it, and lose
    /// that one.)
    public static func image(
        _ page: Page, size: CGSize, scale: CGFloat, resources: URL, seconds: Double = 3, overrun: () -> Void
    ) -> CGImage? {
        let (width, height) = (Int((size.width * scale).rounded()), Int((size.height * scale).rounded()))
        guard width > 0, height > 0, let context = context(width: width, height: height) else { return nil }
        var cover: CGImage?
        if let bytes = page.cover {
            switch inTime(seconds, { Cover.image(bytes, width: width, height: height) }) {
            case .some(let image): cover = image
            case .none: overrun()
            }
        }
        // Points, from the top left.
        context.translateBy(x: 0, y: CGFloat(height))
        context.scaleBy(x: scale, y: -scale)
        Canvas(context: context, scale: scale, icon: icon(in: resources)).draw(page, cover: cover, size: size)
        return context.makeImage()
    }

    private final class Box<Value> { var value: Value? }

    /// What `body` gives, or nil if it takes longer than `seconds`. It runs on a thread with the
    /// main thread's stack: a queue's threads have a sixteenth of that, and SVGs can nest.
    private static func inTime<Value>(_ seconds: Double, _ body: @escaping () -> Value) -> Value? {
        let box = Box<Value>(), done = DispatchSemaphore(value: 0)
        let thread = Thread {
            box.value = autoreleasepool(invoking: body)
            done.signal()
        }
        thread.stackSize = 8 << 20
        thread.qualityOfService = .userInitiated
        thread.start()
        return done.wait(timeout: .now() + seconds) == .success ? box.value : nil
    }

    private static func icon(in resources: URL) -> CGImage? {
        CGImageSourceCreateWithURL(resources.appendingPathComponent(icon) as CFURL, nil)
            .flatMap { CGImageSourceCreateImageAtIndex($0, 0, nil) }
    }

    /// Text laid out in lines.
    private struct Block {
        var lines: [CTLine]
        var pixels: CGFloat
        /// The same for every line: characters from another font (Chinese, emoji) would otherwise
        /// make theirs taller.
        var lineHeight: CGFloat { pixels * 1.25 }
        var height: CGFloat { lineHeight * CGFloat(lines.count) }
    }

    private struct Canvas {
        let context: CGContext
        let scale: CGFloat
        let icon: CGImage?

        func draw(_ page: Page, cover: CGImage?, size: CGSize) {
            let (width, height) = (size.width, size.height)
            let small = height < 96
            let titleSize = height * (small ? 0.13 : 0.1)
            let metaSize = height * 0.075
            let meta = small ? nil : page.meta
            let mark = max(min(12, height * 0.3), height * 0.2).rounded(.down)
            let border: CGFloat = small ? 1 : 2
            let radius = max(1, height * 0.03)
            let hairline = 1 / scale
            let outline = CGPath(
                roundedRect: CGRect(origin: .zero, size: size).insetBy(dx: hairline / 2, dy: hairline / 2),
                cornerWidth: radius, cornerHeight: radius, transform: nil)

            context.saveGState()
            context.addPath(outline)
            context.clip()
            fill(CGRect(origin: .zero, size: size), paper)
            let markAt: CGPoint
            if let cover {
                draw(cover, in: CGRect(origin: .zero, size: size))
                // The title, in a strip along the bottom.
                let pad = height * 0.06
                let inner = width - 2 * pad
                let title = block(page.title, inner, titleSize * 0.9, .semibold, ink, lines: 2)
                let meta = meta.map { block($0, inner, metaSize, .regular, muted, lines: 1) }
                let top = snapped(height - title.height - (meta?.height ?? 0) - 2 * pad)
                fill(CGRect(x: 0, y: top, width: width, height: height - top), panel)
                draw(title, x: pad, y: top + pad)
                if let meta { draw(meta, x: pad, y: top + pad + title.height) }
                markAt = CGPoint(x: snapped(width - mark - height * 0.05), y: snapped(height * 0.05))
                context.addPath(CGPath(
                    roundedRect: CGRect(x: markAt.x, y: markAt.y, width: mark, height: mark).insetBy(dx: -border, dy: -border),
                    cornerWidth: radius, cornerHeight: radius, transform: nil))
                context.setFillColor(panel)
                context.fillPath()
            } else {
                let pad = height * 0.1
                let inner = width - 2 * pad
                var y = pad
                let title = block(page.title, inner, titleSize, .semibold, ink, lines: small ? 2 : 3)
                draw(title, x: pad, y: y)
                y += title.height
                if let meta {
                    y += height * 0.03
                    let meta = block(meta, inner, metaSize, .regular, muted, lines: 1)
                    draw(meta, x: pad, y: y)
                    y += meta.height
                }
                // A few lines of "text" below, where there's room.
                y += height * 0.09
                let bottom = height - mark - height * 0.1
                let bar = max(1, height * 0.025)
                for line in 0..<6 where !small && y + bar <= bottom {
                    fill(CGRect(x: pad, y: y, width: inner * (line % 3 == 2 ? 0.7 : 1), height: bar), rule)
                    y += height * 0.07
                }
                markAt = CGPoint(x: snapped(width - mark - height * 0.06), y: snapped(height - mark - height * 0.06))
            }
            if let icon { draw(icon, in: CGRect(origin: markAt, size: CGSize(width: mark, height: mark))) }
            context.restoreGState()

            context.addPath(outline)
            context.setStrokeColor(edge)
            context.setLineWidth(hairline)
            context.strokePath()
        }

        /// On a whole pixel.
        private func snapped(_ value: CGFloat) -> CGFloat { (value * scale).rounded() / scale }

        private func fill(_ area: CGRect, _ color: CGColor) {
            context.setFillColor(color)
            context.fill(area)
        }

        private func draw(_ image: CGImage, in area: CGRect) {
            context.saveGState()
            context.interpolationQuality = .high
            context.translateBy(x: area.minX, y: area.maxY)
            context.scaleBy(x: 1, y: -1)
            context.draw(image, in: CGRect(origin: .zero, size: area.size))
            context.restoreGState()
        }

        /// Wrapped text, at most `lines` lines, ending in "…" when there's more.
        private func block(
            _ text: String, _ width: CGFloat, _ pixels: CGFloat, _ weight: NSFont.Weight, _ color: CGColor, lines: Int
        ) -> Block {
            let attributes: [NSAttributedString.Key: Any] = [
                .font: NSFont.systemFont(ofSize: pixels, weight: weight),
                NSAttributedString.Key(kCTForegroundColorAttributeName as String): color,
            ]
            let string = NSAttributedString(string: text, attributes: attributes)
            let typesetter = CTTypesetterCreateWithAttributedString(string)
            var block = Block(lines: [], pixels: pixels)
            var start = 0
            while start < string.length, block.lines.count < lines {
                // Breaks inside a word that is wider than the line.
                let count = max(1, CTTypesetterSuggestLineBreak(typesetter, start, Double(width)))
                if block.lines.count == lines - 1, start + count < string.length {
                    let rest = CTTypesetterCreateLine(typesetter, CFRange(location: start, length: 0))
                    let more = CTLineCreateWithAttributedString(NSAttributedString(string: "…", attributes: attributes))
                    block.lines.append(CTLineCreateTruncatedLine(rest, Double(width), .end, more) ?? more)
                    break
                }
                block.lines.append(CTTypesetterCreateLine(typesetter, CFRange(location: start, length: count)))
                start += count
            }
            return block
        }

        private func draw(_ block: Block, x: CGFloat, y: CGFloat) {
            context.textMatrix = CGAffineTransform(scaleX: 1, y: -1)
            for (index, line) in block.lines.enumerated() {
                context.textPosition = CGPoint(x: x, y: y + block.lineHeight * CGFloat(index) + block.pixels)
                CTLineDraw(line, context)
            }
        }
    }
}
