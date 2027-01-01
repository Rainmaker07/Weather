import Foundation

/// Grains per cubic metre. Nil where the service has no figure.
struct Pollen: Codable, Equatable {
    var tree: Double?
    var grass: Double?
    var weed: Double?

    func amount(_ kind: PollenKind) -> Double? {
        switch kind {
        case .tree: tree
        case .grass: grass
        case .weed: weed
        }
    }
}

enum PollenKind: CaseIterable {
    case tree, grass, weed

    var name: String {
        switch self {
        case .tree: "Tree"
        case .grass: "Grass"
        case .weed: "Weed"
        }
    }

    var icon: String {
        switch self {
        case .tree: "tree.fill"
        case .grass: "leaf.fill"
        case .weed: "camera.macro"
        }
    }

    /// Where low, medium, high and very high end, following the usual US allergy network bands.
    var limits: [Double] {
        switch self {
        case .tree: [15, 90, 1500]
        case .grass: [5, 20, 200]
        case .weed: [10, 50, 500]
        }
    }
}

enum PollenLevel: Int, Comparable {
    case minimal = 1, low, medium, high, veryHigh

    init(grains: Double, kind: PollenKind) {
        if grains < 1 {
            self = .minimal
        } else {
            self = PollenLevel(rawValue: 2 + kind.limits.filter { grains >= $0 }.count) ?? .veryHigh
        }
    }

    var name: String { ["Minimal", "Low", "Medium", "High", "Very high"][rawValue - 1] }

    static func < (a: PollenLevel, b: PollenLevel) -> Bool { a.rawValue < b.rawValue }
}

/// What the hourly card can show under each hour.
enum HourValue: String, Codable, CaseIterable, Identifiable {
    case rainChance, rainAmount, feelsLike, wind, gusts, humidity, uv, cloudCover, pressure

    var id: String { rawValue }

    var title: String {
        switch self {
        case .rainChance: "Rain chance"
        case .rainAmount: "Rain amount"
        case .feelsLike: "Feels like"
        case .wind: "Wind"
        case .gusts: "Gusts"
        case .humidity: "Humidity"
        case .uv: "UV"
        case .cloudCover: "Cloud"
        case .pressure: "Pressure"
        }
    }

    func text(_ hour: Forecast.Hour) -> String {
        func whole(_ value: Double?, _ unit: String) -> String { value.map { "\(Int($0.rounded()))\(unit)" } ?? "–" }
        return switch self {
        case .rainChance: "\(hour.probability)%"
        case .rainAmount: Readings.millimetres(hour.precipitation)
        case .feelsLike: hour.feelsLike?.degrees ?? "–"
        case .wind: whole(hour.windSpeed, " km/h")
        case .gusts: whole(hour.windGusts, " km/h")
        case .humidity: whole(hour.humidity, "%")
        case .uv: "UV " + whole(hour.uv, "")
        case .cloudCover: whole(hour.cloudCover, "%")
        case .pressure: whole(hour.pressure, "")
        }
    }
}

/// What the daily card can show for each day.
enum DayValue: String, Codable, CaseIterable, Identifiable {
    case rainChance, rainAmount, uv, wind, sunrise, sunset

    var id: String { rawValue }

    var title: String {
        switch self {
        case .rainChance: "Rain chance"
        case .rainAmount: "Rain amount"
        case .uv: "UV index"
        case .wind: "Strongest wind"
        case .sunrise: "Sunrise"
        case .sunset: "Sunset"
        }
    }

    var short: String {
        switch self {
        case .rainChance: "Rain"
        case .rainAmount: "Amount"
        case .uv: "UV"
        case .wind: "Wind"
        case .sunrise: "↑"
        case .sunset: "↓"
        }
    }

    func text(_ day: Forecast.Day, _ forecast: Forecast) -> String {
        let found: String? = switch self {
        case .rainChance: day.probability.map { "\($0)%" }
        case .rainAmount: day.precipitation.map(Readings.millimetres)
        case .uv: day.uvIndex.map { "\(Int($0.rounded()))" }
        case .wind: forecast.hours(on: day.date).compactMap(\.windSpeed).max().map { "\(Int($0.rounded())) km/h" }
        case .sunrise: day.sunrise.map(forecast.clock)
        case .sunset: day.sunset.map(forecast.clock)
        }
        return found ?? "–"
    }
}

enum LineColor: String, Codable, CaseIterable, Identifiable {
    case warmth, white, mint, orange, purple
    var id: String { rawValue }
    var name: String { self == .warmth ? "By temperature" : rawValue.capitalized }
}

extension Forecast {
    /// The kinds of pollen there is a figure for. DWD's forecast for today, where there is one,
    /// so that the card and its table never disagree.
    func pollenLevels(_ dwd: PollenForecast? = nil) -> [(kind: PollenKind, level: PollenLevel)] {
        if let dwd {
            let found = PollenKind.allCases.compactMap { kind in dwd.today(kind).map { (kind: kind, level: $0) } }
            if !found.isEmpty { return found }
        }
        return PollenKind.allCases.compactMap { kind in
            pollen?.amount(kind).map { (kind, PollenLevel(grains: $0, kind: kind)) }
        }
    }

    func hours(on date: Date) -> [Hour] {
        guard let day = calendar.dateInterval(of: .day, for: date) else { return [] }
        return hours.filter { $0.start >= day.start && $0.start < day.end }
    }

    /// Lowest and highest "feels like" of a day, when its hours are nearly all there.
    func feelsRange(on date: Date) -> ClosedRange<Double>? {
        let values = hours(on: date).compactMap(\.feelsLike)
        guard values.count >= 20, let low = values.min(), let high = values.max() else { return nil }
        return low...high
    }
}
