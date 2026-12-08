import AppKit
import SnapCore
import SwiftUI

final class SettingsWindow: NSObject, NSWindowDelegate {
    static let shared = SettingsWindow()
    private var window: NSWindow?

    func show(updater: Updater) {
        Settings.shared.readLaunchAtLogin()
        NSApp.activate()
        if let window { return window.present() }
        let w = Self.make(updater: updater)
        w.delegate = self
        w.center()
        w.present()
        window = w
    }

    static func make(updater: Updater) -> NSWindow {
        let w = NSWindow(contentRect: .zero, styleMask: [.titled, .closable], backing: .buffered, defer: false)
        w.title = "CleanerSnap Settings"
        w.isReleasedWhenClosed = false
        let host = NSHostingView(rootView: SettingsView(updater: updater))
        w.contentView = host
        w.setContentSize(host.fittingSize)
        // Otherwise the first number is selected, and typing would change it.
        w.initialFirstResponder = host
        return w
    }

    /// The user may come back from allowing it in System Settings.
    func windowDidBecomeKey(_ notification: Notification) { Settings.shared.readLaunchAtLogin() }

    /// The hot keys must work again as soon as the user is elsewhere.
    func windowDidResignKey(_ notification: Notification) { ShortcutRecorder.shared.stop() }

    func windowWillClose(_ notification: Notification) {
        ShortcutRecorder.shared.stop()
        window?.giveBackFocus()
        window = nil
    }
}

private struct SettingsView: View {
    let updater: Updater
    @Bindable private var settings = Settings.shared
    @State private var checksForUpdates: Bool

    init(updater: Updater) {
        self.updater = updater
        _checksForUpdates = State(initialValue: updater.automaticallyChecks)
    }

    var body: some View {
        // Scrolls if the screen has no room for the whole form.
        ViewThatFits(in: .vertical) {
            form.fixedSize(horizontal: false, vertical: true)
            form
        }
        .frame(width: 420)
        .frame(maxHeight: NSWindow.maxContentHeight)
    }

    private var form: some View {
        Form {
            Section("General") {
                LaunchAtLoginToggle()
                Toggle("Snap by dragging", isOn: $settings.snapsByDragging)
            }
            SizesSection()
            Section {
                ForEach(SnapAction.groups.flatMap(\.actions), id: \.self) { action in
                    LabeledContent {
                        if let shortcut = settings.shortcuts[action], HotKeys.shared.unavailable.contains(shortcut) {
                            Text("In use by another app").font(.caption).foregroundStyle(.orange)
                        }
                        ShortcutButton(action)
                    } label: {
                        HStack(spacing: 6) {
                            Text(action.title)
                            if action.isBeta {
                                Text("Beta").font(.caption2.weight(.semibold)).foregroundStyle(.tint)
                                    .padding(.horizontal, 5).padding(.vertical, 1)
                                    .background(.tint.opacity(0.15), in: .capsule)
                            }
                        }
                    }
                    .controlSize(.small)
                }
            } header: {
                Text("Shortcuts")
            } footer: {
                HStack(alignment: .top) {
                    Text("Click a shortcut and press the new keys, with at least two of ⌃, ⌥ and ⌘. Delete clears it, Escape cancels. Keys that another action has move to the new one.")
                        .font(.caption).foregroundStyle(.secondary).multilineTextAlignment(.leading)
                    Spacer()
                    Button("Restore Defaults") {
                        ShortcutRecorder.shared.stop()
                        settings.shortcuts = .defaults
                    }
                    .disabled(settings.shortcuts == .defaults)
                }
            }
            Section("Updates") {
                Toggle("Check automatically", isOn: $checksForUpdates)
                    .onChange(of: checksForUpdates) { _, on in updater.automaticallyChecks = on }
                LabeledContent("Version \(Bundle.main.infoDictionary?["CFBundleShortVersionString"] as? String ?? "")") {
                    Button("Check Now") { updater.check() }
                }
            }
        }
        .formStyle(.grouped)
    }
}

struct LaunchAtLoginToggle: View {
    var body: some View {
        Toggle("Launch at login", isOn: Binding(get: { Settings.shared.launchesAtLogin }, set: { Settings.shared.setLaunchAtLogin($0) }))
    }
}

extension NSWindow {
    /// Brings it forward even when the app isn't active yet (e.g. at login).
    func present() {
        makeKeyAndOrderFront(nil)
        orderFrontRegardless()
    }

    /// For closing: a menu bar app would stay in front without a window, and shortcuts would only beep.
    func giveBackFocus() {
        if !NSApp.windows.contains(where: { $0 != self && $0.isVisible && $0.styleMask.contains(.titled) }) { NSApp.hide(nil) }
    }

    /// Short screens scroll instead of clipping.
    static var maxContentHeight: CGFloat { (NSScreen.main?.visibleFrame.height ?? 800) - 60 }
}
