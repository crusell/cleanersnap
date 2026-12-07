import Carbon.HIToolbox
import SnapCore
import Testing
@testable import CleanerSnap

@MainActor @Suite struct HotKeysTests {
    /// Changing a setting while a shortcut is being recorded must not bring the hot keys back.
    @Test func settingWhileSuspendedWaitsForResume() {
        let shortcut = Shortcut(keyCode: kVK_F19, modifiers: cmdKey | optionKey | controlKey | shiftKey, key: "F19")
        let recorded = HotKeys(), other = HotKeys()
        defer {
            recorded.suspend()
            other.suspend()
        }
        recorded.suspend()
        recorded.set([(shortcut, {})])
        // Registering works only if nobody has the keys.
        other.set([(shortcut, {})])
        #expect(other.unavailable.isEmpty)
        other.suspend()
        recorded.resume()
        other.resume()
        #expect(other.unavailable == [shortcut])
    }
}
