import AppKit
import Sparkle

/// Sparkle updates: checks the GitHub-hosted appcast, verifies the EdDSA signature, installs and relaunches.
final class Updater {
    // Outside an app bundle (swift run, tests) there is nothing to update, and Sparkle would show an error.
    private let controller = SPUStandardUpdaterController(
        startingUpdater: Bundle.main.bundleIdentifier != nil, updaterDelegate: nil, userDriverDelegate: nil)

    var automaticallyChecks: Bool {
        get { controller.updater.automaticallyChecksForUpdates }
        set { controller.updater.automaticallyChecksForUpdates = newValue }
    }

    func check() {
        NSApp.activate()   // menu-bar app: bring Sparkle's window to the front
        controller.checkForUpdates(nil)
    }
}
