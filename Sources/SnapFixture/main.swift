// A window for `CleanerSnap --bench-snap` to move.
//   --min WxH    minimum size
//   --fixed      not resizable
//   --enhanced   sets AXEnhancedUserInterface on itself
//   --hang       blocks the main thread once the window is up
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
app.run()
