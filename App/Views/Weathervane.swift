import SwiftUI

/// A weathervane whose arrow points to where the wind comes from, seen from the
/// south: full width for west or east winds, narrower towards north or south.
struct Weathervane: View {
    var windDirection: Double
    var windSpeed: Double

    private var turn: Double {
        let east = sin(windDirection * .pi / 180)
        return east > 0 ? -max(east, 0.3) : max(-east, 0.3)
    }

    var body: some View {
        ZStack {
            VaneShape().scaleEffect(x: turn, anchor: .center)
            GeometryReader { box in
                let unit = box.size.width / 280
                ZStack {
                    Capsule().frame(width: 100 * unit, height: 5 * unit).position(x: 140 * unit, y: 228 * unit)
                    Circle().frame(width: 18 * unit).position(x: 140 * unit, y: 228 * unit)
                    Text("W").position(x: 74 * unit, y: 228 * unit)
                    Text("E").position(x: 206 * unit, y: 228 * unit)
                }
                .font(.system(size: 24 * unit, weight: .heavy, design: .rounded))
            }
        }
        .aspectRatio(280 / 282, contentMode: .fit)
        .accessibilityElement()
        .accessibilityLabel("Wind from the \(Conditions.compass(windDirection)), \(Int(windSpeed.rounded())) kilometres per hour")
    }
}

/// Drawn on a 280 by 282 grid with the pole at its centre.
private struct VaneShape: Shape {
    func path(in rect: CGRect) -> Path {
        let unit = rect.width / 280
        func p(_ x: CGFloat, _ y: CGFloat) -> CGPoint {
            CGPoint(x: rect.minX + (x - 32) * unit, y: rect.minY + (y - 40) * unit)
        }
        var path = Path()
        path.move(to: p(104, 84))
        path.addCurve(to: p(142, 80), control1: p(106, 66), control2: p(134, 62))
        path.addCurve(to: p(188, 122), control1: p(150, 102), control2: p(164, 120))
        path.addCurve(to: p(218, 84), control1: p(208, 122), control2: p(214, 104))
        path.addCurve(to: p(276, 58), control1: p(224, 56), control2: p(250, 44))
        path.addCurve(to: p(254, 84), control1: p(262, 62), control2: p(254, 72))
        path.addCurve(to: p(290, 98), control1: p(268, 78), control2: p(284, 84))
        path.addCurve(to: p(260, 116), control1: p(274, 96), control2: p(264, 104))
        path.addCurve(to: p(284, 134), control1: p(272, 114), control2: p(282, 122))
        path.addCurve(to: p(244, 154), control1: p(266, 132), control2: p(254, 140))
        path.addCurve(to: p(172, 190), control1: p(230, 176), control2: p(204, 192))
        path.addCurve(to: p(108, 130), control1: p(136, 188), control2: p(108, 164))
        path.addCurve(to: p(108, 96), control1: p(108, 114), control2: p(110, 104))
        path.addLine(to: p(84, 89))
        path.addLine(to: p(106, 79))
        path.closeSubpath()
        path.move(to: p(107, 74))
        path.addCurve(to: p(114, 56), control1: p(98, 56), control2: p(108, 47))
        path.addCurve(to: p(128, 54), control1: p(114, 41), control2: p(127, 40))
        path.addCurve(to: p(141, 65), control1: p(135, 44), control2: p(147, 51))
        path.addLine(to: p(141, 80))
        path.closeSubpath()
        path.move(to: p(169, 186))
        path.addLine(to: p(175, 186))
        path.addLine(to: p(175, 322))
        path.addLine(to: p(169, 322))
        path.closeSubpath()
        path.move(to: p(66, 211))
        path.addLine(to: p(292, 211))
        path.addLine(to: p(292, 217))
        path.addLine(to: p(66, 217))
        path.closeSubpath()
        path.move(to: p(66, 198))
        path.addLine(to: p(36, 214))
        path.addLine(to: p(66, 230))
        path.closeSubpath()
        path.move(to: p(276, 200))
        path.addLine(to: p(306, 200))
        path.addLine(to: p(294, 214))
        path.addLine(to: p(306, 228))
        path.addLine(to: p(276, 228))
        path.addLine(to: p(264, 214))
        path.closeSubpath()
        return path
    }
}
