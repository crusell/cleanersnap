import AppKit

final class AppDelegate: NSObject, NSApplicationDelegate {
    private let statusItem = NSStatusBar.system.statusItem(withLength: NSStatusItem.squareLength)

    func applicationDidFinishLaunching(_ notification: Notification) {
        statusItem.button?.image = NSImage(systemSymbolName: "rectangle.lefthalf.inset.filled", accessibilityDescription: "CleanerSnap")
        let menu = NSMenu()
        menu.addItem(withTitle: "Quit CleanerSnap", action: #selector(NSApplication.terminate), keyEquivalent: "q")
        statusItem.menu = menu
    }
}
