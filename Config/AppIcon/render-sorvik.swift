import AppKit

// Draws the Sorvik icon: a shield holding calm water (a sheltered bay) on a deep teal tile.
// usage: render-sorvik <outdir> [--preview]
let args = CommandLine.arguments
let outDir = URL(fileURLWithPath: args[1])

func color(_ hex: UInt32, _ alpha: CGFloat = 1) -> NSColor {
    NSColor(srgbRed: CGFloat((hex >> 16) & 0xFF) / 255, green: CGFloat((hex >> 8) & 0xFF) / 255,
            blue: CGFloat(hex & 0xFF) / 255, alpha: alpha)
}

/// The shield outline inside `r`: flat top with soft corners, sides curving to a point at the bottom.
func shield(in r: NSRect) -> NSBezierPath {
    let p = NSBezierPath()
    let w = r.width, h = r.height, x = r.minX, top = r.maxY, corner = w * 0.12
    p.move(to: NSPoint(x: x + corner, y: top))
    // The top dips a little in the middle, like a classic shield.
    p.curve(to: NSPoint(x: x + w - corner, y: top),
            controlPoint1: NSPoint(x: x + w * 0.38, y: top - h * 0.045), controlPoint2: NSPoint(x: x + w * 0.62, y: top - h * 0.045))
    p.curve(to: NSPoint(x: x + w, y: top - corner), controlPoint1: NSPoint(x: x + w - corner * 0.4, y: top), controlPoint2: NSPoint(x: x + w, y: top - corner * 0.4))
    p.line(to: NSPoint(x: x + w, y: top - h * 0.42))
    p.curve(to: NSPoint(x: x + w / 2, y: r.minY),
            controlPoint1: NSPoint(x: x + w, y: top - h * 0.75), controlPoint2: NSPoint(x: x + w * 0.72, y: r.minY + h * 0.08))
    p.curve(to: NSPoint(x: x, y: top - h * 0.42),
            controlPoint1: NSPoint(x: x + w * 0.28, y: r.minY + h * 0.08), controlPoint2: NSPoint(x: x, y: top - h * 0.75))
    p.line(to: NSPoint(x: x, y: top - corner))
    p.curve(to: NSPoint(x: x + corner, y: top), controlPoint1: NSPoint(x: x, y: top - corner * 0.4), controlPoint2: NSPoint(x: x + corner * 0.4, y: top))
    p.close()
    return p
}

/// A gentle wave across `r` at height `y`, closed downward so it can be filled.
func water(in r: NSRect, y: CGFloat, amplitude: CGFloat) -> NSBezierPath {
    let p = NSBezierPath()
    let step = r.width / 2
    p.move(to: NSPoint(x: r.minX - 2, y: y))
    for i in 0..<2 {
        let x0 = r.minX + CGFloat(i) * step
        p.curve(to: NSPoint(x: x0 + step, y: y),
                controlPoint1: NSPoint(x: x0 + step * 0.35, y: y + amplitude), controlPoint2: NSPoint(x: x0 + step * 0.65, y: y - amplitude))
    }
    p.line(to: NSPoint(x: r.maxX + 2, y: r.minY - 2))
    p.line(to: NSPoint(x: r.minX - 2, y: r.minY - 2))
    p.close()
    return p
}

func render(_ px: Int) -> Data {
    let rep = NSBitmapImageRep(bitmapDataPlanes: nil, pixelsWide: px, pixelsHigh: px, bitsPerSample: 8, samplesPerPixel: 4,
                               hasAlpha: true, isPlanar: false, colorSpaceName: .deviceRGB, bytesPerRow: 0, bitsPerPixel: 0)!
    rep.size = NSSize(width: px, height: px)
    NSGraphicsContext.saveGraphicsState()
    NSGraphicsContext.current = NSGraphicsContext(bitmapImageRep: rep)
    NSGraphicsContext.current?.imageInterpolation = .high
    NSGraphicsContext.current?.shouldAntialias = true
    let s = CGFloat(px)

    // macOS icon grid: 824/1024 body, ~185/1024 corner radius, soft shadow.
    let inset = s * 100 / 1024
    let body = NSRect(x: inset, y: inset * 1.1, width: s - inset * 2, height: s - inset * 2)
    let tile = NSBezierPath(roundedRect: body, xRadius: s * 185 / 1024, yRadius: s * 185 / 1024)
    NSGraphicsContext.saveGraphicsState()
    let shadow = NSShadow()
    shadow.shadowColor = NSColor.black.withAlphaComponent(0.28)
    shadow.shadowBlurRadius = s * 18 / 1024
    shadow.shadowOffset = NSSize(width: 0, height: -s * 8 / 1024)
    shadow.set()
    NSGradient(starting: color(0x2BA39A), ending: color(0x0B3550))!.draw(in: tile, angle: -90)
    NSGraphicsContext.restoreGraphicsState()

    // A soft glass highlight on the top half.
    NSGraphicsContext.saveGraphicsState()
    tile.addClip()
    NSGradient(colors: [NSColor.white.withAlphaComponent(0.18), NSColor.white.withAlphaComponent(0)],
               atLocations: [0, 0.55], colorSpace: .sRGB)!.draw(in: body, angle: -90)
    NSGraphicsContext.restoreGraphicsState()

    // The shield.
    let sw = body.width * 0.56, sh = body.height * 0.66
    let sr = NSRect(x: body.midX - sw / 2, y: body.midY - sh / 2 - body.height * 0.015, width: sw, height: sh)
    let outline = shield(in: sr)
    NSGraphicsContext.saveGraphicsState()
    let lift = NSShadow()
    lift.shadowColor = NSColor.black.withAlphaComponent(0.25)
    lift.shadowBlurRadius = s * 20 / 1024
    lift.shadowOffset = NSSize(width: 0, height: -s * 10 / 1024)
    lift.set()
    NSGradient(starting: color(0xFFFFFF), ending: color(0xD9F2EE))!.draw(in: outline, angle: -90)
    NSGraphicsContext.restoreGraphicsState()

    // Calm water inside it: two waves, the bay the shield keeps safe.
    NSGraphicsContext.saveGraphicsState()
    outline.addClip()
    let amp = sh * 0.06
    color(0x7CCFC4).setFill()
    water(in: sr, y: sr.minY + sh * 0.50, amplitude: amp).fill()
    NSGradient(starting: color(0x1F9488), ending: color(0x0E4F6B))!.draw(in: water(in: sr, y: sr.minY + sh * 0.40, amplitude: amp), angle: -90)
    NSGraphicsContext.restoreGraphicsState()

    // A white rim keeps the shield's tip apart from the dark tile.
    outline.lineWidth = s * 14 / 1024
    NSColor.white.setStroke()
    outline.stroke()

    NSGraphicsContext.restoreGraphicsState()
    return rep.representation(using: .png, properties: [:])!
}

try FileManager.default.createDirectory(at: outDir, withIntermediateDirectories: true)
if args.contains("--preview") {
    for px in [512, 64, 32] { try render(px).write(to: outDir.appendingPathComponent("preview-\(px).png")) }
} else {
    for (pt, scale) in [(16,1),(16,2),(32,1),(32,2),(128,1),(128,2),(256,1),(256,2),(512,1),(512,2)] {
        let name = "icon_\(pt)x\(pt)\(scale == 2 ? "@2x" : "").png"
        try render(pt * scale).write(to: outDir.appendingPathComponent(name))
    }
}
