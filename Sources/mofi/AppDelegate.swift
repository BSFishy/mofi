import AppKit

final class AppDelegate: NSObject, NSApplicationDelegate {
    var window: NSWindow?

    func applicationDidFinishLaunching(_ notification: Notification) {
        let window = NSPanel(
            contentRect: NSRect(x: 0, y: 0, width: 600, height: 300),
            styleMask: [.nonactivatingPanel, .borderless], backing: .buffered, defer: false
        )

        window.isFloatingPanel = true
        window.level = .floating
        window.backgroundColor = .black
        window.makeKeyAndOrderFront(nil)

        self.window = window
    }
}
