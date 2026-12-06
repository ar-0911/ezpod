// Renders the ezpod app icons (PWA PNGs and the macOS .icns source) with AppKit.
// Usage: swift scripts/make-icons.swift <out-dir>
import AppKit

let out = CommandLine.arguments.count > 1 ? CommandLine.arguments[1] : "."
let colors: [NSColor] = [
    NSColor(srgbRed: 0.04, green: 0.52, blue: 1, alpha: 1),     // accent
    NSColor(srgbRed: 0.19, green: 0.82, blue: 0.35, alpha: 1),  // green
    NSColor(srgbRed: 1, green: 0.62, blue: 0.04, alpha: 1),     // orange
    NSColor(srgbRed: 0.37, green: 0.36, blue: 0.9, alpha: 1),   // purple
    NSColor(srgbRed: 0.96, green: 0.96, blue: 0.97, alpha: 1),  // white
    NSColor(srgbRed: 1, green: 0.27, blue: 0.23, alpha: 1),     // red
]

func render(size: Int, rounded: Bool) -> Data {
    let rep = NSBitmapImageRep(bitmapDataPlanes: nil, pixelsWide: size, pixelsHigh: size, bitsPerSample: 8, samplesPerPixel: 4,
                               hasAlpha: true, isPlanar: false, colorSpaceName: .deviceRGB, bytesPerRow: 0, bitsPerPixel: 0)!
    NSGraphicsContext.saveGraphicsState()
    NSGraphicsContext.current = NSGraphicsContext(bitmapImageRep: rep)
    let s = CGFloat(size)
    let bgRect = rounded ? NSRect(x: s * 0.1, y: s * 0.1, width: s * 0.8, height: s * 0.8) : NSRect(x: 0, y: 0, width: s, height: s)
    let bg = NSBezierPath(roundedRect: bgRect, xRadius: rounded ? s * 0.18 : 0, yRadius: rounded ? s * 0.18 : 0)
    NSColor.black.setFill(); bg.fill()
    if rounded { NSColor(white: 1, alpha: 0.08).setStroke(); bg.lineWidth = s * 0.006; bg.stroke() }
    // 3x2 grid of keys, inside the maskable safe zone (centre 60%).
    let area = rounded ? bgRect.insetBy(dx: s * 0.12, dy: s * 0.17) : NSRect(x: s * 0.2, y: s * 0.27, width: s * 0.6, height: s * 0.46)
    let gap = area.width * 0.07
    let w = (area.width - gap * 2) / 3, h = (area.height - gap) / 2
    for i in 0..<6 {
        let col = i % 3, row = i / 3
        let r = NSRect(x: area.minX + CGFloat(col) * (w + gap), y: area.maxY - CGFloat(row + 1) * h - CGFloat(row) * gap, width: w, height: h)
        colors[i].setFill()
        NSBezierPath(roundedRect: r, xRadius: w * 0.24, yRadius: w * 0.24).fill()
    }
    NSGraphicsContext.restoreGraphicsState()
    return rep.representation(using: .png, properties: [:])!
}

try! FileManager.default.createDirectory(atPath: out, withIntermediateDirectories: true)
for size in [192, 512] {
    try! render(size: size, rounded: false).write(to: URL(fileURLWithPath: "\(out)/icon-\(size).png"))
}
let iconset = "\(out)/ezpod.iconset"
try? FileManager.default.createDirectory(atPath: iconset, withIntermediateDirectories: true)
for (name, size) in [("16x16", 16), ("16x16@2x", 32), ("32x32", 32), ("32x32@2x", 64), ("128x128", 128), ("128x128@2x", 256),
                     ("256x256", 256), ("256x256@2x", 512), ("512x512", 512), ("512x512@2x", 1024)] {
    try! render(size: size, rounded: true).write(to: URL(fileURLWithPath: "\(iconset)/icon_\(name).png"))
}
print("icons written to \(out)")
