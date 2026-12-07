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
        }
    }
}
