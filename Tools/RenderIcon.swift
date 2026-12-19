// Rebuild from the repository root with xcrun swift Tools/RenderIcon.swift.
import AppKit

func color(_ rgb: Int, alpha: CGFloat = 1) -> NSColor {
    NSColor(srgbRed: CGFloat((rgb >> 16) & 255) / 255,
            green: CGFloat((rgb >> 8) & 255) / 255,
            blue: CGFloat(rgb & 255) / 255, alpha: alpha)
}

func gradient(_ path: NSBezierPath, top: Int, bottom: Int) {
    NSGradient(starting: color(top), ending: color(bottom))!.draw(in: path, angle: -90)
}

func drawIcon(in context: CGContext, pixels: Int) {
    // Keep the same inset at every resolution, including the 16 pt menu size.
    let scale = CGFloat(pixels) / 1024
    context.scaleBy(x: scale, y: scale)
    let tile = NSBezierPath(roundedRect: NSRect(x: 100, y: 100, width: 824, height: 824),
                            xRadius: 185, yRadius: 185)
    context.saveGState()
    context.setShadow(offset: CGSize(width: 0, height: -14 * scale), blur: 22 * scale,
                      color: color(0x05122E, alpha: 0.32).cgColor)
    NSColor.black.setFill()
    tile.fill()
    context.restoreGState()
    gradient(tile, top: 0x373879, bottom: 0x10122F)
    tile.addClip()
    color(0xFFFFFF, alpha: 0.21).setStroke()
    tile.lineWidth = 10
    tile.stroke()

    // A faint track above each reading keeps all three bars on one scale.
    let bars = [(246, 290, 0x60EAFF, 0x3093FF),
                (446, 524, 0xDFBAFF, 0x9466FA),
                (646, 385, 0x9EFADD, 0x27D6AF)]
    for (x, height, top, bottom) in bars {
        func bar(_ height: Int) -> NSBezierPath {
            NSBezierPath(roundedRect: NSRect(x: x, y: 250, width: 132, height: height),
                         xRadius: 54, yRadius: 54)
        }
        color(0xE0EBFF, alpha: 0.13).setFill()
        bar(524).fill()
        gradient(bar(height), top: top, bottom: bottom)
    }
}

let iconset = URL(fileURLWithPath: "build/AppIcon.iconset")
try FileManager.default.createDirectory(at: iconset, withIntermediateDirectories: true)
for points in [16, 32, 128, 256, 512] {
    for factor in [1, 2] {
        let pixels = points * factor
        let image = NSBitmapImageRep(bitmapDataPlanes: nil, pixelsWide: pixels, pixelsHigh: pixels,
                                     bitsPerSample: 8, samplesPerPixel: 4, hasAlpha: true,
                                     isPlanar: false, colorSpaceName: .deviceRGB,
                                     bytesPerRow: 0, bitsPerPixel: 0)!
        NSGraphicsContext.saveGraphicsState()
        NSGraphicsContext.current = NSGraphicsContext(bitmapImageRep: image)!
        drawIcon(in: NSGraphicsContext.current!.cgContext, pixels: pixels)
        NSGraphicsContext.restoreGraphicsState()

        image.size = NSSize(width: points, height: points)
        let suffix = factor == 1 ? "" : "@2x"
        let name = "icon_\(points)x\(points)\(suffix).png"
        try image.representation(using: .png, properties: [:])!.write(to: iconset.appendingPathComponent(name))
    }
}

let pack = Process()
pack.executableURL = URL(fileURLWithPath: "/usr/bin/iconutil")
pack.arguments = ["--convert", "icns", iconset.path, "--output", "Host/AppIcon.icns"]
try pack.run()
pack.waitUntilExit()
exit(pack.terminationStatus)
