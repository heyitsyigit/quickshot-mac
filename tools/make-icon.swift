// Draws the app icon. Usage: swift tools/make-icon.swift && iconutil -c icns build/AppIcon.iconset -o Resources/AppIcon.icns
import AppKit

let output = URL(fileURLWithPath: "build/AppIcon.iconset")
try FileManager.default.createDirectory(at: output, withIntermediateDirectories: true)

func color(_ hex: Int, _ alpha: CGFloat = 1) -> NSColor {
    NSColor(srgbRed: CGFloat(hex >> 16 & 255) / 255, green: CGFloat(hex >> 8 & 255) / 255,
            blue: CGFloat(hex & 255) / 255, alpha: alpha)
}

func shadow(_ alpha: CGFloat, blur: CGFloat, y: CGFloat, scale: CGFloat) {
    let s = NSShadow()
    s.shadowColor = NSColor.black.withAlphaComponent(alpha)
    s.shadowBlurRadius = blur * scale // shadows ignore the current transform
    s.shadowOffset = NSSize(width: 0, height: y * scale)
    s.set()
}

/// Draws in a 1024-point coordinate space.
func draw(scale: CGFloat) {
    let tile = NSBezierPath(roundedRect: NSRect(x: 100, y: 100, width: 824, height: 824), xRadius: 186, yRadius: 186)
    NSGraphicsContext.saveGraphicsState()
    shadow(0.3, blur: 24, y: -10, scale: scale)
    color(0x3B5BFF).setFill()
    tile.fill()
    NSGraphicsContext.restoreGraphicsState()
    NSGradient(starting: color(0x3A36E0), ending: color(0x35B6FF))!.draw(in: tile, angle: 65)

    // Viewfinder corners
    let corners = NSBezierPath()
    let (lo, hi, arm): (CGFloat, CGFloat, CGFloat) = (236, 788, 130)
    for (x, y, dx, dy) in [(lo, lo, arm, arm), (hi, lo, -arm, arm), (hi, hi, -arm, -arm), (lo, hi, arm, -arm)] {
        corners.move(to: NSPoint(x: x + dx, y: y))
        corners.appendArc(from: NSPoint(x: x, y: y), to: NSPoint(x: x, y: y + dy), radius: 56)
        corners.line(to: NSPoint(x: x, y: y + dy))
    }
    corners.lineWidth = 44
    corners.lineCapStyle = .round
    NSColor.white.setStroke()
    corners.stroke()

    // Photo in the middle
    let photo = NSBezierPath(roundedRect: NSRect(x: 322, y: 362, width: 380, height: 300), xRadius: 44, yRadius: 44)
    NSGraphicsContext.saveGraphicsState()
    shadow(0.28, blur: 30, y: -12, scale: scale)
    NSColor.white.setFill()
    photo.fill()
    NSGraphicsContext.restoreGraphicsState()

    NSGraphicsContext.saveGraphicsState()
    photo.addClip()
    color(0xFFB92E).setFill()
    NSBezierPath(ovalIn: NSRect(x: 556, y: 528, width: 80, height: 80)).fill()
    func mountain(_ points: [(CGFloat, CGFloat)], _ fill: NSColor) {
        let path = NSBezierPath()
        path.move(to: NSPoint(x: points[0].0, y: points[0].1))
        points.dropFirst().forEach { path.line(to: NSPoint(x: $0.0, y: $0.1)) }
        path.close()
        path.lineJoinStyle = .round
        path.lineWidth = 24
        fill.set()
        path.fill()
        path.stroke()
    }
    mountain([(470, 340), (604, 478), (740, 340)], color(0x6FC3FF))
    mountain([(290, 340), (442, 540), (610, 340)], color(0x3F4BEA))
    NSGraphicsContext.restoreGraphicsState()
}

for points in [16, 32, 128, 256, 512] {
    for factor in [1, 2] {
        let pixels = points * factor
        let rep = NSBitmapImageRep(bitmapDataPlanes: nil, pixelsWide: pixels, pixelsHigh: pixels, bitsPerSample: 8,
                                   samplesPerPixel: 4, hasAlpha: true, isPlanar: false,
                                   colorSpaceName: .deviceRGB, bytesPerRow: 0, bitsPerPixel: 0)!
        NSGraphicsContext.current = NSGraphicsContext(bitmapImageRep: rep)
        let scale = CGFloat(pixels) / 1024
        NSGraphicsContext.current!.cgContext.scaleBy(x: scale, y: scale)
        draw(scale: scale)
        NSGraphicsContext.current!.flushGraphics()
        let suffix = factor == 2 ? "@2x" : ""
        try rep.representation(using: .png, properties: [:])!
            .write(to: output.appendingPathComponent("icon_\(points)x\(points)\(suffix).png"))
    }
}
