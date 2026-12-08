import Carbon.HIToolbox
import Foundation
import SnapCore
import Testing

@Suite struct ShortcutTests {
    @Test(arguments: [
        (SnapAction.leftHalf, kVK_LeftArrow, "⌃⌥←"), (.rightHalf, kVK_RightArrow, "⌃⌥→"),
        (.topHalf, kVK_UpArrow, "⌃⌥⌘↑"), (.bottomHalf, kVK_DownArrow, "⌃⌥⌘↓"),
        (.maximise, kVK_UpArrow, "⌃⌥↑"), (.restore, kVK_DownArrow, "⌃⌥↓"),
        (.centre, kVK_ANSI_C, "⌃⌥C"), (.nextDisplay, kVK_RightArrow, "⌃⌥⌘→"),
        (.topLeft, kVK_ANSI_U, "⌃⌥U"), (.topRight, kVK_ANSI_I, "⌃⌥I"),
        (.bottomLeft, kVK_ANSI_J, "⌃⌥J"), (.bottomRight, kVK_ANSI_K, "⌃⌥K"),
        (.leftThird, kVK_ANSI_D, "⌃⌥D"), (.centreThird, kVK_ANSI_F, "⌃⌥F"), (.rightThird, kVK_ANSI_G, "⌃⌥G"),
    ])
    func defaults(action: SnapAction, keyCode: Int, display: String) {
        #expect(action.defaultShortcut.keyCode == keyCode)
        #expect(action.defaultShortcut.display == display)
    }

    @Test func masksMatchCarbon() {
        #expect(Shortcut.command == cmdKey && Shortcut.shift == shiftKey)
        #expect(Shortcut.option == optionKey && Shortcut.control == controlKey)
    }

    @Test func noDuplicateDefaults() {
        let used = Set(SnapAction.allCases.map { [$0.defaultShortcut.keyCode, $0.defaultShortcut.modifiers] })
        #expect(used.count == SnapAction.allCases.count)
    }
}
