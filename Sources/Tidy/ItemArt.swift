import SwiftUI
import TidyCore

/// Each wheel action as a small isometric object, shaded by face like the cabinet.
struct ItemArt: View {
    let action: DropAction
    var lit = false
    private let palette = Palette()

    var body: some View {
        Canvas { context, size in
            context.translateBy(x: size.width / 2, y: size.height / 2)
            context.scaleBy(x: size.width / 56, y: size.width / 56)
            var pen = Pen(context: context, palette: palette, lit: lit)
            switch action {
            case .combine: merged(&pen)
            case .compress: squeezed(&pen)
            case .rotate: rotated(&pen)
            case .convert(let format): draw(format, &pen)
            }
        }
        .frame(width: 66, height: 60)
        .accessibilityHidden(true)
    }

    private func draw(_ format: Format, _ pen: inout Pen) {
        switch format {
        case .png, .jpeg, .heic, .tiff, .gif: photo(&pen)
        case .pdf: bound(&pen)
        case .docx, .md, .rtf, .odt: pages(&pen, pencil: true)
        case .txt: pages(&pen, pencil: false)
        case .html: browser(&pen)
        case .mp4, .mov: reel(&pen)
        case .m4a, .wav, .aiff: speaker(&pen)
        }
    }

    private struct Pen {
        var context: GraphicsContext
        let palette: Palette
        let lit: Bool

        func iso(_ x: Double, _ y: Double, _ z: Double) -> CGPoint {
            CGPoint(x: (x - y) * 0.866, y: (x + y) * 0.5 - z)
        }
        var face: [Color] {  // top, front-left, front-right
            lit ? [.white, Color(white: 0.84), Color(white: 0.66)] : [Color(white: 0.78), Color(white: 0.56), Color(white: 0.4)]
        }
        mutating func shape(_ points: [CGPoint], _ fill: Color) {
            var path = Path()
            path.addLines(points)
            path.closeSubpath()
            context.fill(path, with: .color(fill))
            context.stroke(path, with: .color(palette.inside), style: StrokeStyle(lineWidth: 0.9, lineJoin: .round))
        }
        mutating func box(_ x: Double, _ y: Double, _ z: Double, _ w: Double, _ d: Double, _ h: Double, top: Color? = nil) {
            shape([iso(x, y + d, z), iso(x + w, y + d, z), iso(x + w, y + d, z + h), iso(x, y + d, z + h)], face[1])
            shape([iso(x + w, y, z), iso(x + w, y + d, z), iso(x + w, y + d, z + h), iso(x + w, y, z + h)], face[2])
            shape([iso(x, y, z + h), iso(x + w, y, z + h), iso(x + w, y + d, z + h), iso(x, y + d, z + h)], top ?? face[0])
        }
        mutating func line(_ a: CGPoint, _ b: CGPoint, _ color: Color, _ width: Double = 1.1) {
            var path = Path()
            path.move(to: a)
            path.addLine(to: b)
            context.stroke(path, with: .color(color), style: StrokeStyle(lineWidth: width, lineCap: .round))
        }
        mutating func disc(_ x: Double, _ y: Double, _ z: Double, _ r: Double, _ fill: Color) {
            shape((0..<32).map { i in
                let a = Double(i) / 32 * 2 * .pi
                return iso(x + cos(a) * r, y + sin(a) * r, z)
            }, fill)
        }
    }

    /// A framed print lying flat: mount, two hills, a sun.
    private func photo(_ p: inout Pen) {
        p.box(-18, -15, -5, 36, 30, 5)
        p.shape([p.iso(-14, -11, 0), p.iso(14, -11, 0), p.iso(14, 11, 0), p.iso(-14, 11, 0)], p.palette.raised)
        p.shape([p.iso(-14, 11, 0), p.iso(-4, -3, 0), p.iso(5, 11, 0)], p.face[2])
        p.shape([p.iso(-1, 11, 0), p.iso(8, 1, 0), p.iso(14, 11, 0)], p.face[1])
        p.disc(7, -5, 0, 3.5, p.palette.accent)
    }

    /// A bound report: cover, page block, spine band.
    private func bound(_ p: inout Pen) {
        p.box(-13, -16, -9, 26, 32, 2)
        p.box(-12, -15, -7, 24, 30, 7)
        for z in [-5.2, -3.4, -1.6] { p.line(p.iso(-12, 15, z), p.iso(12, 15, z), p.palette.edge, 0.6) }
        p.box(-13, -16, 0, 26, 32, 2)
        p.box(-9, -16, 2, 5, 32, 0.8, top: p.palette.accent)
        for y in [-6.0, -1, 4] { p.line(p.iso(0, y, 2), p.iso(9, y, 2), p.palette.inside) }
    }

    /// Loose sheets, with a pencil when the format is made for editing.
    private func pages(_ p: inout Pen, pencil: Bool) {
        for i in 0..<3 { p.box(-13 + Double(i) * 1.5, -16 + Double(i), -8 + Double(i) * 3, 25, 31, 1.4) }
        for (i, y) in [-9.0, -4, 1, 6, 11].enumerated() {
            p.line(p.iso(-6, y, -0.6), p.iso(i == 4 ? 2 : 10, y, -0.6), p.palette.inside)
        }
        if pencil {
            p.box(8, -14, 3, 4, 24, 3, top: p.palette.accent)
            p.shape([p.iso(8, 10, 6), p.iso(12, 10, 6), p.iso(10, 16, 4.5)], p.face[0])
        }
    }

    /// A browser window as a thin slab with its toolbar.
    private func browser(_ p: inout Pen) {
        p.box(-18, -14, -6, 36, 28, 4)
        p.shape([p.iso(-18, -14, -2), p.iso(18, -14, -2), p.iso(18, -7, -2), p.iso(-18, -7, -2)], p.face[2])
        for x in [-14.0, -10, -6] { p.disc(x, -10.5, -2, 1.3, p.palette.accent) }
        p.box(-14, -3, -2, 12, 13, 3)
        for y in [-1.0, 4, 9] { p.line(p.iso(2, y, -2), p.iso(14, y, -2), p.palette.inside) }
    }

    /// A film reel with a strip leaving it.
    private func reel(_ p: inout Pen) {
        p.box(0, 8, -9, 20, 8, 1)
        for x in [3.0, 9, 15] { p.line(p.iso(x, 10, -8), p.iso(x + 2, 10, -8), p.palette.inside, 1.4) }
        p.disc(-2, -2, -7, 17, p.face[2])
        p.disc(-2, -2, -2, 17, p.face[0])
        for i in 0..<5 {
            let a = Double(i) / 5 * 2 * .pi
            p.disc(-2 + cos(a) * 10, -2 + sin(a) * 10, -2, 3.6, p.palette.inside)
        }
        p.disc(-2, -2, -2, 3, p.palette.accent)
    }

    /// A small cabinet speaker, cone on its front face.
    private func speaker(_ p: inout Pen) {
        p.box(-11, -9, -17, 22, 18, 33)
        for (z, r) in [(-6.0, 7.5), (8.0, 4.0)] {
            for (scale, fill) in [(1.0, p.palette.inside), (0.65, p.face[2]), (0.28, p.palette.accent)] {
                p.shape((0..<32).map { i in
                    let a = Double(i) / 32 * 2 * .pi
                    return p.iso(cos(a) * r * scale, 9, z + sin(a) * r * scale)
                }, fill)
            }
        }
    }

    /// Three sheets fanned out, clamped by one clip into a single stack.
    private func merged(_ p: inout Pen) {
        for (i, o) in [(-7.0, -5.0), (0, 0), (7, 5)].enumerated() {
            p.box(-11 + o.0, -14 + o.1, -9 + Double(i) * 4, 22, 28, 1.4)
        }
        p.box(-9, -16, 3, 18, 3, 3, top: p.palette.accent)
        for y in [-8.0, -3, 2] { p.line(p.iso(-6, y, 4.4), p.iso(8, y, 4.4), p.palette.inside) }
    }

    /// A slim report pressed between two clamp plates, a screw bearing down.
    private func squeezed(_ p: inout Pen) {
        p.box(-16, -16, -13, 32, 32, 3)
        p.box(-12, -13, -10, 24, 26, 3)
        p.line(p.iso(-12, 13, -8.5), p.iso(12, 13, -8.5), p.palette.edge, 0.6)
        p.box(-16, -16, -7, 32, 32, 3)
        p.box(-2, -2, -4, 4, 4, 10, top: p.palette.accent)
        p.box(-9, -2, 6, 18, 4, 2, top: p.palette.accent)
    }

    /// A report beneath a clockwise circular arrow.
    private func rotated(_ p: inout Pen) {
        bound(&p)
        let startAngle = 0.25
        let endAngle = 5.55
        let points = (0...18).map { i in
            let angle = startAngle + (endAngle - startAngle) * Double(i) / 18
            return p.iso(12 * cos(angle), 12 * sin(angle), 8)
        }
        for i in 0..<(points.count - 1) {
            p.line(points[i], points[i + 1], p.palette.accent, 1.6)
        }
        let end = points[points.count - 1]
        for radius in [8.0, 16.0] {
            let wing = p.iso(radius * cos(endAngle - 0.38), radius * sin(endAngle - 0.38), 8)
            p.line(end, wing, p.palette.accent, 1.6)
        }
    }
}
