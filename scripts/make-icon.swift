// Generates Resources/AppIcon.icns: swift scripts/make-icon.swift
import AppKit

func color(_ hex: UInt32, _ alpha: CGFloat = 1) -> NSColor {
    NSColor(
        srgbRed: CGFloat((hex >> 16) & 0xFF) / 255,
        green: CGFloat((hex >> 8) & 0xFF) / 255,
        blue: CGFloat(hex & 0xFF) / 255,
        alpha: alpha
    )
}

func rounded(_ rect: NSRect, _ radius: CGFloat) -> NSBezierPath {
    NSBezierPath(roundedRect: rect, xRadius: radius, yRadius: radius)
}

func drawIcon() {
    let squircle = rounded(NSRect(x: 100, y: 100, width: 824, height: 824), 185)
    NSGradient(starting: color(0x2C2C2E), ending: color(0x0E0E10))!.draw(in: squircle, angle: -90)

    KeycapIcon.draw(ink: .white)
}

/// Copy of Sources/PasteJar/KeycapIcon.swift (menu bar icon): keep the two in sync.
enum KeycapIcon {
    static let bounds = NSRect(x: 152, y: 282, width: 720, height: 460)
    static let stroke: CGFloat = 25

    static func draw(ink: NSColor) {
        let context = NSGraphicsContext.current!.cgContext
        NSGraphicsContext.saveGraphicsState()
        context.beginTransparencyLayer(auxiliaryInfo: nil)
        ink.setFill()
        NSBezierPath(roundedRect: bounds, xRadius: 116, yRadius: 116).fill()
        NSGraphicsContext.current?.compositingOperation = .destinationOut
        let face = NSRect(x: bounds.minX + 28, y: bounds.minY + 50, width: bounds.width - 56, height: bounds.height - 78)
        NSBezierPath(roundedRect: face, xRadius: 99, yRadius: 99).fill()
        NSGraphicsContext.current?.compositingOperation = .sourceOver
        ink.setFill()
        ink.setStroke()
        command(center: NSPoint(x: 325, y: 534))
        shift(center: NSPoint(x: 529, y: 534))
        letterV(center: NSPoint(x: 706, y: 534))
        context.endTransparencyLayer()
        NSGraphicsContext.restoreGraphicsState()
    }

    private static func command(center c: NSPoint) {
        let side: CGFloat = 42, radius: CGFloat = 22.5
        let reach = side / 2 + radius
        let path = NSBezierPath()
        for sign in [-1.0, 1.0] as [CGFloat] {
            path.move(to: NSPoint(x: c.x + sign * side / 2, y: c.y - reach))
            path.line(to: NSPoint(x: c.x + sign * side / 2, y: c.y + reach))
            path.move(to: NSPoint(x: c.x - reach, y: c.y + sign * side / 2))
            path.line(to: NSPoint(x: c.x + reach, y: c.y + sign * side / 2))
        }
        for (dx, dy) in [(1.0, 1.0), (-1.0, 1.0), (-1.0, -1.0), (1.0, -1.0)] as [(CGFloat, CGFloat)] {
            let loop = NSPoint(x: c.x + dx * reach, y: c.y + dy * reach)
            let inner = atan2(-dy, -dx) * 180 / .pi
            path.move(to: NSPoint(x: loop.x + radius * cos((inner + 45) * .pi / 180), y: loop.y + radius * sin((inner + 45) * .pi / 180)))
            path.appendArc(withCenter: loop, radius: radius, startAngle: inner + 45, endAngle: inner + 315)
        }
        path.lineWidth = stroke
        path.lineCapStyle = .round
        path.stroke()
    }

    private static func shift(center c: NSPoint) {
        let width: CGFloat = 150, height: CGFloat = 131, stem: CGFloat = 64, head: CGFloat = 66
        let top = c.y + height / 2, bottom = c.y - height / 2, neck = top - head
        let path = NSBezierPath()
        path.move(to: NSPoint(x: c.x, y: top))
        path.line(to: NSPoint(x: c.x + width / 2, y: neck))
        path.line(to: NSPoint(x: c.x + stem / 2, y: neck))
        path.line(to: NSPoint(x: c.x + stem / 2, y: bottom))
        path.line(to: NSPoint(x: c.x - stem / 2, y: bottom))
        path.line(to: NSPoint(x: c.x - stem / 2, y: neck))
        path.line(to: NSPoint(x: c.x - width / 2, y: neck))
        path.close()
        path.lineWidth = stroke
        path.lineJoinStyle = .round
        path.stroke()
    }

    private static func letterV(center c: NSPoint) {
        let width: CGFloat = 143, height: CGFloat = 159, arm: CGFloat = 38, base: CGFloat = 44
        let top = c.y + height / 2, bottom = c.y - height / 2
        let apex = top - height * (width / 2 - arm) / (width / 2 - base / 2)
        let path = NSBezierPath()
        path.move(to: NSPoint(x: c.x - width / 2, y: top))
        path.line(to: NSPoint(x: c.x - width / 2 + arm, y: top))
        path.line(to: NSPoint(x: c.x, y: apex))
        path.line(to: NSPoint(x: c.x + width / 2 - arm, y: top))
        path.line(to: NSPoint(x: c.x + width / 2, y: top))
        path.line(to: NSPoint(x: c.x + base / 2, y: bottom))
        path.line(to: NSPoint(x: c.x - base / 2, y: bottom))
        path.close()
        path.fill()
    }
}

func png(size: Int) -> Data {
    let rep = NSBitmapImageRep(
        bitmapDataPlanes: nil, pixelsWide: size, pixelsHigh: size, bitsPerSample: 8, samplesPerPixel: 4,
        hasAlpha: true, isPlanar: false, colorSpaceName: .deviceRGB, bytesPerRow: 0, bitsPerPixel: 0
    )!
    rep.size = NSSize(width: size, height: size)
    NSGraphicsContext.saveGraphicsState()
    NSGraphicsContext.current = NSGraphicsContext(bitmapImageRep: rep)
    NSGraphicsContext.current?.imageInterpolation = .high
    let scale = CGFloat(size) / 1024
    let transform = NSAffineTransform()
    transform.scale(by: scale)
    transform.concat()
    drawIcon()
    NSGraphicsContext.restoreGraphicsState()
    return rep.representation(using: .png, properties: [:])!
}

let root = URL(fileURLWithPath: CommandLine.arguments.count > 1 ? CommandLine.arguments[1] : FileManager.default.currentDirectoryPath)
let iconset = FileManager.default.temporaryDirectory.appendingPathComponent("AppIcon-\(UUID().uuidString).iconset")
try FileManager.default.createDirectory(at: iconset, withIntermediateDirectories: true)
for base in [16, 32, 128, 256, 512] {
    try png(size: base).write(to: iconset.appendingPathComponent("icon_\(base)x\(base).png"))
    try png(size: base * 2).write(to: iconset.appendingPathComponent("icon_\(base)x\(base)@2x.png"))
}
try png(size: 1024).write(to: root.appendingPathComponent("Resources/AppIcon.png"))

let iconutil = Process()
iconutil.executableURL = URL(fileURLWithPath: "/usr/bin/iconutil")
iconutil.arguments = ["-c", "icns", iconset.path, "-o", root.appendingPathComponent("Resources/AppIcon.icns").path]
try iconutil.run()
iconutil.waitUntilExit()
try? FileManager.default.removeItem(at: iconset)
print(iconutil.terminationStatus == 0 ? "Created Resources/AppIcon.icns" : "iconutil failed")
