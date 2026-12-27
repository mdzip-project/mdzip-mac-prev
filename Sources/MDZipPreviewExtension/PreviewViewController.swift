import AppKit
import MDZipPreview
import os
import QuickLookUI

@objc(PreviewViewController)
final class PreviewViewController: NSViewController, QLPreviewingController {
    private let log = Logger(subsystem: "org.mdzip.preview", category: "preview")
    private lazy var preview = PreviewView(
        frame: NSRect(x: 0, y: 0, width: 800, height: 600),
        scripts: Bundle.main.resourceURL ?? Bundle.main.bundleURL)

    override func loadView() { view = preview }

    func preparePreviewOfFile(at url: URL, completionHandler handler: @escaping (Error?) -> Void) {
        // Read with: log show --last 5m --predicate 'subsystem == "org.mdzip.preview"'
        // File names stay out of the log.
        preview.show(url) { [log] outcome in
            switch outcome {
            case .shown: log.notice("shown")
            case .message(let text): log.notice("message: \(text, privacy: .private)")
            case .replaced: log.notice("replaced by another file")
            case .failed(let reason): log.error("failed: \(reason, privacy: .public)")
            }
        }
        handler(nil)
    }
}
