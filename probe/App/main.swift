// The host app of the milestone 1 probe. macOS only finds an extension inside an app that has
// been opened, so this has to exist, but it does nothing except say what it is.
import AppKit

final class AppDelegate: NSObject, NSApplicationDelegate {
    private var window: NSWindow?

    func applicationDidFinishLaunching(_ notification: Notification) {
        let info = Bundle.main.infoDictionary ?? [:]
        let build = info["MDZProbeBuild"] as? String ?? "unknown"
        let label = NSTextField(wrappingLabelWithString: """
            This app carries a test Quick Look extension for .mdz files.

            Now select an .mdz file in Finder and press Space.

            Build: \(build)
            """)
        label.frame = NSRect(x: 24, y: 24, width: 392, height: 132)
        let window = NSWindow(
            contentRect: NSRect(x: 0, y: 0, width: 440, height: 180),
            styleMask: [.titled, .closable], backing: .buffered, defer: false)
        window.title = info["CFBundleName"] as? String ?? "MDZip Preview Probe"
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
