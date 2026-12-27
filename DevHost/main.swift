// A host app for trying the extension without MDZip Studio. macOS only finds an extension inside
// an app that has been opened, so this has to exist, but it does nothing except say what it is.
import AppKit

final class AppDelegate: NSObject, NSApplicationDelegate {
    private var window: NSWindow?

    func applicationDidFinishLaunching(_ notification: Notification) {
        let info = Bundle.main.infoDictionary ?? [:]
        let label = NSTextField(wrappingLabelWithString: """
            This app carries a development build of MDZip's Quick Look preview.

            Now select an .mdz or Markdown file in Finder and press Space.

            Delete this app when you're done: it competes with MDZip Studio's own preview.
            """)
        label.frame = NSRect(x: 24, y: 24, width: 392, height: 132)
        let window = NSWindow(
            contentRect: NSRect(x: 0, y: 0, width: 440, height: 180),
            styleMask: [.titled, .closable], backing: .buffered, defer: false)
        window.title = info["CFBundleName"] as? String ?? "MDZip Preview Dev"
        window.isReleasedWhenClosed = false
        window.contentView?.addSubview(label)
        window.center()
        window.makeKeyAndOrderFront(nil)
        self.window = window
        NSApp.activate(ignoringOtherApps: true)
    }

    func applicationShouldTerminateAfterLastWindowClosed(_ sender: NSApplication) -> Bool { true }
}

let delegate = AppDelegate()
NSApplication.shared.delegate = delegate
NSApplication.shared.setActivationPolicy(.regular)
NSApplication.shared.run()
