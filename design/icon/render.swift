// CleanerSnap app icon + logo. Regenerate with: swift design/icon/render.swift [output-dir]
// Sibling of CleanerShot's, CleanerEdit's and CleanerSharing's icons: same squircle, lighting, white strokes, one glass pane, one glossy accent.
// Writes AppIcon.icns, preview.png, logo.png and logo@2x.png next to this script (or into output-dir).
// Draws in a 1024-unit space (y down), body 824x824 per Apple's macOS icon grid.
import AppKit
import SwiftUI
import UniformTypeIdentifiers

let srgb = CGColorSpace(name: CGColorSpace.sRGB)!

func rgb(_ hex: UInt32, _ a: CGFloat = 1) -> CGColor {
    CGColor(colorSpace: srgb, components: [
        CGFloat((hex >> 16) & 0xFF) / 255, CGFloat((hex >> 8) & 0xFF) / 255, CGFloat(hex & 0xFF) / 255, a,
    ])!
}

func gradient(_ stops: [(CGFloat, CGColor)]) -> CGGradient {
    CGGradient(colorsSpace: srgb, colors: stops.map(\.1) as CFArray, locations: stops.map(\.0))!
}

func squircle(_ rect: CGRect, _ radius: CGFloat) -> CGPath {
    RoundedRectangle(cornerRadius: radius, style: .continuous).path(in: rect).cgPath
}

extension CGContext {
    func scoped(_ body: () -> Void) { saveGState(); body(); restoreGState() }

    func linear(_ g: CGGradient, _ a: CGPoint, _ b: CGPoint) {
        drawLinearGradient(g, start: a, end: b, options: [.drawsBeforeStartLocation, .drawsAfterEndLocation])
    }

    func radial(_ g: CGGradient, _ c: CGPoint, _ r: CGFloat) {
        drawRadialGradient(g, startCenter: c, startRadius: 0, endCenter: c, endRadius: r, options: [.drawsAfterEndLocation])
    }
}

func render(_ px: Int) -> CGImage {
    let ctx = CGContext(data: nil, width: px, height: px, bitsPerComponent: 8, bytesPerRow: 0, space: srgb,
                        bitmapInfo: CGImageAlphaInfo.premultipliedLast.rawValue)!
    let s = CGFloat(px) / 1024
    ctx.translateBy(x: 0, y: CGFloat(px))
    ctx.scaleBy(x: s, y: -s)
    func shadow(_ dy: CGFloat, _ blur: CGFloat, _ alpha: CGFloat) {
        ctx.setShadow(offset: CGSize(width: 0, height: -dy * s), blur: blur * s, color: rgb(0x000000, alpha))
    }

    let small = px <= 32       // 16 and 32 px: bolder glyph, no fine detail
    let body = CGRect(x: 100, y: 100, width: 824, height: 824)
    let shape = squircle(body, 185.4)

    // Standard macOS icon drop shadow.
    ctx.scoped {
        shadow(10, 22, 0.32)
        ctx.addPath(shape); ctx.setFillColor(rgb(0x3D1A8F)); ctx.fillPath()
    }

    // Body: violet -> purple -> orchid, with a soft top-left glow and bottom shade.
    ctx.scoped {
        ctx.addPath(shape); ctx.clip()
        ctx.linear(gradient([(0, rgb(0x5A22C8)), (0.5, rgb(0x8A2BE2)), (1, rgb(0xD946C4))]),
                   CGPoint(x: 140, y: 100), CGPoint(x: 884, y: 924))
        ctx.radial(gradient([(0, rgb(0xFFFFFF, 0.30)), (1, rgb(0xFFFFFF, 0))]), CGPoint(x: 260, y: 130), 620)
        ctx.linear(gradient([(0, rgb(0x24084F, 0)), (1, rgb(0x24084F, 0.28))]),
                   CGPoint(x: 0, y: 560), CGPoint(x: 0, y: 924))
        // Glass rim light.
        ctx.addPath(shape); ctx.setLineWidth(small ? 20 : 9); ctx.replacePathWithStrokedPath(); ctx.clip()
        ctx.linear(gradient([(0, rgb(0xFFFFFF, 0.7)), (0.45, rgb(0xFFFFFF, 0.06)), (1, rgb(0xFFFFFF, 0.3))]),
                   CGPoint(x: 0, y: 100), CGPoint(x: 0, y: 924))
    }

    // A screen (white outline), the window snapped to its left half (yellow), and the same window before the snap (glass).
    // Small sizes sit on the pixel grid: 2 px stroke at 16 px (64 units a pixel), 3 px at 32 px.
    let lw: CGFloat = px <= 16 ? 128 : small ? 96 : 64
    let screen = px <= 16 ? CGRect(x: 256, y: 320, width: 512, height: 384)
        : small ? CGRect(x: 240, y: 304, width: 544, height: 416) : CGRect(x: 232, y: 336, width: 560, height: 400)
    let gap: CGFloat = small ? 0 : 26
    let inner = screen.insetBy(dx: lw / 2 + gap, dy: lw / 2 + gap)
    let zone = CGRect(x: inner.minX, y: inner.minY, width: small ? inner.width / 2 : (inner.width - gap) / 2, height: inner.height)
    let zoneRadius: CGFloat = small ? 40 : 34

    ctx.scoped {
        shadow(small ? 0 : 10, small ? 0 : 22, 0.28)
        ctx.setStrokeColor(rgb(0xFFFFFF))
        ctx.addPath(squircle(screen, small ? 120 : 90))
        ctx.setLineWidth(lw); ctx.strokePath()
    }

    // Floating glass pane: the window before the snap, lifted off the right half.
    if !small {
        let rect = CGRect(x: 548, y: 232, width: 300, height: 268)
        let pane = squircle(rect, 50)
        ctx.scoped {   // shadow only, under a translucent sheet
            ctx.addRect(CGRect(x: 0, y: 0, width: 1024, height: 1024)); ctx.addPath(pane); ctx.clip(using: .evenOdd)
            shadow(16, 36, 0.3)
            ctx.addPath(pane); ctx.setFillColor(rgb(0x000000)); ctx.fillPath()
        }
        ctx.scoped {
            ctx.addPath(pane); ctx.clip()
            ctx.linear(gradient([(0, rgb(0xFFFFFF, 0.42)), (1, rgb(0xFFFFFF, 0.10))]),
                       CGPoint(x: rect.minX, y: rect.minY), CGPoint(x: rect.maxX, y: rect.maxY))
            ctx.addPath(pane); ctx.setLineWidth(8); ctx.replacePathWithStrokedPath(); ctx.clip()
            ctx.linear(gradient([(0, rgb(0xFFFFFF, 0.95)), (0.6, rgb(0xFFFFFF, 0.15)), (1, rgb(0xFFFFFF, 0.45))]),
                       CGPoint(x: 0, y: rect.minY), CGPoint(x: 0, y: rect.maxY))
        }
    }

    // The snapped window: glossy yellow block filling the left half.
    let block = squircle(zone, zoneRadius)
    ctx.scoped {
        shadow(small ? 0 : 12, small ? 0 : 24, 0.35)
        ctx.addPath(block); ctx.setFillColor(rgb(0xFFC83D)); ctx.fillPath()
    }
    ctx.scoped {
        ctx.addPath(block); ctx.clip()
        ctx.linear(gradient([(0, rgb(0xFFE07A)), (1, rgb(0xFFAE1F))]),
                   CGPoint(x: 0, y: zone.minY), CGPoint(x: 0, y: zone.maxY))
        if !small {
            // Specular highlight + rim.
            ctx.scoped {
                let hl = zone.insetBy(dx: 12, dy: 10)
                ctx.addPath(squircle(CGRect(x: hl.minX, y: hl.minY, width: hl.width, height: 50), 22)); ctx.clip()
                ctx.linear(gradient([(0, rgb(0xFFFFFF, 0.6)), (1, rgb(0xFFFFFF, 0))]),
                           CGPoint(x: 0, y: hl.minY), CGPoint(x: 0, y: hl.minY + 50))
            }
            ctx.addPath(block); ctx.setLineWidth(8); ctx.replacePathWithStrokedPath(); ctx.clip()
            ctx.linear(gradient([(0, rgb(0xFFFFFF, 0.55)), (0.5, rgb(0xFFFFFF, 0)), (1, rgb(0xFFFFFF, 0.25))]),
                       CGPoint(x: 0, y: zone.minY), CGPoint(x: 0, y: zone.maxY))
        }
    }
    return ctx.makeImage()!
}

func write(_ image: CGImage, _ url: URL) {
    let dest = CGImageDestinationCreateWithURL(url as CFURL, UTType.png.identifier as CFString, 1, nil)!
    CGImageDestinationAddImage(dest, image, nil)
    precondition(CGImageDestinationFinalize(dest), "failed to write \(url.path)")
}

let here = URL(fileURLWithPath: #filePath).deletingLastPathComponent()
let out = CommandLine.arguments.count > 1 ? URL(fileURLWithPath: CommandLine.arguments[1], isDirectory: true) : here
let fm = FileManager.default
try fm.createDirectory(at: out, withIntermediateDirectories: true)

// The app has no asset catalog: build AppIcon.icns from a temporary iconset; scripts/bundle.sh copies it.
let iconset = fm.temporaryDirectory.appendingPathComponent("CleanerSnap-\(getpid())/AppIcon.iconset")
try fm.createDirectory(at: iconset, withIntermediateDirectories: true)
defer { try? fm.removeItem(at: iconset.deletingLastPathComponent()) }
for pt in [16, 32, 128, 256, 512] {
    for scale in [1, 2] {
        write(render(pt * scale), iconset.appendingPathComponent("icon_\(pt)x\(pt)\(scale == 2 ? "@2x" : "").png"))
    }
}
let icns = out.appendingPathComponent("AppIcon.icns")
let iconutil = Process()
iconutil.executableURL = URL(fileURLWithPath: "/usr/bin/iconutil")
iconutil.arguments = ["-c", "icns", "-o", icns.path, iconset.path]
try iconutil.run()
iconutil.waitUntilExit()
precondition(iconutil.terminationStatus == 0, "iconutil failed")

write(render(1024), out.appendingPathComponent("preview.png"))
// In-app logo (README, About window): 256 pt at 1x and 2x.
write(render(256), out.appendingPathComponent("logo.png"))
write(render(512), out.appendingPathComponent("logo@2x.png"))
print("Wrote AppIcon.icns, preview.png, logo.png and logo@2x.png to \(out.path)")
