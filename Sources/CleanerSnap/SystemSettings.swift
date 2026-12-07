import AppKit

enum SystemSettings {
    enum Pane: String {
        case accessibility = "com.apple.settings.PrivacySecurity.extension?Privacy_Accessibility"
        case desktopAndDock = "com.apple.Desktop-Settings.extension"
    }

    static func open(_ pane: Pane) {
        if let url = URL(string: "x-apple.systempreferences:\(pane.rawValue)") { NSWorkspace.shared.open(url) }
    }
}
