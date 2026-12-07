import Foundation
import SnapCore
import Testing
@testable import CleanerSnap

@MainActor @Suite struct SettingsTests {
    /// Runs with settings of its own, which are removed afterwards.
    private func withDefaults(_ body: (UserDefaults) -> Void) {
        // A path keeps the file out of ~/Library/Preferences, where removing the domain would leave it.
        let path = FileManager.default.temporaryDirectory.appending(path: "cleanersnap-\(UUID())").path
        let defaults = UserDefaults(suiteName: path)!
        body(defaults)
        defaults.removePersistentDomain(forName: path)
        try? FileManager.default.removeItem(atPath: path + ".plist")
    }

    @Test func firstLaunch() {
        withDefaults { defaults in
            let settings = Settings(defaults)
            #expect(settings.snapsByDragging && !settings.guideSeen && settings.shortcuts == .defaults)
        }
    }

    @Test func roundTrip() {
        withDefaults { defaults in
            let settings = Settings(defaults)
            settings.snapsByDragging = false
            settings.guideSeen = true
            settings.shortcuts[.centre] = nil
            let read = Settings(defaults)
            #expect(!read.snapsByDragging && read.guideSeen)
            #expect(read.shortcuts == settings.shortcuts && read.shortcuts[.centre] == nil)
        }
    }

    @Test func restoreDefaults() {
        withDefaults { defaults in
            let settings = Settings(defaults)
            for action in SnapAction.allCases { settings.shortcuts[action] = nil }
            #expect(Settings(defaults).shortcuts.saved.isEmpty)
            settings.shortcuts = .defaults
            #expect(Settings(defaults).shortcuts == .defaults)
        }
    }

    @Test func damagedShortcutsMeanDefaults() {
        withDefaults { defaults in
            defaults.set(Data("?".utf8), forKey: "Shortcuts")
            #expect(Settings(defaults).shortcuts == .defaults)
        }
    }
}
