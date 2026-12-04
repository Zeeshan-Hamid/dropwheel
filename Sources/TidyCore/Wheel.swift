import Foundation

public enum WheelHit: Equatable, Sendable {
    case center, slice(Int), outside
}

public enum Wheel {
    public static let radius: CGFloat = 176
    public static let hub: CGFloat = 62

    /// `dx`/`dy` are offsets from the wheel center with y pointing up. Slice 0 sits at 12 o'clock, clockwise.
    public static func hit(dx: CGFloat, dy: CGFloat, slices: Int) -> WheelHit {
        let distance = hypot(dx, dy)
        if distance <= hub { return .center }
        if distance > radius || slices == 0 { return .outside }
        var angle = atan2(dx, dy)
        if angle < 0 { angle += 2 * .pi }
        let step = 2 * .pi / CGFloat(slices)
        return .slice(Int((angle + step / 2) / step) % slices)
    }
}
