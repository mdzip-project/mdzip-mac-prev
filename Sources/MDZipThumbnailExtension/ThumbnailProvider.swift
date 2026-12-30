import CoreGraphics
import MDZipThumbnail
import os
import QuickLookThumbnailing

@objc(ThumbnailProvider)
final class ThumbnailProvider: QLThumbnailProvider {
    private let log = Logger(subsystem: "org.mdzip.preview", category: "thumbnail")

    override func provideThumbnail(
        for request: QLFileThumbnailRequest, _ handler: @escaping (QLThumbnailReply?, Error?) -> Void
    ) {
        // Read with: log show --last 5m --predicate 'subsystem == "org.mdzip.preview"'
        // File names stay out of the log.
        do {
            let page = try Page.read(request.fileURL)
            let size = Thumbnail.size(fitting: request.maximumSize)
            let resources = Bundle.main.resourceURL ?? Bundle.main.bundleURL
            let image = Thumbnail.image(page, size: size, scale: request.scale, resources: resources) { [log] in
                log.error("a cover took too long")
            }
            guard let image else { throw CocoaError(.featureUnsupported) }
            handler(QLThumbnailReply(contextSize: size) { (context: CGContext) in
                context.draw(image, in: context.boundingBoxOfClipPath)
                return true
            }, nil)
        } catch {
            // Finder then shows the document icon.
            log.error("failed: \(String(describing: error), privacy: .private)")
            handler(nil, error)
        }
    }
}
