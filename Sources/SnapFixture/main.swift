// A window for `CleanerSnap --bench-snap` to move.
//   --min WxH    minimum size
//   --fixed      not resizable
//   --enhanced   sets AXEnhancedUserInterface on itself
//   --hang       blocks the main thread once the window is up
//   --commands   starts without a window and takes one command per line: open, big, close, mini, demini, hide, unhide, tab, switch
import AppKit

alarm(300)  // never outlives a crashed benchmark
let arguments = CommandLine.arguments
let app = NSApplication.shared
app.setActivationPolicy(.regular)

let window = NSWindow(contentRect: NSRect(x: 200, y: 200, width: 500, height: 350),
                      styleMask: [.titled, .closable, .miniaturizable], backing: .buffered, defer: false)
window.title = "SnapFixture"
if !arguments.contains("--fixed") { window.styleMask.insert(.resizable) }
if let i = arguments.firstIndex(of: "--min"), i + 1 < arguments.count {
    let size = arguments[i + 1].split(separator: "x").compactMap { Double($0) }
    guard size.count == 2 else { fatalError("--min WxH") }
    window.minSize = NSSize(width: size[0], height: size[1])
}

/// Opened by commands, newest last.
var opened: [NSWindow] = []

func run(_ command: String) {
    switch command {
    case "open", "tab", "big", "panel":
        let new = NSWindow(contentRect: NSRect(x: 200 + 30 * opened.count, y: 300, width: 500, height: 350),
                           styleMask: window.styleMask, backing: .buffered, defer: false)
        new.isReleasedWhenClosed = false
        new.title = "SnapFixture"
        new.minSize = command == "big" ? NSSize(width: 938, height: 684) : window.minSize  // as Outlook
        new.tabbingMode = command == "tab" ? .preferred : .disallowed
        if command == "tab", let last = opened.last {
            last.tabbingMode = .preferred
            last.addTabbedWindow(new, ordered: .above)
        }
        // Like Finder's copy window: resizable, but it cannot be zoomed.
        if command == "panel" { new.standardWindowButton(.zoomButton)?.isEnabled = false }
        opened.append(new)
        new.makeKeyAndOrderFront(nil)
    case "switch":
        let group = opened.last?.tabGroup
        group?.selectedWindow = group?.windows.first { $0 != group?.selectedWindow }
    case "close": opened.popLast()?.close()
    case "mini": opened.last?.miniaturize(nil)
    case "demini": opened.last?.deminiaturize(nil)
    case "full": opened.last?.toggleFullScreen(nil)
    case "hide": app.hide(nil)
    case "unhide": app.unhide(nil)
    default: exit(0)
    }
}

if arguments.contains("--commands") {
    Thread.detachNewThread {
        while let line = readLine() { DispatchQueue.main.async { run(line) } }
        exit(0)
    }
} else {
  DispatchQueue.main.async {
    window.makeKeyAndOrderFront(nil)
    app.activate()
    if arguments.contains("--enhanced") {
        AXUIElementSetAttributeValue(AXUIElementCreateApplication(getpid()), "AXEnhancedUserInterface" as CFString, kCFBooleanTrue)
    }
    if arguments.contains("--hang") {
        DispatchQueue.main.asyncAfter(deadline: .now() + 0.5) { while true { sleep(60) } }
    }
  }
}
app.run()
