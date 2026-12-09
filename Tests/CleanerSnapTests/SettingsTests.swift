import Foundation
import SnapCore
import Testing
@testable import CleanerSnap

@MainActor @Suite struct SettingsTests {
    /// Runs with settings of its own, which are removed afterwards.
    private func withDefaults(_ body: (UserDefaults) throws -> Void) rethrows {
        // A path keeps the file out of ~/Library/Preferences, where removing the domain would leave it.
        let path = FileManager.default.temporaryDirectory.appending(path: "cleanersnap-\(UUID())").path
        let defaults = UserDefaults(suiteName: path)!
        defer {
            defaults.removePersistentDomain(forName: path)
            try? FileManager.default.removeItem(atPath: path + ".plist")
        }
        try body(defaults)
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
            settings.floatingApps = ["com.microsoft.Outlook"]
            let read = Settings(defaults)
            #expect(!read.snapsByDragging && read.guideSeen && read.floatingApps == ["com.microsoft.Outlook"])
            #expect(read.shortcuts == settings.shortcuts && read.shortcuts[.centre] == nil)
        }
    }

    @Test func shortcutsSavedBeforeTilingGetItsDefaults() throws {
        try withDefaults { defaults in
            var old = ShortcutTable.defaults
            for action in [SnapAction.tile, .makeMain, .float, .centre] { old[action] = nil }
            old[.leftHalf] = SnapAction.float.defaultShortcut
            defaults.set(try JSONEncoder().encode(old.saved), forKey: "Shortcuts")
            let settings = Settings(defaults)
            #expect(settings.shortcuts[.tile] == SnapAction.tile.defaultShortcut)
            #expect(settings.shortcuts[.float] == nil && settings.shortcuts[.centre] == nil)
            settings.shortcuts[.tile] = nil
            #expect(Settings(defaults).shortcuts[.tile] == nil)
        }
    }

    @Test func shortcutsSavedBeforeKeepAppGetOnlyThat() throws {
        try withDefaults { defaults in
            var old = ShortcutTable.defaults
            old[.keepApp] = nil
            old[.tile] = nil
            defaults.set(try JSONEncoder().encode(old.saved), forKey: "Shortcuts")
            defaults.set(true, forKey: "ShortcutsKnowTiling")
            let settings = Settings(defaults)
            #expect(settings.shortcuts[.keepApp] == SnapAction.keepApp.defaultShortcut && settings.shortcuts[.tile] == nil)
        }
    }

    @Test func shortcutsSavedBeforeTopAndBottomHalvesGetOnlyThose() throws {
        try withDefaults { defaults in
            var old = ShortcutTable.defaults
            for action in [SnapAction.topHalf, .bottomHalf, .keepApp] { old[action] = nil }
            defaults.set(try JSONEncoder().encode(old.saved), forKey: "Shortcuts")
            defaults.set(2, forKey: "ShortcutsKnowTiling")
            let settings = Settings(defaults)
            #expect(settings.shortcuts[.topHalf] == SnapAction.topHalf.defaultShortcut && settings.shortcuts[.keepApp] == nil)
            settings.shortcuts[.topHalf] = nil
            #expect(Settings(defaults).shortcuts[.topHalf] == nil)
        }
    }

    @Test func sizesAreSavedAndDamagedOnesIgnored() {
        withDefaults { defaults in
            let settings = Settings(defaults)
            settings.halves.set(0, to: 60)
            settings.thirds.set(1, to: 50)
            #expect(Settings(defaults).halves.parts == [60, 40] && Settings(defaults).thirds.parts == [25, 50, 25])
            defaults.set([60, 60], forKey: "HalfSizes")
            defaults.set([50, 50], forKey: "ThirdSizes")
            #expect(Settings(defaults).halves == .halves && Settings(defaults).thirds == .thirds)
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
