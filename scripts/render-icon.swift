import AppKit
let output = URL(fileURLWithPath: CommandLine.arguments[1], isDirectory: true)
try FileManager.default.createDirectory(at: output, withIntermediateDirectories: true)
for (points, scale) in [(16,1),(16,2),(32,1),(32,2),(128,1),(128,2),(256,1),(256,2),(512,1),(512,2)] {
    let size = points * scale
    // Explicit pixels keep the ICNS representations independent of the active display scale.
    guard let bitmap = NSBitmapImageRep(bitmapDataPlanes: nil, pixelsWide: size, pixelsHigh: size,
        bitsPerSample: 8, samplesPerPixel: 4, hasAlpha: true, isPlanar: false,
        colorSpaceName: .deviceRGB, bytesPerRow: 0, bitsPerPixel: 0),
        let context = NSGraphicsContext(bitmapImageRep: bitmap) else { throw CocoaError(.fileWriteUnknown) }
    NSGraphicsContext.saveGraphicsState()
    NSGraphicsContext.current = context
    let s = CGFloat(size)
    NSColor(srgbRed: 0.063, green: 0.059, blue: 0.055, alpha: 1).setFill()
    NSBezierPath(roundedRect: NSRect(x: s * 0.08, y: s * 0.08, width: s * 0.84, height: s * 0.84), xRadius: s * 0.18, yRadius: s * 0.18).fill()
    NSColor(srgbRed: 0.92, green: 0.875, blue: 0.796, alpha: 1).setStroke()
    let rays = NSBezierPath()
    let steps = size <= 32 ? 12 : 24
    rays.lineWidth = s * (size <= 32 ? 0.035 : 0.017)
    for index in 0...steps {
        let angle = CGFloat(index) * .pi / CGFloat(steps)
        func point(_ r: CGFloat) -> NSPoint {
            NSPoint(x: s * (0.5 + cos(angle) * r), y: s * (0.345 + sin(angle) * r))
        }
        rays.move(to: point(0.1))
        rays.line(to: point(0.315))
    }
    rays.stroke()
    NSGraphicsContext.restoreGraphicsState()
    guard let png = bitmap.representation(using: .png, properties: [:]) else { throw CocoaError(.fileWriteUnknown) }
    let filename = "icon_\(points)x\(points)\(scale == 2 ? "@2x" : "").png"
    try png.write(to: output.appendingPathComponent(filename))
}
