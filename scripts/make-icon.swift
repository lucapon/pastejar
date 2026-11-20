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

    drawJar(ink: .white)
}

/// Same shape as JarIcon.draw(ink:) in Sources/PasteJar/JarIcon.swift (menu bar icon): keep the two in sync.
func drawJar(ink: NSColor) {
    let context = NSGraphicsContext.current!.cgContext
    let lid = NSRect(x: 322, y: 712, width: 380, height: 104)
    context.beginTransparencyLayer(auxiliaryInfo: nil)
    ink.setFill()
    rounded(lid, 30).fill()
    NSGraphicsContext.current?.compositingOperation = .destinationOut
    for index in 0..<5 {
        rounded(NSRect(x: lid.minX + 50 + CGFloat(index) * 64, y: lid.minY + 22, width: 24, height: lid.height - 44), 12).fill()
    }
    context.endTransparencyLayer()

    ink.setStroke()
    let jar = rounded(NSRect(x: 282, y: 200, width: 460, height: 500), 80)
    jar.lineWidth = 56
    jar.stroke()

    let layers: [(alpha: CGFloat, width: CGFloat, angle: CGFloat)] = [(1, 280, -4), (0.55, 280, 4), (0.25, 280, -3)]
    for (index, layer) in layers.enumerated() {
        NSGraphicsContext.saveGraphicsState()
        let transform = NSAffineTransform()
        transform.translateX(by: 512, yBy: 318 + CGFloat(index) * 110)
        transform.rotate(byDegrees: layer.angle)
        transform.concat()
        ink.withAlphaComponent(layer.alpha).setFill()
        rounded(NSRect(x: -layer.width / 2, y: -40, width: layer.width, height: 80), 33).fill()
        NSGraphicsContext.restoreGraphicsState()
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
