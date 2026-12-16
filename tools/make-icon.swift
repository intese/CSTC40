// Erzeugt Resources/AppIcon.icns: ./tools/make-icon.sh
import AppKit

func render(_ px: Int) -> Data {
    let rep = NSBitmapImageRep(bitmapDataPlanes: nil, pixelsWide: px, pixelsHigh: px, bitsPerSample: 8, samplesPerPixel: 4,
                               hasAlpha: true, isPlanar: false, colorSpaceName: .deviceRGB, bytesPerRow: 0, bitsPerPixel: 0)!
    NSGraphicsContext.saveGraphicsState()
    NSGraphicsContext.current = NSGraphicsContext(bitmapImageRep: rep)
    let s = CGFloat(px) / 1024
    let ctx = NSGraphicsContext.current!.cgContext
    ctx.scaleBy(x: s, y: s)

    // Grundform nach macOS-Raster: 824 pt Quadrat, mittig, mit Schatten
    let body = NSRect(x: 100, y: 100, width: 824, height: 824)
    let shape = NSBezierPath(roundedRect: body, xRadius: 185, yRadius: 185)
    ctx.saveGState()
    ctx.setShadow(offset: CGSize(width: 0, height: -12), blur: 28, color: NSColor.black.withAlphaComponent(0.45).cgColor)
    NSColor.black.setFill(); shape.fill()
    ctx.restoreGState()
    shape.addClip()
    NSGradient(colors: [NSColor(red: 0.20, green: 0.22, blue: 0.29, alpha: 1), NSColor(red: 0.07, green: 0.08, blue: 0.11, alpha: 1)])!
        .draw(in: body, angle: -90)

    // Tastenraster 4 × 8, unten eine 2u-Leertaste. y wächst nach oben.
    let cols = 8, rows = 4, gap: CGFloat = 16
    let area = body.insetBy(dx: 70, dy: 150)
    let u = (area.width - gap * CGFloat(cols - 1)) / CGFloat(cols)
    let blue = NSColor(red: 0.20, green: 0.52, blue: 1.0, alpha: 1), orange = NSColor(red: 1.0, green: 0.58, blue: 0.10, alpha: 1)
    let totalH = u * CGFloat(rows) + gap * CGFloat(rows - 1)
    let top = area.midY + totalH / 2
    for r in 0..<rows {
        var c = 0
        while c < cols {
            let span = (r == 3 && c == 3) ? 2 : 1
            let x = area.minX + CGFloat(c) * (u + gap)
            let y = top - CGFloat(r + 1) * u - CGFloat(r) * gap
            let rect = NSRect(x: x, y: y, width: u * CGFloat(span) + gap * CGFloat(span - 1), height: u)
            let color: NSColor
            switch (r, c) {
            case (1, 1): color = orange          // gehaltene Layer-Taste
            case (0, 5), (0, 6), (1, 5), (1, 6), (2, 5), (2, 6): color = blue.withAlphaComponent(0.95)
            default: color = NSColor.white.withAlphaComponent(0.15)
            }
            color.setFill()
            NSBezierPath(roundedRect: rect, xRadius: 22, yRadius: 22).fill()
            c += span
        }
    }
    // Glanz oben
    NSGradient(colors: [NSColor.white.withAlphaComponent(0.10), NSColor.white.withAlphaComponent(0)])!
        .draw(in: NSRect(x: body.minX, y: body.midY, width: body.width, height: body.height / 2), angle: -90)
    NSGraphicsContext.restoreGraphicsState()
    return rep.representation(using: .png, properties: [:])!
}

let dir = CommandLine.arguments[1]
for (name, px) in [("16x16", 16), ("16x16@2x", 32), ("32x32", 32), ("32x32@2x", 64), ("128x128", 128), ("128x128@2x", 256),
                   ("256x256", 256), ("256x256@2x", 512), ("512x512", 512), ("512x512@2x", 1024)] {
    try! render(px).write(to: URL(fileURLWithPath: "\(dir)/icon_\(name).png"))
}
