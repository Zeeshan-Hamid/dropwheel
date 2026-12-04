import SwiftUI
import TidyCore

/// Night-time HUD: blue-black surfaces, white lettering, a sunset accent.
struct Palette {
    private static func rgb(_ v: UInt32) -> Color {
        Color(red: Double(v >> 16 & 255) / 255, green: Double(v >> 8 & 255) / 255, blue: Double(v & 255) / 255)
    }
    let paper = rgb(0x100E17), raised = rgb(0x221E30)
    let top = rgb(0x4A4361), front = rgb(0x332E46), side = rgb(0x231F32), inside = rgb(0x0B0910)
    let edge = rgb(0x8C83AB), hairline = rgb(0x2E2940)
    let ink = Color.white, secondary = rgb(0xADA7C0)
    let accent = rgb(0xFF4F8B), accentSide = rgb(0xB22F66), onAccent = Color.white

    /// Used sparingly: the selection arc, one rule line and the main button.
    let sunset = LinearGradient(colors: [rgb(0x7A4DE8), rgb(0xE8457F), rgb(0xF58A4B)], startPoint: .leading, endPoint: .trailing)
}

extension Font {
    static func hud(_ size: CGFloat, _ weight: Font.Weight = .bold) -> Font {
        .system(size: size, weight: weight).width(.compressed)
    }
}

extension Bucket {
    var title: String { self == .duplicates ? "Duplicates" : rawValue }
}
