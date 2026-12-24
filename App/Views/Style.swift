import SwiftUI

enum Palette {
    static let ink = Color(red: 0.051, green: 0.200, blue: 0.231)
    static let deep = Color(red: 0.039, green: 0.165, blue: 0.192)
    static let panel = Color(red: 0.090, green: 0.314, blue: 0.353)
    static let foam = Color(red: 0.945, green: 0.969, blue: 0.953)
    /// Behind a card's text on a picture: see-through, yet dark enough to read on.
    static let glass = Color(red: 0.035, green: 0.095, blue: 0.135).opacity(0.72)
    /// The empty part of a bar and thin lines. Shows up on `deep` as well as on `glass`.
    static let track = Color.white.opacity(0.17)
    static let muted = Color(red: 0.788, green: 0.875, blue: 0.859)
    static let mint = Color(red: 0.498, green: 0.816, blue: 0.722)
    static let sand = Color(red: 1.000, green: 0.851, blue: 0.627)

    static func sky(_ current: Forecast.Current?) -> [Color] {
        guard let current else { return [panel, ink] }
        if !current.isDay { return [deep, panel] }
        return current.code <= 2
            ? [Color(red: 0.08, green: 0.38, blue: 0.50), Color(red: 0.36, green: 0.64, blue: 0.70)]
            : [Color(red: 0.133, green: 0.384, blue: 0.420), Color(red: 0.30, green: 0.55, blue: 0.56)]
    }

    static func uv(_ index: Double) -> Color {
        switch index.rounded() {
        case ..<3: mint
        case ..<6: Color(red: 0.98, green: 0.82, blue: 0.29)
        case ..<8: Color(red: 0.98, green: 0.58, blue: 0.22)
        case ..<11: Color(red: 0.94, green: 0.36, blue: 0.33)
        default: Color(red: 0.72, green: 0.45, blue: 0.90)
        }
    }

    /// Blue when freezing, through green and yellow to red when hot.
    static func warmth(_ celsius: Double) -> Color {
        let hue = 0.6 * (1 - min(max((celsius + 5) / 37, 0), 1))
        return Color(hue: hue, saturation: 0.6, brightness: 0.98)
    }

    static func warning(_ level: Int?) -> Color {
        switch level {
        case 2: Color(red: 1.0, green: 0.69, blue: 0.36)
        case 3: Color(red: 1.0, green: 0.55, blue: 0.50)
        case 4: Color(red: 0.86, green: 0.66, blue: 0.96)
        default: sand
        }
    }
}

extension Double {
    /// "-0°" never appears.
    var degrees: String { "\(Int(rounded()))°" }
}

extension Forecast {
    func clock(_ date: Date) -> String {
        var style = Date.FormatStyle.dateTime.hour().minute()
        style.timeZone = timeZone
        return date.formatted(style)
    }

    func weekday(_ date: Date) -> String {
        var style = Date.FormatStyle.dateTime.weekday(.abbreviated)
        style.timeZone = timeZone
        return date.formatted(style)
    }
}

private struct CardColorKey: EnvironmentKey { static let defaultValue = Palette.deep }

extension EnvironmentValues {
    /// What cards are made of. The Today screen makes them see-through on a picture.
    var cardColor: Color {
        get { self[CardColorKey.self] }
        set { self[CardColorKey.self] = newValue }
    }
}

struct Panel: ViewModifier {
    @Environment(\.cardColor) private var cardColor
    var color: Color?
    func body(content: Content) -> some View {
        content.padding(16).frame(maxWidth: .infinity, alignment: .leading)
            .background(color ?? cardColor, in: RoundedRectangle(cornerRadius: 20, style: .continuous))
    }
}

extension View {
    func panel(_ color: Color? = nil) -> some View { modifier(Panel(color: color)) }
}

struct WeatherSymbol: View {
    var code: Int
    var isDay = true
    var body: some View {
        Image(systemName: Conditions.symbol(code, isDay: isDay))
            .symbolRenderingMode(.multicolor)
            .accessibilityLabel(Conditions.text(code))
    }
}
