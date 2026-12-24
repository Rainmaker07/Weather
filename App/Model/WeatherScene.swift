import Foundation

/// How the Today screen's background looks.
enum BackdropStyle: String, CaseIterable, Identifiable {
    case sky, hills, window, lines, plain

    static let key = "background"
    var id: String { rawValue }

    var name: String {
        switch self {
        case .sky: "Sky"
        case .hills: "Hills"
        case .window: "Window"
        case .lines: "Pressure lines"
        case .plain: "Plain"
        }
    }
}

/// The current weather, reduced to what a background can show.
struct WeatherScene: Equatable {
    enum Kind: String, CaseIterable { case clear, partly, overcast, fog, rain, storm, snow }

    var kind: Kind
    var isDay: Bool
    /// Little rain or snow, as in drizzle.
    var isLight = false

    init(code: Int, isDay: Bool) {
        self.isDay = isDay
        kind = switch code {
        case 0, 1: .clear
        case 2: .partly
        case 45, 48: .fog
        case 51...67, 80...82: .rain
        case 95...99: .storm
        case _ where Conditions.isSnow(code): .snow
        default: .overcast
        }
        isLight = [51, 53, 55, 56, 61, 66, 71, 77, 80, 85].contains(code)
    }

    private var hasNightPicture: Bool { kind == .clear || kind == .partly }

    func picture(_ style: BackdropStyle) -> String {
        "\(style.rawValue)-\(kind.rawValue)" + (!isDay && hasNightPicture ? "-night" : "")
    }

    /// Pictures without a night version are darkened. A storm is dark enough already.
    var needsDarkening: Bool { !isDay && !hasNightPicture && kind != .storm }

    var isBright: Bool { isDay && kind != .rain && kind != .storm }
}
