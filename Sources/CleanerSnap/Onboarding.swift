import AppKit
import SnapCore
import SwiftUI

/// What the guide shows. The app delegate keeps it up to date.
@Observable
final class GuideStatus {
    private(set) var trusted = false
    private(set) var tapFailed = false
    private(set) var tilingIsOn = true

    /// Assigns only on change, so polling doesn't re-render the guide every second.
    func update(trusted: Bool, tapFailed: Bool, tilingIsOn: Bool) {
        if trusted != self.trusted { self.trusted = trusted }
        if tapFailed != self.tapFailed { self.tapFailed = tapFailed }
        if tilingIsOn != self.tilingIsOn { self.tilingIsOn = tilingIsOn }
    }
}

final class OnboardingWindow: NSObject, NSWindowDelegate {
    static let shared = OnboardingWindow()
    private var window: NSWindow?
    private var timer: Timer?

    /// `recheck` runs once a second while the guide is open, as macOS reports neither of the settings reliably.
    func show(_ status: GuideStatus, recheck: @escaping @MainActor () -> Void) {
        Settings.shared.readLaunchAtLogin()
        NSApp.activate()
        if let window {
            window.level = .floating
            return window.present()
        }
        recheck()
        let t = Timer(timeInterval: 1, repeats: true) { _ in MainActor.assumeIsolated { recheck() } }
        RunLoop.main.add(t, forMode: .common)
        timer = t
        let w = Self.make(status) { [weak self] in self?.window?.performClose(nil) }
        w.delegate = self
        w.level = .floating   // stays above System Settings
        w.center()
        w.present()
        window = w
    }

    /// Lets CleanerSnap's other windows open in front of the guide.
    func stopFloating() { window?.level = .normal }

    static func make(_ status: GuideStatus, done: @escaping () -> Void) -> NSWindow {
        let host = NSHostingController(rootView: OnboardingView(status: status, done: done))
        host.sizingOptions = [.preferredContentSize]
        let w = NSWindow(contentViewController: host)
        w.styleMask = [.titled, .closable, .fullSizeContentView]
        w.title = "Welcome to CleanerSnap"
        w.titlebarAppearsTransparent = true
        w.titleVisibility = .hidden
        w.isMovableByWindowBackground = true
        w.isReleasedWhenClosed = false
        w.setContentSize(host.view.fittingSize)
        return w
    }

    func windowDidBecomeKey(_ notification: Notification) { Settings.shared.readLaunchAtLogin() }

    /// Only a close by the user counts; after Relaunch the guide comes back.
    func windowShouldClose(_ sender: NSWindow) -> Bool {
        Settings.shared.guideSeen = true
        return true
    }

    func windowWillClose(_ notification: Notification) {
        timer?.invalidate()
        timer = nil
        window?.giveBackFocus()
        window = nil
    }

    static func relaunch() {
        let config = NSWorkspace.OpenConfiguration()
        config.createsNewApplicationInstance = true
        NSWorkspace.shared.openApplication(at: Bundle.main.bundleURL, configuration: config) { _, error in
            // Quit only once the new instance is up; otherwise the app would just disappear.
            guard error == nil else { return }
            DispatchQueue.main.async { NSApp.terminate(nil) }
        }
    }
}

private struct OnboardingView: View {
    let status: GuideStatus
    let done: () -> Void

    var body: some View {
        ViewThatFits(in: .vertical) {
            content
            ScrollView { content }
        }
        .frame(width: 500)
        .frame(maxHeight: NSWindow.maxContentHeight)
    }

    private var content: some View {
        VStack(spacing: 16) {
            VStack(spacing: 6) {
                Image(nsImage: NSApp.applicationIconImage).resizable().interpolation(.high).frame(width: 64, height: 64)
                    .accessibilityHidden(true)
                Text("Welcome to CleanerSnap").font(.title.bold())
                Text("Drag a window to a screen edge, or press a shortcut.").foregroundStyle(.secondary)
            }
            GlassEffectContainer(spacing: 10) {
                VStack(spacing: 10) {
                    accessRow
                    tilingRow
                }
            }
            tryIt
            HStack {
                LaunchAtLoginToggle()
                Spacer()
                Button("Done", action: done).buttonStyle(.glassProminent).keyboardShortcut(.defaultAction)
            }
        }
        .padding(.horizontal, 24)
        .padding(.top, 30)
        .padding(.bottom, 18)
        .frame(width: 500)
    }

    private var accessRow: some View {
        StepRow(symbol: "accessibility", title: "Accessibility access",
                detail: status.tapFailed ? "Granted, but drag snapping needs a relaunch to start."
                    : "Lets CleanerSnap move windows. Nothing is read or recorded.",
                isDone: status.trusted && !status.tapFailed, isNext: true,
                button: status.tapFailed ? "Relaunch" : "Grant Access") {
            if status.tapFailed { OnboardingWindow.relaunch() } else { Access.request() }
        }
    }

    private var tilingRow: some View {
        StepRow(symbol: "rectangle.split.2x1", title: "macOS tiling",
                detail: status.tilingIsOn
                    ? "macOS tiles windows at the edges too, and both would act. In the Windows section, turn off “Drag windows to screen edges to tile” and “Drag windows to menu bar to fill screen”. Until the first is off, only shortcuts work."
                    // Until it is first changed, macOS does not store the menu bar setting, so its state is only assumed.
                    : "Off, so drag snapping can work. Check that “Drag windows to menu bar to fill screen” is off too.",
                isDone: !status.tilingIsOn, isNext: status.trusted && !status.tapFailed,
                button: "Open Settings") { SystemSettings.open(.desktopAndDock) }
    }

    private var tryIt: some View {
        VStack(alignment: .leading, spacing: 10) {
            Text("Try it on another window").font(.headline)
            ZoneDiagram().frame(height: 170)
            Grid(alignment: .leading, horizontalSpacing: 12, verticalSpacing: 6) {
                ForEach([[SnapAction.leftHalf, .maximise, .centre], [.rightHalf, .restore, .nextDisplay]], id: \.self) { row in
                    GridRow {
                        ForEach(row, id: \.self) { action in
                            HStack(spacing: 6) {
                                Text(Settings.shared.shortcuts[action]?.display ?? "None").foregroundStyle(.secondary)
                                Text(action.title)
                            }
                            .frame(maxWidth: .infinity, alignment: .leading)
                            .accessibilityElement(children: .combine)
                        }
                    }
                }
            }
            .font(.callout)
        }
    }
}

private struct StepRow: View {
    let symbol: String
    let title: String
    let detail: String
    let isDone: Bool
    /// The step to do now, if it isn't done.
    let isNext: Bool
    let button: String
    let action: () -> Void

    var body: some View {
        let highlight = isNext && !isDone
        HStack(spacing: 14) {
            Image(systemName: symbol)
                .font(.title3)
                .frame(width: 28)
                .foregroundStyle(isDone ? .green : highlight ? Color.accentColor : .secondary)
                .accessibilityHidden(true)
            VStack(alignment: .leading, spacing: 2) {
                Text(title).font(.body.weight(.semibold))
                Text(detail).font(.callout).foregroundStyle(.secondary).fixedSize(horizontal: false, vertical: true)
            }
            Spacer(minLength: 0)
            if isDone {
                Image(systemName: "checkmark.circle.fill").font(.title3).foregroundStyle(.green).accessibilityLabel("Done")
            } else if highlight {
                Button(button, action: action).buttonStyle(.glassProminent)
            } else {
                Button(button, action: action).buttonStyle(.glass)
            }
        }
        .padding(.horizontal, 12).padding(.vertical, 9)
        .glassEffect(highlight ? .regular.tint(.accentColor.opacity(0.12)) : .regular, in: .rect(cornerRadius: 16))
    }
}

/// A screen with its zones along the edges.
private struct ZoneDiagram: View {
    var body: some View {
        Canvas { context, size in
            let screen = CGRect(origin: .zero, size: size).insetBy(dx: 1, dy: 1)
            context.fill(Path(roundedRect: screen, cornerRadius: 12), with: .color(.primary.opacity(0.05)))
            let r = screen.insetBy(dx: 7, dy: 7), corner = 44.0, gap = 8.0
            func line(_ points: [CGPoint], _ color: Color) {
                context.stroke(Path { $0.addLines(points) }, with: .color(color), style: StrokeStyle(lineWidth: 5, lineCap: .round, lineJoin: .round))
            }
            func label(_ text: String, _ x: CGFloat, _ y: CGFloat, _ anchor: UnitPoint) {
                context.draw(Text(text).font(.caption), at: CGPoint(x: x, y: y), anchor: anchor)
            }
            for (x, dx) in [(r.minX, corner), (r.maxX, -corner)] {
                for (y, dy) in [(r.minY, corner), (r.maxY, -corner)] {
                    line([CGPoint(x: x, y: y + dy), CGPoint(x: x, y: y), CGPoint(x: x + dx, y: y)], .accentColor.opacity(0.4))
                    label("Quarter", x + dx / 4, y + dy / 4, UnitPoint(x: dx > 0 ? 0 : 1, y: dy > 0 ? 0 : 1))
                }
                line([CGPoint(x: x, y: r.minY + corner + gap), CGPoint(x: x, y: r.maxY - corner - gap)], .accentColor)
                label(dx > 0 ? "Left half" : "Right half", x + dx / 4, r.midY, dx > 0 ? .leading : .trailing)
            }
            let left = r.minX + corner + gap, right = r.maxX - corner - gap
            line([CGPoint(x: left, y: r.minY), CGPoint(x: right, y: r.minY)], .accentColor)
            label("Maximise", r.midX, r.minY + corner / 4, .top)
            let third = (right - left + gap) / 3
            for (i, name) in ["Left third", "Centre third", "Right third"].enumerated() {
                let x = left + third * CGFloat(i)
                line([CGPoint(x: x, y: r.maxY), CGPoint(x: x + third - gap, y: r.maxY)], .accentColor)
                label(name, x + (third - gap) / 2, r.maxY - corner / 4, .bottom)
            }
        }
        .accessibilityElement()
        .accessibilityLabel("Where to drop a window: the left or right edge for a half, the top edge to maximise, a corner for a quarter, the bottom edge for a third.")
    }
}
