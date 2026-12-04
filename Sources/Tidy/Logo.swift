import AppKit

/// The Tidy mark: a file in a frosted-glass folder on a graphite tile with an amber folder. Drawn in a 100×100 box.
/// The app icon (Resources/Tidy.icns) is rendered from this same drawing.
enum Logo {
    static func menuBarIcon() -> NSImage {
        let image = NSImage(size: NSSize(width: 19, height: 19), flipped: false) { rect in
            draw(side: rect.width, detailed: false)
            return true
        }
        image.accessibilityDescription = "Tidy"
        return image
    }

    /// `detailed` adds soft shadows, which only muddy the menu-bar size. `side` is the tile's size in pixels or points.
    static func draw(side: CGFloat, detailed: Bool) {
        NSGraphicsContext.saveGraphicsState()
        defer { NSGraphicsContext.restoreGraphicsState() }
        let scale = NSAffineTransform()
        scale.scale(by: side / 100)
        scale.concat()

        func c(_ v: Int, _ a: CGFloat = 1) -> NSColor {
            NSColor(srgbRed: CGFloat(v >> 16 & 255) / 255, green: CGFloat(v >> 8 & 255) / 255, blue: CGFloat(v & 255) / 255, alpha: a)
        }
        func P(_ x: CGFloat, _ y: CGFloat) -> NSPoint { NSPoint(x: x, y: y) }
        func rounded(_ points: [NSPoint], _ radius: CGFloat) -> NSBezierPath {
            let path = CGMutablePath()
            let last = points[points.count - 1]
            path.move(to: P((last.x + points[0].x) / 2, (last.y + points[0].y) / 2))
            for i in points.indices { path.addArc(tangent1End: points[i], tangent2End: points[(i + 1) % points.count], radius: radius) }
            path.closeSubpath()
            return NSBezierPath(cgPath: path)
        }
        func paint(_ path: NSBezierPath, _ colors: [NSColor], _ from: NSPoint, _ to: NSPoint, shadow: CGFloat = 0) {
            if detailed && shadow > 0 {
                NSGraphicsContext.saveGraphicsState()
                let soft = NSShadow()
                soft.shadowColor = c(0x05010f, 0.45)
                soft.shadowBlurRadius = shadow * side / 100
                soft.shadowOffset = NSSize(width: 0, height: -shadow * 0.55 * side / 100)
                soft.set()
                colors[0].setFill()
                path.fill()
                NSGraphicsContext.restoreGraphicsState()
            }
            NSGraphicsContext.saveGraphicsState()
            path.addClip()
            NSGradient(colors: colors)?.draw(from: from, to: to, options: [.drawsBeforeStartingLocation, .drawsAfterEndingLocation])
            NSGraphicsContext.restoreGraphicsState()
        }

        paint(NSBezierPath(roundedRect: NSRect(x: 0, y: 0, width: 100, height: 100), xRadius: 23, yRadius: 23),
              [c(0x3a3d45), c(0x121317)], P(15, 100), P(85, 0))
        paint(rounded([P(18, 24), P(18, 78), P(43, 78), P(50, 69), P(78, 69), P(78, 24)], 7),
              [c(0xffb62e), c(0xe07a0c)], P(18, 78), P(78, 24), shadow: 6)
        paint(rounded([P(25, 35), P(27, 66), P(72, 62), P(70, 32)], 4), [c(0xffffff), c(0xfff3dc)], P(26, 66), P(70, 32), shadow: 3)
        paint(rounded([P(14, 20), P(22, 55), P(88, 55), P(80, 20)], 8), [c(0xffffff, 0.8), c(0xffffff, 0.36)], P(24, 55), P(80, 20), shadow: 6)
        paint(NSBezierPath(roundedRect: NSRect(x: 40, y: 35, width: 24, height: 6), xRadius: 3, yRadius: 3),
              [c(0xffa31a), c(0xff6a2b)], P(40, 38), P(64, 38))
    }
}
