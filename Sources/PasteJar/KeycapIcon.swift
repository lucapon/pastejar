import AppKit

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
