// The cover image, scaled to fill the page and cropped evenly to it. A cover that can't be drawn is
// left out, and the page is drawn without one.
import AppKit
import ImageIO
import UniformTypeIdentifiers

enum Cover {
    /// A cover with more pixels isn't decoded.
    static let maxPixels = 100_000_000
    /// A photo far wider or taller than the page isn't decoded any larger than this.
    static let maxSide = 8192.0
    /// A larger SVG isn't parsed.
    static let maxSVGBytes = 4 * 1024 * 1024
    /// An SVG scaled to more than this isn't drawn: its own size is all but zero, or its sides
    /// differ absurdly.
    static let maxSVGSide = 1e6

    static func image(_ bytes: Data, width: Int, height: Int) -> CGImage? {
        guard let context = Thumbnail.context(width: width, height: height) else { return nil }
        let page = CGSize(width: width, height: height)
        if let source = source(bytes) {
            guard let picture = picture(source, filling: page) else { return nil }
            context.interpolationQuality = .high
            context.draw(picture, in: area(filling: page, by: CGSize(width: picture.width, height: picture.height)))
        } else {
            guard drawSVG(bytes, in: context, filling: page) else { return nil }
        }
        return context.makeImage()
    }

    /// Where something of this size goes to fill the page.
    private static func area(filling page: CGSize, by size: CGSize) -> CGRect {
        let scale = max(page.width / size.width, page.height / size.height)
        let (width, height) = (size.width * scale, size.height * scale)
        return CGRect(x: (page.width - width) / 2, y: (page.height - height) / 2, width: width, height: height)
    }

    /// An image file's first image, whatever ImageIO reads: PNG, JPEG, GIF, WebP, HEIC, AVIF and more.
    private static func source(_ bytes: Data) -> CGImageSource? {
        guard let source = CGImageSourceCreateWithData(bytes as CFData, nil),
            let type = CGImageSourceGetType(source), UTType(type as String)?.conforms(to: .image) == true,
            UTType(type as String)?.conforms(to: .svg) == false, CGImageSourceGetCount(source) > 0
        else { return nil }
        return source
    }

    private static func pixelSize(_ source: CGImageSource) -> (width: Int, height: Int, orientation: Int)? {
        let properties = CGImageSourceCopyPropertiesAtIndex(source, 0, nil) as? [CFString: Any]
        guard let width = properties?[kCGImagePropertyPixelWidth] as? Int,
            let height = properties?[kCGImagePropertyPixelHeight] as? Int, width > 0, height > 0,
            !width.multipliedReportingOverflow(by: height).overflow
        else { return nil }
        return (width, height, properties?[kCGImagePropertyOrientation] as? Int ?? 1)
    }

    /// The image, upright and no larger than the page needs.
    private static func picture(_ source: CGImageSource, filling page: CGSize) -> CGImage? {
        guard let (width, height, orientation) = pixelSize(source), width * height <= maxPixels else { return nil }
        // Orientations 5 to 8 are photos stored on their side.
        let upright = orientation > 4 ? CGSize(width: height, height: width) : CGSize(width: width, height: height)
        let filled = area(filling: page, by: upright)
        let options: [CFString: Any] = [
            kCGImageSourceCreateThumbnailFromImageAlways: true,
            kCGImageSourceCreateThumbnailWithTransform: true,
            kCGImageSourceThumbnailMaxPixelSize: min(max(filled.width, filled.height).rounded(.up), maxSide),
        ]
        return CGImageSourceCreateThumbnailAtIndex(source, 0, options as CFDictionary)
    }

    private static func drawSVG(_ bytes: Data, in context: CGContext, filling page: CGSize) -> Bool {
        guard bytes.count <= maxSVGBytes else { return false }
        let bytes = SVGCheck.withoutDashes(bytes)
        let drawable = SVGCheck.isDrawable(bytes) { image in
            source(image).flatMap(pixelSize).map { $0.width * $0.height }
        }
        // Only an SVG gets here, though NSImage reads other files too.
        guard drawable, let image = NSImage(data: bytes) else { return false }
        let (size, area) = (image.size, Self.area(filling: page, by: image.size))
        guard size.width > 0, size.height > 0, area.width <= maxSVGSide, area.height <= maxSVGSide else { return false }
        NSGraphicsContext.saveGraphicsState()
        defer { NSGraphicsContext.restoreGraphicsState() }
        NSGraphicsContext.current = NSGraphicsContext(cgContext: context, flipped: false)
        image.draw(in: area)
        return !isBlank(context)
    }

    /// Whether nothing was drawn: the file had only what macOS can't draw.
    private static func isBlank(_ context: CGContext) -> Bool {
        guard let data = context.data else { return true }
        return UnsafeRawBufferPointer(start: data, count: context.bytesPerRow * context.height).allSatisfy { $0 == 0 }
    }
}
