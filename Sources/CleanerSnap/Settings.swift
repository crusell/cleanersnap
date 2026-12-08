import Observation
import ServiceManagement
import SnapCore

/// What the user has chosen, saved in UserDefaults.
@Observable
final class Settings {
    static let shared = Settings(.standard)

    private static let knowsTiling = "ShortcutsKnowTiling"
    @ObservationIgnored private let defaults: UserDefaults
    /// Called after a change that the menu, the shortcuts or drag snapping must follow.
    @ObservationIgnored var onChange: () -> Void = {}

    var shortcuts: ShortcutTable {
        didSet {
            // The defaults are not saved, so there is nothing to decode at launch.
            defaults.set(true, forKey: Self.knowsTiling)
            defaults.set(shortcuts == .defaults ? nil : try? JSONEncoder().encode(shortcuts.saved), forKey: "Shortcuts")
            onChange()
        }
    }

    var snapsByDragging: Bool {
        didSet {
            defaults.set(snapsByDragging, forKey: "SnapByDragging")
            onChange()
        }
    }

    /// UUIDs of the displays whose windows are tiled.
    @ObservationIgnored var tiledDisplays: Set<String> {
        didSet {
            defaults.set(tiledDisplays.sorted(), forKey: "TiledDisplays")
            onChange()
        }
    }

    @ObservationIgnored var guideSeen: Bool {
        didSet { defaults.set(guideSeen, forKey: "GuideSeen") }
    }

    /// Known once a window that shows it has opened; asking macOS at launch would cost time.
    private(set) var launchesAtLogin = false

    init(_ defaults: UserDefaults) {
        self.defaults = defaults
        var shortcuts = defaults.data(forKey: "Shortcuts")
            .flatMap { try? JSONDecoder().decode([String: Shortcut].self, from: $0) }
            .map(ShortcutTable.init(saved:)) ?? .defaults
        // Saved before tiling existed, so its actions are not missing because the user cleared them.
        if shortcuts != .defaults, !defaults.bool(forKey: Self.knowsTiling) { shortcuts.addMissing([.tile, .makeMain, .float]) }
        self.shortcuts = shortcuts
        tiledDisplays = Set(defaults.stringArray(forKey: "TiledDisplays") ?? [])
        snapsByDragging = defaults.object(forKey: "SnapByDragging") as? Bool ?? true
        guideSeen = defaults.bool(forKey: "GuideSeen")
    }

    func readLaunchAtLogin() {
        launchesAtLogin = SMAppService.mainApp.status == .enabled
    }

    func setLaunchAtLogin(_ on: Bool) {
        if on { try? SMAppService.mainApp.register() } else { try? SMAppService.mainApp.unregister() }
        launchesAtLogin = on  // so that a refusal is a change, which turns the switch back
        readLaunchAtLogin()
        // Turned off in System Settings earlier: only the user can allow it again, there.
        if on, SMAppService.mainApp.status == .requiresApproval { SMAppService.openSystemSettingsLoginItems() }
    }
}
