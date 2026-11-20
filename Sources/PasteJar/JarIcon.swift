import AppKit

/// The jar glyph in the 1024×1024 icon space. scripts/make-icon.swift draws the same shape for the app icon.
enum JarIcon {
    static let bounds = NSRect(x: 254, y: 172, width: 516, height: 644)

    static func draw(ink: NSColor) {
        let context = NSGraphicsContext.current!.cgContext
        let lid = NSRect(x: 322, y: 712, width: 380, height: 104)
        context.beginTransparencyLayer(auxiliaryInfo: nil)
        ink.setFill()
        NSBezierPath(roundedRect: lid, xRadius: 30, yRadius: 30).fill()
        NSGraphicsContext.current?.compositingOperation = .destinationOut
        for index in 0..<5 {
            let groove = NSRect(x: lid.minX + 50 + CGFloat(index) * 64, y: lid.minY + 22, width: 24, height: lid.height - 44)
            NSBezierPath(roundedRect: groove, xRadius: 12, yRadius: 12).fill()
        }
        context.endTransparencyLayer()

        ink.setStroke()
        let jar = NSBezierPath(roundedRect: NSRect(x: 282, y: 200, width: 460, height: 500), xRadius: 80, yRadius: 80)
        jar.lineWidth = 56
        jar.stroke()

        let layers: [(alpha: CGFloat, angle: CGFloat)] = [(1, -4), (0.55, 4), (0.25, -3)]
        for (index, layer) in layers.enumerated() {
            NSGraphicsContext.saveGraphicsState()
            let transform = NSAffineTransform()
            transform.translateX(by: 512, yBy: 318 + CGFloat(index) * 110)
            transform.rotate(byDegrees: layer.angle)
            transform.concat()
            ink.withAlphaComponent(layer.alpha).setFill()
            NSBezierPath(roundedRect: NSRect(x: -140, y: -40, width: 280, height: 80), xRadius: 33, yRadius: 33).fill()
            NSGraphicsContext.restoreGraphicsState()
        }
    }
}
