import Foundation

/// WMO weather interpretation codes, as used by Open-Meteo.
enum Conditions {
    static func text(_ code: Int) -> String {
        switch code {
        case 0: "Clear"
        case 1: "Mostly clear"
        case 2: "Partly cloudy"
        case 3: "Overcast"
        case 45, 48: "Fog"
        case 51, 53, 55: "Drizzle"
        case 56, 57: "Freezing drizzle"
        case 61: "Light rain"
        case 63: "Rain"
        case 65: "Heavy rain"
        case 66, 67: "Freezing rain"
        case 71: "Light snow"
        case 73: "Snow"
        case 75: "Heavy snow"
        case 77: "Snow grains"
        case 80, 81: "Showers"
        case 82: "Heavy showers"
        case 85, 86: "Snow showers"
        case 95: "Thunderstorm"
        case 96, 99: "Thunderstorm with hail"
        default: "Unknown"
        }
    }

    static func symbol(_ code: Int, isDay: Bool = true) -> String {
        switch code {
        case 0: isDay ? "sun.max.fill" : "moon.stars.fill"
        case 1, 2: isDay ? "cloud.sun.fill" : "cloud.moon.fill"
        case 3: "cloud.fill"
        case 45, 48: "cloud.fog.fill"
        case 51, 53, 55: "cloud.drizzle.fill"
        case 56, 57, 66, 67: "cloud.sleet.fill"
        case 61, 63: "cloud.rain.fill"
        case 65, 82: "cloud.heavyrain.fill"
        case 71, 73, 75, 77, 85, 86: "cloud.snow.fill"
        case 80, 81: isDay ? "cloud.sun.rain.fill" : "cloud.moon.rain.fill"
        case 95, 96, 99: "cloud.bolt.rain.fill"
        default: "questionmark.circle"
        }
    }

    static func isSnow(_ code: Int) -> Bool { (71...77).contains(code) || code == 85 || code == 86 }

    /// One code for a stretch of time: rain or snow anywhere in it matters more than the usual sky.
    static func overall(_ codes: [Int]) -> Int? {
        codes.filter { $0 >= 51 }.max()
            ?? Dictionary(grouping: codes, by: { $0 }).max { ($0.value.count, $0.key) < ($1.value.count, $1.key) }?.key
    }

    static func compass(_ degrees: Double) -> String {
        let names = ["N", "NE", "E", "SE", "S", "SW", "W", "NW"]
        let turn = (degrees.truncatingRemainder(dividingBy: 360) + 360).truncatingRemainder(dividingBy: 360)
        return names[Int((turn / 45).rounded()) % 8]
    }

    /// European Air Quality Index bands.
    static func airQuality(_ index: Int) -> String {
        switch index {
        case ..<20: "Good"
        case ..<40: "Fair"
        case ..<60: "Moderate"
        case ..<80: "Poor"
        case ..<100: "Very poor"
        default: "Extremely poor"
        }
    }

    static func airAdvice(_ index: Int) -> String {
        switch index {
        case ..<40: "A good time to be outside."
        case ..<60: "Fine for most people. Sensitive people may want to take it easier."
        case ..<80: "Consider less strenuous activity outdoors, especially with asthma."
        default: "Limit time outdoors and avoid hard exercise there."
        }
    }

    static func uv(_ index: Double) -> String {
        switch index.rounded() {
        case ..<3: "Low"
        case ..<6: "Moderate"
        case ..<8: "High"
        case ..<11: "Very high"
        default: "Extreme"
        }
    }
}

/// One plain sentence about rain or snow in the next 12 hours.
enum RainSummary {
    static func text(hours: [Forecast.Hour], now: Date, clock: (Date) -> String) -> String {
        let next = Array(hours.filter { $0.start.addingTimeInterval(3600) > now }.prefix(12))
        guard !next.isEmpty else { return "No hourly forecast available." }

        guard let first = next.firstIndex(where: isWet) else {
            let highest = next.map(\.probability).max() ?? 0
            return highest >= 20
                ? "Mostly dry, with up to a \(highest)% chance of rain in the next 12 hours."
                : "No rain expected in the next 12 hours."
        }
        let last = next[first...].firstIndex { !isWet($0) }
        let kind = Conditions.isSnow(next[first].code) ? "Snow" : "Rain"
        let end = last.map { clock(next[$0].start) }

        if next[first].start <= now {
            return end.map { "\(kind) likely until about \($0)." } ?? "\(kind) likely for the next 12 hours."
        }
        let start = clock(next[first].start)
        return end.map { "\(kind) likely from \(start) to about \($0)." } ?? "\(kind) likely from \(start) onwards."
    }

    static func isWet(_ hour: Forecast.Hour) -> Bool {
        hour.probability >= 50 && hour.precipitation >= 0.1
    }
}
