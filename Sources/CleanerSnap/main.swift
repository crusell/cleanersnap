import AppKit

Bench.checkAccess()
// The first check takes 20 ms. Asking while AppKit starts takes that off the launch time.
DispatchQueue.global(qos: .userInteractive).async { _ = AXIsProcessTrusted() }
let delegate = AppDelegate()
NSApplication.shared.delegate = delegate
NSApplication.shared.run()
