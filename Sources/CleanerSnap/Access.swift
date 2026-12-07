import AppKit
import ApplicationServices

/// Whether CleanerSnap may control other apps' windows. Re-checked at moments that matter, never by a timer.
final class Access {
    private(set) var trusted = false
    /// Called when `trusted` changes.
    var onChange: () -> Void = {}

    init() {
        // Undocumented, so not relied on alone. It is sent just before the new value can be read.
        DistributedNotificationCenter.default().addObserver(
            forName: Notification.Name("com.apple.accessibility.api"), object: nil, queue: .main
        ) { [weak self] _ in
            Task { @MainActor in
                try? await Task.sleep(for: .milliseconds(250))
                self?.check()
            }
        }
    }

    @discardableResult
    func check() -> Bool {
        let now = AXIsProcessTrusted()
        if now != trusted {
            trusted = now
            onChange()
        }
        return now
    }

    /// Adds CleanerSnap to the Accessibility list and opens it. macOS doesn't always show its own prompt,
    /// so that alone could seem to do nothing.
    static func request() {
        // The literal is kAXTrustedCheckOptionPrompt; the global is not usable under Swift 6.
        if !AXIsProcessTrustedWithOptions(["AXTrustedCheckOptionPrompt": true] as CFDictionary) {
            SystemSettings.open(.accessibility)
        }
    }
}
