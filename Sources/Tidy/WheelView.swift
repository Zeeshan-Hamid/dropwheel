import SwiftUI
import TidyCore

@MainActor @Observable
final class WheelModel {
    var targets: [DropAction] = []
    var hit = WheelHit.outside
    var working = false
    var toast: String?
    var fileLabel = ""
    /// A dragged PDF is a scan, so text slices will read it with OCR.
    var scan = false

    private func readsWithOCR(_ action: DropAction) -> Bool {
        if scan, case .convert(let format) = action { return format.isText }
        return false
    }

    func subtitle(_ action: DropAction) -> String { readsWithOCR(action) ? "Read with OCR" : action.family }
    func spoken(_ action: DropAction) -> String { readsWithOCR(action) ? "\(action.spoken), read with OCR" : action.spoken }
}

extension DropAction {
    var family: String {
        switch self {
        case .convert(let format): format.family
        case .combine: "Into one PDF"
        case .compress: "Smaller PDF"
        case .rotate: "Rotated PDF"
        }
    }

    var name: String {
        switch self {
        case .convert(let format): format.name
        case .combine: "Merge"
        case .compress: "Compress"
        case .rotate: "Rotate"
        }
    }

    var spoken: String {
        switch self {
        case .convert(let format): "Convert to \(format.name)"
        case .combine: "Merge into one PDF"
        case .compress: "Compress PDF"
        case .rotate: "Rotate PDF clockwise"
        }
    }
}

extension Format {
    var family: String {
        switch self {
        case .png, .jpeg, .heic, .tiff, .gif: "Image"
        case .pdf, .txt, .docx, .md, .rtf, .odt, .html: "Document"
        case .mp4, .mov: "Video"
        case .m4a, .wav, .aiff: "Audio"
        }
    }

    var name: String {
        switch self {
        case .png: "PNG image"
        case .jpeg: "JPEG image"
        case .heic: "HEIC image"
        case .tiff: "TIFF image"
        case .gif: "GIF image"
        case .pdf: "PDF"
        case .txt: "Plain text"
        case .docx: "Word"
        case .md: "Markdown"
        case .rtf: "Rich text"
        case .odt: "OpenDocument"
        case .html: "Web page"
        case .mp4: "MP4 video"
        case .mov: "QuickTime"
        case .m4a: "M4A audio"
        case .wav: "WAV audio"
        case .aiff: "AIFF audio"
        }
    }
}

struct Sector: Shape {
    var start: Angle, end: Angle
    var inner: CGFloat, outer: CGFloat

    func path(in rect: CGRect) -> Path {
        let center = CGPoint(x: rect.midX, y: rect.midY)
        var path = Path()
        path.addArc(center: center, radius: outer, startAngle: start, endAngle: end, clockwise: false)
        path.addArc(center: center, radius: inner, startAngle: end, endAngle: start, clockwise: true)
        path.closeSubpath()
        return path
    }
}

/// The inventory wheel: one wedge per format, the item drawn in it, "organize" in the middle.
struct WheelView: View {
    static let size = CGSize(width: Wheel.radius * 2 + 32, height: Wheel.radius * 2 + 84)

    let model: WheelModel
    @Environment(\.accessibilityReduceMotion) private var reduceMotion

    private let palette = Palette()

    private var selected: Int? {
        if case .slice(let i) = model.hit, model.targets.indices.contains(i) { return i }
        return nil
    }

    var body: some View {
        VStack(spacing: 8) {
            wheel.frame(width: Self.size.width, height: Self.size.width)
            plate
        }
        .frame(width: Self.size.width, height: Self.size.height, alignment: .top)
        .foregroundStyle(palette.ink)
        .animation(reduceMotion ? nil : .easeOut(duration: 0.09), value: model.hit)
    }

    private var plate: some View {
        HStack(spacing: 8) {
            if model.working { ProgressView().controlSize(.small) }
            Text(model.toast ?? (model.working ? "Working…" : model.fileLabel))
                .font(.hud(15, .semibold)).lineLimit(2).truncationMode(.middle).multilineTextAlignment(.center)
        }
        .padding(.horizontal, 16).frame(minWidth: 140, maxWidth: 330, minHeight: 36)
        .background(palette.paper.opacity(0.94))
        .overlay(alignment: .bottom) { palette.sunset.frame(height: 3) }
        .shadow(color: .black.opacity(0.35), radius: 7, y: 3)
        .fixedSize(horizontal: false, vertical: true)
    }

    private var wheel: some View {
        let r = Wheel.radius, hub = Wheel.hub
        let count = model.targets.count
        let step = 360.0 / Double(max(count, 1))
        let mid = (r + hub) / 2 + 3
        return ZStack {
            Circle().fill(palette.paper.opacity(0.9)).frame(width: r * 2, height: r * 2)
                .shadow(color: .black.opacity(0.45), radius: 10, y: 4)
            ForEach(Array(model.targets.enumerated()), id: \.element) { index, action in
                let angle = Double(index) * step - 90
                let on = selected == index
                let radians = angle * .pi / 180
                let gap = count > 1 ? 0.8 : 0
                let (start, end) = (Angle.degrees(angle - step / 2 + gap), Angle.degrees(angle + step / 2 - gap))
                let push: CGFloat = on && !reduceMotion ? 6 : 0
                ZStack {
                    Sector(start: start, end: end, inner: hub + 4, outer: r - 5)
                        .fill(on ? palette.top : Color.white.opacity(0.07))
                    Sector(start: start, end: end, inner: hub + 4, outer: r - 5)
                        .stroke(.white.opacity(on ? 0.85 : 0.14), lineWidth: 1)
                    if on { Sector(start: start, end: end, inner: r - 3, outer: r + 5).fill(palette.sunset) }
                    VStack(spacing: 1) {
                        ItemArt(action: action, lit: on)
                        Text(action.label).font(.hud(14, .heavy)).tracking(0.8).foregroundStyle(on ? .white : palette.secondary)
                    }
                    .offset(x: cos(radians) * mid, y: sin(radians) * mid)
                }
                .offset(x: cos(radians) * push, y: sin(radians) * push)
            }
            // fine detents on the inner rim
            Canvas { context, size in
                for i in 0..<72 {
                    let a = Double(i) * .pi / 36, length = i % 6 == 0 ? 6.0 : 3.0
                    var tick = Path()
                    tick.move(to: CGPoint(x: size.width / 2 + sin(a) * (hub - 1), y: size.height / 2 - cos(a) * (hub - 1)))
                    tick.addLine(to: CGPoint(x: size.width / 2 + sin(a) * (hub - 1 - length), y: size.height / 2 - cos(a) * (hub - 1 - length)))
                    context.stroke(tick, with: .color(palette.edge.opacity(0.6)), lineWidth: 0.8)
                }
            }
            center
        }
        .accessibilityElement()
        .accessibilityLabel(selected.map { model.spoken(model.targets[$0]) } ?? "Convert or organize")
    }

    private var center: some View {
        let on = model.hit == .center
        return ZStack {
            Circle().fill(on ? palette.raised : .clear).frame(width: Wheel.hub * 2 - 14, height: Wheel.hub * 2 - 14)
            Circle().strokeBorder(palette.sunset, lineWidth: on ? 3 : 0).frame(width: Wheel.hub * 2 - 14, height: Wheel.hub * 2 - 14)
            VStack(spacing: 1) {
                Text((selected.map { model.targets[$0].name } ?? "Organize").uppercased())
                    .font(.hud(18, .heavy)).tracking(0.5).lineLimit(1).minimumScaleFactor(0.7)
                Text(selected.map { model.subtitle(model.targets[$0]) } ?? (on ? "Release to file it" : "Drop in center"))
                    .font(.hud(12, .medium)).foregroundStyle(palette.secondary)
            }
            .frame(width: Wheel.hub * 2 - 24)
        }
    }
}
