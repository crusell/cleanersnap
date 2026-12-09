import Observation
import ServiceManagement
import SnapCore

/// What the user has chosen, saved in UserDefaults.
@Observable
final class Settings {
    static let shared = Settings(.standard)

    /// 1 (saved as true) once tiling existed, 2 with Keep app, 3 with top and bottom halves.
    private static let version = "ShortcutsKnowTiling"
    @ObservationIgnored private let defaults: UserDefaults
    /// Called after a change that the menu, the shortcuts or drag snapping must follow.
    @ObservationIgnored var onChange: () -> Void = {}

    var shortcuts: ShortcutTable {
        didSet {
            // The defaults are not saved, so there is nothing to decode at launch.
            defaults.set(3, forKey: Self.version)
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

    /// Read with the displays for every snap, so nothing has to follow a change.
    var halves: Split {
        didSet { defaults.set(halves == .halves ? nil : halves.parts, forKey: "HalfSizes") }
    }

    var thirds: Split {
        didSet { defaults.set(thirds == .thirds ? nil : thirds.parts, forKey: "ThirdSizes") }
    }

    /// UUIDs of the displays whose windows are tiled.
    @ObservationIgnored var tiledDisplays: Set<String> {
        didSet {
            defaults.set(tiledDisplays.sorted(), forKey: "TiledDisplays")
            onChange()
        }
    }

    /// Apps whose new windows go to one display: bundle identifier to the display's UUID.
    @ObservationIgnored var keptApps: [String: String] {
        didSet {
            defaults.set(keptApps, forKey: "KeptApps")
            onChange()
        }
    }

    /// Bundle identifiers of apps whose new windows float on tiled displays.
    @ObservationIgnored var floatingApps: Set<String> {
        didSet {
            defaults.set(floatingApps.sorted(), forKey: "FloatingApps")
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
        // Saved before these actions existed, so they are not missing because the user cleared them.
        if shortcuts != .defaults {
            let version = defaults.integer(forKey: Self.version)
            if version < 1 { shortcuts.addMissing([.tile, .makeMain, .float]) }
            if version < 2 { shortcuts.addMissing([.keepApp]) }
            if version < 3 { shortcuts.addMissing([.topHalf, .bottomHalf]) }
        }
        self.shortcuts = shortcuts
        halves = (defaults.array(forKey: "HalfSizes") as? [Int]).flatMap { Split($0, count: 2) } ?? .halves
        thirds = (defaults.array(forKey: "ThirdSizes") as? [Int]).flatMap { Split($0, count: 3) } ?? .thirds
        keptApps = defaults.dictionary(forKey: "KeptApps") as? [String: String] ?? [:]
        floatingApps = Set(defaults.stringArray(forKey: "FloatingApps") ?? [])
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
