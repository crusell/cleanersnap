import AppKit
import Carbon.HIToolbox
import SnapCore
import SwiftUI

/// Records a new shortcut for one action at a time. The hot keys are released meanwhile, so they can be pressed.
@Observable
final class ShortcutRecorder {
    static let shared = ShortcutRecorder()
    private(set) var action: SnapAction?
    @ObservationIgnored private var monitor: Any?

    func start(_ action: SnapAction) {
        stop()
        self.action = action
        HotKeys.shared.suspend()
        monitor = NSEvent.addLocalMonitorForEvents(matching: .keyDown) { [weak self] event in
            self?.pressed(event)
            return nil
        }
    }

    func stop() {
        guard let monitor else { return }
        NSEvent.removeMonitor(monitor)
        self.monitor = nil
        action = nil
        HotKeys.shared.resume()
    }

    private func pressed(_ event: NSEvent) {
        guard let action else { return }
        if let shortcut = Shortcut(keyCode: Int(event.keyCode), modifiers: Shortcut.modifiers(event.modifierFlags),
                                   characters: event.characters(byApplyingModifiers: []) ?? "") {
            stop()
            Settings.shared.shortcuts[action] = shortcut
            return
        }
        switch Int(event.keyCode) {
        case kVK_Escape: stop()
        case kVK_Delete, kVK_ForwardDelete:
            stop()
            Settings.shared.shortcuts[action] = nil
        default: break
        }
    }
}

/// Click, then press the keys. Delete clears, Escape cancels.
struct ShortcutButton: View {
    let action: SnapAction
    private let recorder = ShortcutRecorder.shared

    init(_ action: SnapAction) { self.action = action }

    var body: some View {
        let isRecording = recorder.action == action
        let shortcut = Settings.shared.shortcuts[action]?.display ?? "None"
        Button {
            if isRecording { recorder.stop() } else { recorder.start(action) }
        } label: {
            Text(isRecording ? "Press keys…" : shortcut).frame(width: 90)
        }
        .accessibilityLabel("Shortcut for \(action.title)")
        .accessibilityValue(isRecording ? "Press keys" : shortcut)
    }
}

extension Shortcut {
    private static let flags: [(carbon: Int, appKit: NSEvent.ModifierFlags)] =
        [(control, .control), (option, .option), (shift, .shift), (command, .command)]

    var menuModifiers: NSEvent.ModifierFlags {
        Self.flags.reduce(into: []) { if modifiers & $1.carbon != 0 { $0.insert($1.appKit) } }
    }

    static func modifiers(_ pressed: NSEvent.ModifierFlags) -> Int {
        flags.reduce(0) { pressed.contains($1.appKit) ? $0 | $1.carbon : $0 }
    }
}
