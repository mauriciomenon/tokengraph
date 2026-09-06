import AppKit

enum IconGenerator {
    static func render(size: CGFloat) -> NSImage {
        let image = NSImage(size: NSSize(width: size, height: size))
        image.lockFocus()
        let bounds = NSRect(x: 0, y: 0, width: size, height: size)
        let radius = size * 0.22
        NSColor(calibratedRed: 0.09, green: 0.10, blue: 0.14, alpha: 1).setFill()
        NSBezierPath(roundedRect: bounds, xRadius: radius, yRadius: radius).fill()

        let cols = 7
        let rows = 5
        let inset = size * 0.16
        let gap = size * 0.028
        let grid = bounds.insetBy(dx: inset, dy: inset)
        let cellW = (grid.width - gap * CGFloat(cols - 1)) / CGFloat(cols)
        let cellH = (grid.height - gap * CGFloat(rows - 1)) / CGFloat(rows)
        let palette: [NSColor] = [
            NSColor(calibratedRed: 0.85, green: 0.47, blue: 0.34, alpha: 1),
            NSColor(calibratedRed: 0.13, green: 0.83, blue: 0.93, alpha: 1),
            NSColor(calibratedRed: 0.31, green: 0.27, blue: 0.90, alpha: 1),
            NSColor(calibratedRed: 0.06, green: 0.73, blue: 0.51, alpha: 1),
            NSColor(calibratedRed: 0.98, green: 0.45, blue: 0.09, alpha: 1),
        ]
        let weights: [CGFloat] = [
            0.18, 0.28, 0.22, 0.55, 0.70, 0.40, 0.20,
            0.25, 0.62, 0.88, 1.00, 0.75, 0.48, 0.30,
            0.20, 0.45, 0.68, 0.82, 0.60, 0.35, 0.18,
            0.15, 0.32, 0.50, 0.64, 0.42, 0.26, 0.14,
            0.10, 0.18, 0.28, 0.36, 0.22, 0.14, 0.08,
        ]

        for row in 0..<rows {
            for col in 0..<cols {
                let index = row * cols + col
                let weight = weights[index]
                let color = palette[col % palette.count].withAlphaComponent(0.18 + weight * 0.82)
                color.setFill()
                let cell = NSRect(
                    x: grid.minX + CGFloat(col) * (cellW + gap),
                    y: grid.maxY - CGFloat(row + 1) * cellH - CGFloat(row) * gap,
                    width: cellW,
                    height: cellH
                )
                NSBezierPath(roundedRect: cell, xRadius: cellW * 0.28, yRadius: cellW * 0.28).fill()
            }
        }
        image.unlockFocus()
        return image
    }

    static func pngData(_ image: NSImage) -> Data {
        let size = image.size
        let rep = NSBitmapImageRep(
            bitmapDataPlanes: nil,
            pixelsWide: Int(size.width),
            pixelsHigh: Int(size.height),
            bitsPerSample: 8,
            samplesPerPixel: 4,
            hasAlpha: true,
            isPlanar: false,
            colorSpaceName: .deviceRGB,
            bytesPerRow: 0,
            bitsPerPixel: 0
        )!
        NSGraphicsContext.saveGraphicsState()
        NSGraphicsContext.current = NSGraphicsContext(bitmapImageRep: rep)
        image.draw(in: NSRect(origin: .zero, size: size))
        NSGraphicsContext.restoreGraphicsState()
        return rep.representation(using: .png, properties: [:])!
    }
}

let root = URL(fileURLWithPath: CommandLine.arguments[1])
let iconset = root.appendingPathComponent("Icon.iconset")
try? FileManager.default.removeItem(at: iconset)
try FileManager.default.createDirectory(at: iconset, withIntermediateDirectories: true)

let specs: [(String, CGFloat)] = [
    ("icon_16x16.png", 16),
    ("icon_16x16@2x.png", 32),
    ("icon_32x32.png", 32),
    ("icon_32x32@2x.png", 64),
    ("icon_128x128.png", 128),
    ("icon_128x128@2x.png", 256),
    ("icon_256x256.png", 256),
    ("icon_256x256@2x.png", 512),
    ("icon_512x512.png", 512),
    ("icon_512x512@2x.png", 1024),
]
for (name, size) in specs {
    let data = IconGenerator.pngData(IconGenerator.render(size: size))
    try data.write(to: iconset.appendingPathComponent(name))
}

let process = Process()
process.executableURL = URL(fileURLWithPath: "/usr/bin/iconutil")
process.arguments = ["-c", "icns", "-o", root.appendingPathComponent("Icon.icns").path, iconset.path]
try process.run()
process.waitUntilExit()
guard process.terminationStatus == 0 else {
    fatalError("iconutil failed")
}
print("Created Icon.icns")
