// Draws the app icon: Resources/AppIcon.icns (macOS 15) and the layers of Resources/AppIcon.icon (macOS 26). Run from the project root:
//   swift scripts/make-icon.swift [preview.png]   (optional: also save the 1024 px master)
import AppKit
import CoreImage

let S: CGFloat = 1024
let full = NSRect(x: 0, y: 0, width: S, height: S)
let tile = NSRect(x: 100, y: 100, width: 824, height: 824)

func hex(_ v: UInt32, _ a: CGFloat = 1) -> NSColor {
    NSColor(srgbRed: CGFloat(v >> 16 & 255) / 255, green: CGFloat(v >> 8 & 255) / 255, blue: CGFloat(v & 255) / 255, alpha: a)
}
func rounded(_ r: NSRect, _ radius: CGFloat) -> NSBezierPath { NSBezierPath(roundedRect: r, xRadius: radius, yRadius: radius) }
func glow(_ c: NSColor, _ x: CGFloat, _ y: CGFloat, _ radius: CGFloat) {
    NSGradient(colors: [c, c.withAlphaComponent(0)])!
        .draw(fromCenter: NSPoint(x: x, y: y), radius: 0, toCenter: NSPoint(x: x, y: y), radius: radius, options: [])
}
func clipped(_ path: NSBezierPath, _ draw: () -> Void) {
    NSGraphicsContext.saveGraphicsState(); path.addClip(); draw(); NSGraphicsContext.restoreGraphicsState()
}
func img(_ draw: @escaping () -> Void) -> NSImage {
    NSImage(size: full.size, flipped: true) { _ in draw(); return true }
}
func frost(_ image: NSImage, _ sigma: Double) -> NSImage {
    let ci = CIImage(data: image.tiffRepresentation!)!
    let blurred = ci.clampedToExtent().applyingGaussianBlur(sigma: sigma).cropped(to: ci.extent)
    let result = NSImage(size: full.size); result.addRepresentation(NSCIImageRep(ciImage: blurred)); return result
}
func put(_ image: NSImage) { image.draw(in: full, from: .zero, operation: .sourceOver, fraction: 1, respectFlipped: true, hints: nil) }

/// The island as the app draws it: flush with the top edge, concave ears, round bottom.
/// Open leaves out the top edge (along the bezel): for drawing the rim.
func islandPath(_ r: NSRect, ear: CGFloat, bottom: CGFloat, open: Bool = false) -> NSBezierPath {
    let left = r.minX + ear, right = r.maxX - ear, k: CGFloat = 0.45
    let p = NSBezierPath()
    p.move(to: NSPoint(x: r.minX, y: r.minY))
    p.curve(to: NSPoint(x: left, y: r.minY + ear), controlPoint1: NSPoint(x: left - ear * k, y: r.minY), controlPoint2: NSPoint(x: left, y: r.minY + ear * k))
    p.line(to: NSPoint(x: left, y: r.maxY - bottom))
    p.curve(to: NSPoint(x: left + bottom, y: r.maxY), controlPoint1: NSPoint(x: left, y: r.maxY - bottom * k), controlPoint2: NSPoint(x: left + bottom * k, y: r.maxY))
    p.line(to: NSPoint(x: right - bottom, y: r.maxY))
    p.curve(to: NSPoint(x: right, y: r.maxY - bottom), controlPoint1: NSPoint(x: right - bottom * k, y: r.maxY), controlPoint2: NSPoint(x: right, y: r.maxY - bottom * k))
    p.line(to: NSPoint(x: right, y: r.minY + ear))
    p.curve(to: NSPoint(x: r.maxX, y: r.minY), controlPoint1: NSPoint(x: right, y: r.minY + ear * k), controlPoint2: NSPoint(x: right + ear * k, y: r.minY))
    if !open { p.close() }
    return p
}

let bezelColor = hex(0x0b0b0d)

/// Liquid Glass island: the bezel's own black at the top, so the two read as one piece, clear glass below,
/// and a soft rim that runs from the bezel down around the bottom.
func glassIsland(_ box: NSRect, ear: CGFloat, bottom: CGFloat, behind: NSImage) {
    let path = islandPath(box, ear: ear, bottom: bottom)
    clipped(path) {
        put(frost(behind, 22))
        hex(0xffffff, 0.16).setFill(); path.fill() // glass is a touch lighter than what it covers
        NSGradient(colorsAndLocations: (bezelColor, 0), (bezelColor, 0.3), (bezelColor.withAlphaComponent(0.6), 0.55),
                   (bezelColor.withAlphaComponent(0), 1))!.draw(in: box, angle: 90)
        // Inner glow on the glass only, fading in toward the bottom; up top it would draw a line against the bezel.
        let cg = NSGraphicsContext.current!
        cg.cgContext.beginTransparencyLayer(auxiliaryInfo: nil)
        hex(0xffffff, 0.10).setStroke(); path.lineWidth = 16; path.stroke()
        cg.compositingOperation = .destinationIn
        NSGradient(colorsAndLocations: (.clear, 0), (.clear, 0.35), (.white, 0.8))!.draw(in: box, angle: 90)
        cg.cgContext.endTransparencyLayer()
        cg.compositingOperation = .sourceOver
        glow(hex(0xffffff, 0.18), box.minX + box.width * 0.3, box.maxY - 6, box.width * 0.28) // highlight streak
    }
    // Plain bezel over the island's top edge: there each anti-aliased step above let a sliver of the frosted
    // glass through, a hairline once the .icon layer is scaled. The box starts 6 pt inside the bezel.
    bezelColor.setFill()
    NSRect(x: box.minX, y: box.minY - 4, width: box.width, height: 10).fill()
    NSRect(x: box.minX + ear, y: box.minY, width: box.width - 2 * ear, height: box.height * 0.3).fill()
    // Rim: faint where it leaves the bezel, brighter where the glass is.
    let rim = NSBezierPath(cgPath: islandPath(box, ear: ear, bottom: bottom, open: true).cgPath
        .copy(strokingWithWidth: 2.5, lineCap: .butt, lineJoin: .round, miterLimit: 1))
    NSGradient(colorsAndLocations: (hex(0xffffff, 0), 0), (hex(0xffffff, 0.12), 0.35), (hex(0xffffff, 0.45), 1))!
        .draw(in: rim, angle: 90)
}

let shape = rounded(tile, 185)
let bezelRect = tile.insetBy(dx: 20, dy: 20)
let screenRect = tile.insetBy(dx: 50, dy: 50), screen = rounded(screenRect, 136)
// Starts a little inside the bezel and is drawn unclipped: cut at the screen's edge, the scaled .icon layer
// showed a hairline there (both edges anti-aliased on the same fractional pixel row).
let islandBox = NSRect(x: 312, y: screenRect.minY - 6, width: 400, height: 134)

/// Only the screen changes between looks; the frame stays the same.
enum Look { case light, dark, tinted }

/// Sky to sunset; deeper in dark mode; grey for Tinted and Clear, which macOS recolours by brightness.
func display(_ look: Look) -> NSImage {
    img {
        let stops: [(NSColor, CGFloat)] = switch look {
        case .light: [(hex(0x2f8fe0), 0), (hex(0x7cd0f7), 0.38), (hex(0xfff1dc), 0.6), (hex(0xffb36b), 0.8), (hex(0xff7a1f), 1)]
        case .dark: [(hex(0x123a8a), 0), (hex(0x2f86d0), 0.38), (hex(0xffd2a0), 0.62), (hex(0xff9440), 0.8), (hex(0xe8601a), 1)]
        case .tinted: [(hex(0x8a8a8e), 0), (hex(0xd6d6da), 1)]
        }
        NSGradient(colors: stops.map(\.0), atLocations: stops.map(\.1), colorSpace: .sRGB)!.draw(in: screenRect, angle: 90)
        if look != .tinted { glow(hex(0xffe0a8, look == .dark ? 0.45 : 0.6), 512, screenRect.maxY + 20, 380) }
    }
}

/// The finished icon, for macOS 15 (.icns): everything baked in, island glass imitated.
let icon = img {
    NSGraphicsContext.saveGraphicsState()
    let sh = NSShadow(); sh.shadowColor = .black.withAlphaComponent(0.35); sh.shadowBlurRadius = 24; sh.shadowOffset = NSSize(width: 0, height: -12)
    sh.set(); NSColor.black.setFill(); shape.fill()
    NSGraphicsContext.restoreGraphicsState()

    // Aluminium frame like the MacBook, sky-to-sunset display, Liquid Glass island.
    clipped(shape) { NSGradient(colors: [hex(0xfafafb), hex(0xc8cad0)])!.draw(in: shape, angle: 90) }
    bezelColor.setFill(); rounded(bezelRect, 166).fill()
    let light = display(.light)
    clipped(screen) { put(light) }
    glassIsland(islandBox, ear: 30, bottom: 56, behind: light)
    hex(0xffffff, 0.5).setStroke(); let edge = rounded(tile.insetBy(dx: 2, dy: 2), 183); edge.lineWidth = 3; edge.stroke()
}

/// Layers for Resources/AppIcon.icon (macOS 26): the system draws the frame fill, the shape, its glass edge and the dark, tinted and clear looks.
/// Drawn in the same coordinates, scaled so the tile fills the canvas.
func layer(_ draw: @escaping () -> Void) -> NSImage {
    img {
        let t = NSAffineTransform(); t.scale(by: S / tile.width); t.translateX(by: -tile.minX, yBy: -tile.minY); t.concat()
        draw()
    }
}
func screenLayer(_ look: Look) -> NSImage {
    layer {
        bezelColor.setFill(); rounded(bezelRect, 166).fill()
        let behind = display(look)
        clipped(screen) { put(behind) }
        // Our own glass, as in the .icns: a system glass layer here draws a light line where the island
        // meets the bezel and a band across its lower part.
        glassIsland(islandBox, ear: 30, bottom: 56, behind: behind)
    }
}
func png(_ image: NSImage, _ px: Int) -> Data {
    let rep = NSBitmapImageRep(bitmapDataPlanes: nil, pixelsWide: px, pixelsHigh: px, bitsPerSample: 8, samplesPerPixel: 4,
                               hasAlpha: true, isPlanar: false, colorSpaceName: .deviceRGB, bytesPerRow: 0, bitsPerPixel: 0)!
        .retagging(with: .sRGB)! // same colours whatever display runs the script
    NSGraphicsContext.saveGraphicsState()
    NSGraphicsContext.current = NSGraphicsContext(bitmapImageRep: rep)
    NSGraphicsContext.current?.imageInterpolation = .high
    image.draw(in: NSRect(x: 0, y: 0, width: px, height: px))
    NSGraphicsContext.restoreGraphicsState()
    return rep.representation(using: .png, properties: [:])!
}

if CommandLine.arguments.count > 1 { try! png(icon, 1024).write(to: URL(fileURLWithPath: CommandLine.arguments[1])) }
let assets = URL(fileURLWithPath: "Resources/AppIcon.icon/Assets")
try! FileManager.default.createDirectory(at: assets, withIntermediateDirectories: true)
try! png(screenLayer(.light), 1024).write(to: assets.appendingPathComponent("screen.png"))
try! png(screenLayer(.dark), 1024).write(to: assets.appendingPathComponent("screen-dark.png"))
try! png(screenLayer(.tinted), 1024).write(to: assets.appendingPathComponent("screen-tinted.png"))

let set = URL(fileURLWithPath: NSTemporaryDirectory()).appendingPathComponent("AppIcon.iconset")
try? FileManager.default.removeItem(at: set)
try! FileManager.default.createDirectory(at: set, withIntermediateDirectories: true)
for pt in [16, 32, 128, 256, 512] {
    try! png(icon, pt).write(to: set.appendingPathComponent("icon_\(pt)x\(pt).png"))
    try! png(icon, pt * 2).write(to: set.appendingPathComponent("icon_\(pt)x\(pt)@2x.png"))
}
let iconutil = Process()
iconutil.executableURL = URL(fileURLWithPath: "/usr/bin/iconutil")
iconutil.arguments = ["-c", "icns", set.path, "-o", "Resources/AppIcon.icns"]
try! iconutil.run(); iconutil.waitUntilExit()
precondition(iconutil.terminationStatus == 0, "iconutil failed")
print("Resources/AppIcon.icns, Resources/AppIcon.icon")
