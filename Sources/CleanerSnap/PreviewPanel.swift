import AppKit
import SnapCore

/// Shows where a dragged window will go. The panel covers the display and Core Animation moves one layer in it,
/// so nothing runs here between two changes.
final class PreviewPanel {
    private let panel = NSPanel(contentRect: .zero, styleMask: [.borderless, .nonactivatingPanel], backing: .buffered, defer: false)
    private let box = CALayer()
    /// nil while hidden or fading out.
    private var zone: Zone?

    init() {
        panel.isOpaque = false
        panel.backgroundColor = .clear
        panel.hasShadow = false
        panel.ignoresMouseEvents = true
        panel.hidesOnDeactivate = false
        panel.animationBehavior = .none
        panel.level = .floating
        panel.collectionBehavior = [.canJoinAllSpaces, .stationary, .ignoresCycle]
        let view = NSView()
        view.layer = CALayer()
        view.wantsLayer = true
        panel.contentView = view
        box.cornerRadius = 14
        box.opacity = 0
        view.layer?.addSublayer(box)
    }

    func show(_ new: Zone) {
        let visible = new.display.visible
        guard let target = Targets.rect(for: new.action, on: new.display) else { return }
        // Layers count y from the bottom.
        let frame = CGRect(x: target.minX - visible.minX, y: visible.maxY - target.maxY, width: target.width, height: target.height)
            .insetBy(dx: 6, dy: 6)
        let reduceMotion = NSWorkspace.shared.accessibilityDisplayShouldReduceMotion
        let isMoving = zone?.display == new.display
        zone = new

        if !isMoving {
            change(0) {
                style()
                box.opacity = 0
                box.frame = reduceMotion ? frame : frame.scaled(0.96, towards: new.edge)
            }
            panel.setFrame(Displays.flip(visible), display: false)
            panel.orderFrontRegardless()
            CATransaction.flush()  // otherwise there is nothing to animate from
        } else if reduceMotion {
            change(0) { box.frame = frame }
        }
        change(reduceMotion ? 0.06 : 0.12) {
            box.opacity = 1
            box.frame = frame
        }
    }

    /// With `only`, does nothing if something else is shown by now.
    func hide(_ only: Zone? = nil) {
        guard zone != nil, only == nil || only == zone else { return }
        zone = nil
        change(NSWorkspace.shared.accessibilityDisplayShouldReduceMotion ? 0.06 : 0.1) {
            CATransaction.setCompletionBlock { [weak self] in
                MainActor.assumeIsolated {
                    if let self, self.zone == nil { self.panel.orderOut(nil) }
                }
            }
            box.opacity = 0
        }
    }

    private func style() {
        let workspace = NSWorkspace.shared
        let contrast = workspace.accessibilityDisplayShouldIncreaseContrast
        NSApp.effectiveAppearance.performAsCurrentDrawingAppearance {
            let accent = NSColor.controlAccentColor
            box.backgroundColor = accent.withAlphaComponent(workspace.accessibilityDisplayShouldReduceTransparency ? 0.3 : 0.18).cgColor
            box.borderColor = accent.withAlphaComponent(contrast ? 1 : 0.9).cgColor
        }
        box.borderWidth = contrast ? 3 : 2
    }

    private func change(_ seconds: Double, _ body: () -> Void) {
        CATransaction.begin()
        CATransaction.setDisableActions(seconds == 0)
        CATransaction.setAnimationDuration(seconds)
        CATransaction.setAnimationTimingFunction(CAMediaTimingFunction(name: .easeOut))
        body()
        CATransaction.commit()
    }
}

private extension Zone {
    /// The part of the preview that lies at the edge the pointer is at, from 0, 0 at the bottom left to 1, 1.
    var edge: CGPoint {
        switch action {
        // On a standing display these are at the bottom edge.
        case .leftHalf where display.isStanding, .rightHalf where display.isStanding: CGPoint(x: 0.5, y: 0)
        case .leftHalf: CGPoint(x: 0, y: 0.5)
        // Top and bottom halves are only at the right edge of a standing display.
        case .rightHalf, .topHalf, .bottomHalf: CGPoint(x: 1, y: 0.5)
        case .topLeft: CGPoint(x: 0, y: 1)
        case .topRight: CGPoint(x: 1, y: 1)
        case .bottomLeft: CGPoint(x: 0, y: 0)
        case .bottomRight: CGPoint(x: 1, y: 0)
        // On a standing display the thirds are at the left edge.
        case .leftThird, .centreThird, .rightThird: display.isStanding ? CGPoint(x: 0, y: 0.5) : CGPoint(x: 0.5, y: 0)
        default: CGPoint(x: 0.5, y: 1)
        }
    }
}

private extension CGRect {
    func scaled(_ scale: CGFloat, towards p: CGPoint) -> CGRect {
        CGRect(x: minX + width * (1 - scale) * p.x, y: minY + height * (1 - scale) * p.y, width: width * scale, height: height * scale)
    }
}
