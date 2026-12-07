import AppKit
import Carbon.HIToolbox
import SnapCore
import Testing

@Suite struct ShortcutTableTests {
    private let x = Shortcut(keyCode: kVK_ANSI_X, modifiers: cmdKey | optionKey, key: "X")

    @Test func encoding() throws {
        var table = ShortcutTable.defaults
        table[.centre] = x
        table[.restore] = nil
        let data = try JSONEncoder().encode(table.saved)
        let read = ShortcutTable(saved: try JSONDecoder().decode([String: Shortcut].self, from: data))
        #expect(read == table)
        #expect(read[.centre] == x && read[.restore] == nil && read[.leftHalf] == SnapAction.leftHalf.defaultShortcut)
    }

    @Test func unknownActionsAreIgnored() {
        #expect(ShortcutTable(saved: ["gone": x, "centre": x]).saved == ["centre": x])
    }

    @Test func aShortcutMovesToTheActionThatTakesIt() {
        var table = ShortcutTable.defaults
        // Same keys with another label, as after a change of keyboard layout.
        var taken = SnapAction.centre.defaultShortcut
        taken.key = "J"
        table[.leftThird] = taken
        #expect(table[.leftThird] == taken)
        #expect(table[.centre] == nil)
        #expect(table.saved.count == SnapAction.allCases.count - 1)
        table[.leftThird] = taken
        #expect(table[.leftThird] == taken)
    }

    @Test func otherModifiersAreNoConflict() {
        // Right half and Next display share the arrow key.
        var table = ShortcutTable.defaults
        table[.rightHalf] = SnapAction.rightHalf.defaultShortcut
        #expect(table == .defaults)
    }

    @Test func recording() {
        for tooFew in [0, shiftKey, optionKey, cmdKey, controlKey, optionKey | shiftKey, cmdKey | shiftKey] {
            #expect(Shortcut(keyCode: kVK_ANSI_X, modifiers: tooFew, characters: "x") == nil)
        }
        #expect(Shortcut(keyCode: kVK_ANSI_X, modifiers: cmdKey | optionKey, characters: "x") == x)
    }

    @Test(arguments: [
        (kVK_LeftArrow, "\u{F702}", "←", NSLeftArrowFunctionKey), (kVK_RightArrow, "\u{F703}", "→", NSRightArrowFunctionKey),
        (kVK_UpArrow, "\u{F700}", "↑", NSUpArrowFunctionKey), (kVK_DownArrow, "\u{F701}", "↓", NSDownArrowFunctionKey),
        (kVK_Home, "\u{F729}", "↖", NSHomeFunctionKey), (kVK_End, "\u{F72B}", "↘", NSEndFunctionKey),
        (kVK_PageUp, "\u{F72C}", "⇞", NSPageUpFunctionKey), (kVK_PageDown, "\u{F72D}", "⇟", NSPageDownFunctionKey),
        (kVK_F1, "\u{F704}", "F1", NSF1FunctionKey), (kVK_F5, "\u{F708}", "F5", NSF5FunctionKey),
        (kVK_F12, "\u{F70F}", "F12", NSF12FunctionKey), (kVK_F20, "\u{F717}", "F20", NSF20FunctionKey),
        (kVK_Return, "\r", "↩", 13), (kVK_Space, " ", "Space", 32), (kVK_Delete, "\u{7F}", "⌫", NSBackspaceCharacter),
        (kVK_ForwardDelete, "\u{F728}", "⌦", NSDeleteCharacter), (kVK_ANSI_LeftBracket, "å", "Å", 0xE5),
    ])
    func labelsAndMenuKeys(keyCode: Int, characters: String, label: String, menuKey: Int) {
        let shortcut = Shortcut(keyCode: keyCode, modifiers: cmdKey | optionKey, characters: characters)
        #expect(shortcut?.display == "⌥⌘" + label)
        #expect(shortcut?.menuKey.unicodeScalars.map { Int($0.value) } == [menuKey])
    }

    @Test func keysAMenuCannotShow() {
        #expect(Shortcut(keyCode: 24, modifiers: cmdKey | optionKey, characters: "")?.display == "⌥⌘Key 24")
        #expect(Shortcut(keyCode: 24, modifiers: cmdKey | optionKey, characters: "")?.menuKey == "")
        #expect(Shortcut(keyCode: kVK_ANSI_Minus, modifiers: cmdKey | optionKey, characters: "ß")?.menuKey == "ß")
    }
}
