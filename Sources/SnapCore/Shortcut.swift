/// A global hotkey: Carbon key code + Carbon modifier mask, plus a display label.
public struct Shortcut: Codable, Hashable, Sendable {
    public var keyCode: Int
    public var modifiers: Int
    public var key: String

    // Carbon's masks, spelled out because this target does not import Carbon.
    public static let command = 0x0100, shift = 0x0200, option = 0x0800, control = 0x1000

    public init(keyCode: Int, modifiers: Int, key: String) {
        self.keyCode = keyCode
        self.modifiers = modifiers
        self.key = key
    }

    public var display: String {
        [(Self.control, "⌃"), (Self.option, "⌥"), (Self.shift, "⇧"), (Self.command, "⌘")]
            .filter { modifiers & $0.0 != 0 }.map(\.1).joined() + key
    }
}

extension SnapAction {
    public var defaultShortcut: Shortcut {
        func keys(_ keyCode: Int, _ key: String, plus extra: Int = 0) -> Shortcut {
            Shortcut(keyCode: keyCode, modifiers: Shortcut.control | Shortcut.option | extra, key: key)
        }
        return switch self {
        case .leftHalf: keys(0x7B, "←")
        case .rightHalf: keys(0x7C, "→")
        case .topHalf: keys(0x7E, "↑", plus: Shortcut.command)
        case .bottomHalf: keys(0x7D, "↓", plus: Shortcut.command)
        case .maximise: keys(0x7E, "↑")
        case .restore: keys(0x7D, "↓")
        case .centre: keys(0x08, "C")
        case .nextDisplay: keys(0x7C, "→", plus: Shortcut.command)
        case .topLeft: keys(0x20, "U")
        case .topRight: keys(0x22, "I")
        case .bottomLeft: keys(0x26, "J")
        case .bottomRight: keys(0x28, "K")
        case .leftThird: keys(0x02, "D")
        case .centreThird: keys(0x03, "F")
        case .rightThird: keys(0x05, "G")
        case .tile: keys(0x11, "T")
        case .makeMain: keys(0x24, "↩")
        case .float: keys(0x23, "P")
        case .keepApp: keys(0x25, "L")
        }
    }
}

// MARK: Recording

extension Shortcut {
    /// Keys without a character of their own: the label, and the character AppKit uses for them in menus.
    private static let special: [Int: (label: String, menuKey: String)] = {
        var keys: [Int: (String, String)] = [
            0x7B: ("←", "\u{F702}"), 0x7C: ("→", "\u{F703}"), 0x7E: ("↑", "\u{F700}"), 0x7D: ("↓", "\u{F701}"),
            0x73: ("↖", "\u{F729}"), 0x77: ("↘", "\u{F72B}"), 0x74: ("⇞", "\u{F72C}"), 0x79: ("⇟", "\u{F72D}"),
            0x31: ("Space", " "), 0x24: ("↩", "\r"), 0x4C: ("⌤", "\u{3}"), 0x30: ("⇥", "\t"),
            0x33: ("⌫", "\u{8}"), 0x75: ("⌦", "\u{7F}"), 0x35: ("⎋", "\u{1B}"),
        ]
        let functionKeys = [0x7A, 0x78, 0x63, 0x76, 0x60, 0x61, 0x62, 0x64, 0x65, 0x6D, 0x67, 0x6F, 0x69, 0x6B, 0x71, 0x6A, 0x40, 0x4F, 0x50, 0x5A]
        for (i, code) in functionKeys.enumerated() { keys[code] = ("F\(i + 1)", String(UnicodeScalar(0xF704 + UInt32(i))!)) }
        return keys
    }()

    /// From a key press; `characters` is what the key types without modifiers.
    /// nil unless two of ⌃, ⌥ and ⌘ are held: with fewer, keys type characters (⌥2 is @ on some keyboards)
    /// or are commands in other apps (⌘W), and a hot key would take them away everywhere.
    public init?(keyCode: Int, modifiers: Int, characters: String) {
        guard [Self.control, Self.option, Self.command].count(where: { modifiers & $0 != 0 }) >= 2 else { return nil }
        // Dead keys type nothing by themselves, and some letters have no single capital.
        let capital = characters.uppercased()
        let key = capital.count == 1 ? capital : characters.isEmpty ? "Key \(keyCode)" : characters
        self.init(keyCode: keyCode, modifiers: modifiers, key: Self.special[keyCode]?.label ?? key)
    }

    /// The key as a menu wants it; empty if a menu cannot show it.
    public var menuKey: String {
        Self.special[keyCode]?.menuKey ?? (key.count == 1 ? key.lowercased() : "")
    }

    /// The same key press. The label may differ after a change of keyboard layout.
    public func isSameKeys(as other: Shortcut) -> Bool {
        keyCode == other.keyCode && modifiers == other.modifiers
    }
}

/// Which shortcut each action has. A shortcut belongs to one action at most.
public struct ShortcutTable: Equatable, Sendable {
    public static let defaults = ShortcutTable(saved: Dictionary(uniqueKeysWithValues: SnapAction.allCases.map { ($0.rawValue, $0.defaultShortcut) }))

    private var shortcuts: [SnapAction: Shortcut]

    /// Setting a shortcut takes it away from the action that had it. nil clears.
    public subscript(action: SnapAction) -> Shortcut? {
        get { shortcuts[action] }
        set {
            if let newValue { shortcuts = shortcuts.filter { !$0.value.isSameKeys(as: newValue) } }
            shortcuts[action] = newValue
        }
    }

    /// Gives actions without a shortcut their default one, unless another action has it.
    public mutating func addMissing(_ actions: [SnapAction]) {
        for action in actions where shortcuts[action] == nil && !shortcuts.values.contains(where: action.defaultShortcut.isSameKeys) {
            shortcuts[action] = action.defaultShortcut
        }
    }

    /// The form that is saved. Actions without a shortcut are missing.
    public var saved: [String: Shortcut] {
        Dictionary(uniqueKeysWithValues: shortcuts.map { ($0.key.rawValue, $0.value) })
    }

    public init(saved: [String: Shortcut]) {
        shortcuts = Dictionary(uniqueKeysWithValues: saved.compactMap { name, shortcut in
            SnapAction(rawValue: name).map { ($0, shortcut) }
        })
    }
}
