import AppKit

// Draws the Cronbook app icon (an open book: a clock on the left page, a list of jobs with their
// status on the right) and writes every size into an .iconset folder for iconutil.
//
//   swift Resources/AppIcon.swift <out.iconset>

func hex(_ v: UInt32, _ a: CGFloat = 1) -> NSColor {
    NSColor(srgbRed: CGFloat(v >> 16 & 0xFF) / 255, green: CGFloat(v >> 8 & 0xFF) / 255, blue: CGFloat(v & 0xFF) / 255, alpha: a)
}

let green: UInt32 = 0x34C759, red: UInt32 = 0xFF453A, accent: UInt32 = 0xFF6B3D, ink: UInt32 = 0xC9CCD6

func shadowed(blur: CGFloat, alpha: CGFloat, _ draw: () -> Void) {
    NSGraphicsContext.saveGraphicsState()
    let s = NSShadow()
    (s.shadowColor, s.shadowBlurRadius, s.shadowOffset) = (NSColor.black.withAlphaComponent(alpha), blur, NSSize(width: 0, height: -blur / 3))
    s.set()
    draw()
    NSGraphicsContext.restoreGraphicsState()
}

func pill(_ r: NSRect, _ colour: UInt32) {
    hex(colour).setFill()
    NSBezierPath(roundedRect: r, xRadius: r.height / 2, yRadius: r.height / 2).fill()
}

func hand(_ c: NSPoint, angle: CGFloat, length: CGFloat, width: CGFloat) {
    let p = NSBezierPath()
    p.move(to: c)
    p.line(to: NSPoint(x: c.x + length * cos(angle * .pi / 180), y: c.y + length * sin(angle * .pi / 180)))
    (p.lineWidth, p.lineCapStyle) = (width, .round)
    NSColor.white.setStroke()
    p.stroke()
}

func drawIcon(in r: NSRect) {
    let w = r.width

    // Tile: the macOS icon shape on Apple's 824/1024 grid.
    let tile = r.insetBy(dx: w * 0.0977, dy: w * 0.0977)
    NSGradient(starting: hex(0x3A3F55), ending: hex(0x14151D))!
        .draw(in: NSBezierPath(roundedRect: tile, xRadius: tile.width * 0.225, yRadius: tile.width * 0.225), angle: -90)

    // Book: orange cover peeking out under two white pages.
    let top = r.minY + w * 0.71, bottom = r.minY + w * 0.31
    let left = NSRect(x: r.midX - w * 0.285, y: bottom, width: w * 0.275, height: top - bottom)
    let right = NSRect(x: r.midX + w * 0.01, y: bottom, width: w * 0.275, height: top - bottom)
    hex(accent).setFill()
    NSBezierPath(roundedRect: NSRect(x: left.minX - w * 0.02, y: bottom - w * 0.03, width: right.maxX - left.minX + w * 0.04,
                                     height: top - bottom + w * 0.03), xRadius: w * 0.04, yRadius: w * 0.04).fill()
    for page in [left, right] {
        shadowed(blur: w * 0.04, alpha: 0.15) {
            NSColor.white.setFill()
            NSBezierPath(roundedRect: page, xRadius: w * 0.025, yRadius: w * 0.025).fill()
        }
    }
    hex(0x000000, 0.12).setFill()
    NSRect(x: r.midX - w * 0.004, y: bottom, width: w * 0.008, height: top - bottom).fill()

    // Left page: a clock.
    let c = NSPoint(x: left.midX, y: left.midY), radius = w * 0.09
    hex(accent).setFill()
    NSBezierPath(ovalIn: NSRect(x: c.x - radius, y: c.y - radius, width: radius * 2, height: radius * 2)).fill()
    hand(c, angle: 90, length: radius * 0.68, width: w * 0.024)
    hand(c, angle: 15, length: radius * 0.5, width: w * 0.024)

    // Right page: jobs, each with a status dot.
    for (i, status) in [green, green, red, green].enumerated() {
        let y = top - w * 0.07 - CGFloat(i) * w * 0.087, d = w * 0.04, x = right.minX + w * 0.035
        hex(status).setFill()
        NSBezierPath(ovalIn: NSRect(x: x, y: y - d / 2, width: d, height: d)).fill()
        pill(NSRect(x: x + d + w * 0.035, y: y - w * 0.014, width: w * 0.13 * (i == 2 ? 0.7 : 1), height: w * 0.028), ink)
    }
}

func png(points: CGFloat, scale: CGFloat) -> Data {
    let px = Int(points * scale)
    let rep = NSBitmapImageRep(bitmapDataPlanes: nil, pixelsWide: px, pixelsHigh: px, bitsPerSample: 8, samplesPerPixel: 4,
                               hasAlpha: true, isPlanar: false, colorSpaceName: .deviceRGB, bytesPerRow: 0, bitsPerPixel: 0)!
    rep.size = NSSize(width: points, height: points)
    NSGraphicsContext.saveGraphicsState()
    NSGraphicsContext.current = NSGraphicsContext(bitmapImageRep: rep)
    drawIcon(in: NSRect(x: 0, y: 0, width: points, height: points))
    NSGraphicsContext.restoreGraphicsState()
    return rep.representation(using: .png, properties: [:])!
}

guard CommandLine.arguments.count == 2 else {
    print("usage: swift AppIcon.swift <out.iconset>")
    exit(1)
}
let dir = URL(fileURLWithPath: CommandLine.arguments[1])
try FileManager.default.createDirectory(at: dir, withIntermediateDirectories: true)
for points in [16, 32, 128, 256, 512] {
    for scale in [1, 2] {
        let name = "icon_\(points)x\(points)\(scale == 2 ? "@2x" : "").png"
        try png(points: CGFloat(points), scale: CGFloat(scale)).write(to: dir.appendingPathComponent(name))
    }
}
print("wrote \(dir.path)")
