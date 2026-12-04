import SwiftUI

/// The folder as a drawer cabinet: one drawer per category, the chosen one pulled out
/// with a card standing in it for each file.
struct Cabinet: View, Animatable {
    var counts: [Int]
    var open: Int?
    var pull: Double
    let palette: Palette

    var animatableData: Double {
        get { pull }
        set { pull = newValue }
    }

    private let w = 132.0, d = 96.0, h = 17.0, reach = 66.0

    /// Isometric: x runs down-right, y down-left, z up.
    private func iso(_ x: Double, _ y: Double, _ z: Double) -> CGPoint {
        CGPoint(x: (x - y) * 0.866, y: (x + y) * 0.5 - z)
    }

    var body: some View {
        Canvas { context, size in
            let drawers = max(counts.count, 3)
            let height = Double(drawers) * h + 6
            // Fit the cabinet with a drawer fully out, so nothing shifts when one opens.
            let left = iso(0, d + reach, 0).x, right = iso(w, 0, 0).x
            let top = iso(0, 0, height).y, bottom = iso(w, d + reach, -8).y
            let scale = min(size.width / (right - left), size.height / (bottom - top), 1.15)
            context.translateBy(x: size.width / 2 - (left + right) / 2 * scale, y: size.height / 2 - (top + bottom) / 2 * scale)
            context.scaleBy(x: scale, y: scale)

            // plinth, then the carcass
            box(&context, x: (3, w - 3), y: (3, d - 3), z: (-8, 0))
            box(&context, x: (0, w), y: (0, d), z: (0, height))
            line(&context, [iso(4, 4, height), iso(w - 4, 4, height), iso(w - 4, d - 4, height), iso(4, d - 4, height), iso(4, 4, height)])
            for (x, y) in [(9.0, 9.0), (w - 9, 9), (w - 9, d - 9), (9, d - 9)] {
                let p = iso(x, y, height)
                context.stroke(Path(ellipseIn: CGRect(x: p.x - 1.6, y: p.y - 1, width: 3.2, height: 2)), with: .color(palette.edge), lineWidth: 0.6)
            }
            // closed drawers bottom up; the open one is nearest the viewer, so it goes last
            for i in (0..<drawers).reversed() where i != open { front(&context, z: z(i, drawers), y: d, lit: false) }
            if let open, open < drawers { tray(&context, z: z(open, drawers), cards: min(counts[open], 11)) }
        }
        .accessibilityHidden(true)
    }

    private func z(_ index: Int, _ drawers: Int) -> Double { 3 + Double(drawers - 1 - index) * h }

    private func quad(_ context: inout GraphicsContext, _ points: [CGPoint], _ fill: Color) {
        var path = Path()
        path.addLines(points)
        path.closeSubpath()
        context.fill(path, with: .color(fill))
        context.stroke(path, with: .color(palette.edge), style: StrokeStyle(lineWidth: 0.7, lineJoin: .round))
    }

    private func line(_ context: inout GraphicsContext, _ points: [CGPoint]) {
        var path = Path()
        path.addLines(points)
        context.stroke(path, with: .color(palette.edge.opacity(0.65)), lineWidth: 0.6)
    }

    private func box(_ c: inout GraphicsContext, x: (Double, Double), y: (Double, Double), z: (Double, Double)) {
        quad(&c, [iso(x.0, y.1, z.0), iso(x.1, y.1, z.0), iso(x.1, y.1, z.1), iso(x.0, y.1, z.1)], palette.front)
        quad(&c, [iso(x.1, y.0, z.0), iso(x.1, y.1, z.0), iso(x.1, y.1, z.1), iso(x.1, y.0, z.1)], palette.side)
        quad(&c, [iso(x.0, y.0, z.1), iso(x.1, y.0, z.1), iso(x.1, y.1, z.1), iso(x.0, y.1, z.1)], palette.top)
    }

    /// A drawer face at depth `y`, with its label holder and bar pull.
    private func front(_ c: inout GraphicsContext, z: Double, y: Double, lit: Bool) {
        func face(_ x0: Double, _ x1: Double, _ z0: Double, _ z1: Double, _ fill: Color) {
            quad(&c, [iso(x0, y, z + z0), iso(x1, y, z + z0), iso(x1, y, z + z1), iso(x0, y, z + z1)], fill)
        }
        face(5, w - 5, 1.5, h - 1.5, lit ? palette.accent : palette.front)
        face(15, 43, 5, 12, lit ? palette.onAccent : palette.raised)
        line(&c, [iso(19, y, z + 8.5), iso(37, y, z + 8.5)])
        face(w / 2 - 12, w / 2 + 20, 7, 10, lit ? palette.accentSide : palette.side)
        for x in [w - 18, w - 12] {
            let p = iso(x, y, z + h / 2)
            c.fill(Path(ellipseIn: CGRect(x: p.x - 0.8, y: p.y - 0.8, width: 1.6, height: 1.6)), with: .color(palette.edge))
        }
    }

    private func tray(_ c: inout GraphicsContext, z: Double, cards: Int) {
        let end = d + reach * pull
        guard pull > 0.02 else { return front(&c, z: z, y: d, lit: true) }
        let (z0, z1) = (z + 2.5, z + h - 3)
        quad(&c, [iso(8, d, z0), iso(w - 8, d, z0), iso(w - 8, end, z0), iso(8, end, z0)], palette.inside)
        quad(&c, [iso(8, d, z0), iso(8, end, z0), iso(8, end, z1), iso(8, d, z1)], palette.side)
        // files stand in the tray, back to front
        for i in 0..<cards {
            let y = d + (Double(i) + 0.7) * (reach * pull) / (Double(cards) + 0.6)
            let tall = z1 + 7 + Double(i % 3) * 1.5
            quad(&c, [iso(15, y, z0), iso(w - 15, y, z0), iso(w - 15, y, tall), iso(15, y, tall)], i == cards - 1 ? palette.top : palette.raised)
            let tab = 22 + Double(i % 4) * 20
            quad(&c, [iso(tab, y, tall), iso(tab + 18, y, tall), iso(tab + 16, y, tall + 3.5), iso(tab + 2, y, tall + 3.5)], palette.raised)
        }
        quad(&c, [iso(w - 8, d, z0), iso(w - 8, end, z0), iso(w - 8, end, z1), iso(w - 8, d, z1)], palette.front)
        quad(&c, [iso(w - 5, end, z + 1.5), iso(w - 5, end + 3, z + 1.5), iso(w - 5, end + 3, z + h - 1.5), iso(w - 5, end, z + h - 1.5)], palette.accentSide)
        quad(&c, [iso(5, end, z + h - 1.5), iso(w - 5, end, z + h - 1.5), iso(w - 5, end + 3, z + h - 1.5), iso(5, end + 3, z + h - 1.5)], palette.accentSide)
        front(&c, z: z, y: end + 3, lit: true)
    }
}
