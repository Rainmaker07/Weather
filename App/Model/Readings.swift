import Foundation

/// Values worked out from the forecast, and the words that go with them.
enum Readings {
    /// Magnus formula. Worked out here so it always matches the temperature and humidity shown.
    static func dewPoint(temperature: Double, humidity: Double) -> Double {
        let gamma = log(max(humidity, 1) / 100) + 17.62 * temperature / (243.12 + temperature)
        return 243.12 * gamma / (17.62 - gamma)
    }

    static func feeling(actual: Double, feelsLike: Double) -> String {
        if feelsLike - actual > 1.5 { return "It feels hotter than the actual temperature." }
        if actual - feelsLike > 1.5 { return "It feels colder than the actual temperature." }
        return "It feels close to the actual temperature."
    }

    static func comfort(dewPoint: Double, humidity: Double) -> String {
        switch dewPoint {
        case ..<16: humidity < 30 ? "Dry." : "Comfortable."
        case ..<18: "Slightly humid."
        case ..<21: "Humid."
        default: "Oppressive."
        }
    }

    static func pressureChange(_ difference: Double) -> String {
        difference > 1 ? "Rising" : (difference < -1 ? "Falling" : "Steady")
    }

    static func sky(cloudCover: Double) -> String {
        switch cloudCover {
        case ..<10: "The sky is clear."
        case ..<35: "The sky is mostly clear."
        case ..<70: "The sky is partly cloudy."
        case ..<90: "The sky is mostly cloudy."
        default: "The sky is overcast."
        }
    }

    static func view(metres: Double) -> String {
        switch metres {
        case 10_000...: "Perfectly clear view."
        case 5_000...: "Good view."
        case 1_000...: "Hazy view."
        default: "Very poor visibility."
        }
    }

    static func kilometres(_ metres: Double) -> String {
        let km = metres / 1000
        return km >= 10 ? "\(Int(km.rounded())) km" : "\(km.formatted(.number.precision(.fractionLength(1)))) km"
    }

    static func millimetres(_ amount: Double) -> String {
        "\(amount.formatted(.number.precision(.fractionLength(amount == 0 ? 0 : 1)))) mm"
    }
}

/// A stretch of the day, for the "Icons" style.
struct DayPart: Identifiable {
    var name: String
    var hours: [Forecast.Hour]
    var id: Date { hours[0].start }

    var code: Int {
        let codes = hours.map(\.code)
        // Rain or snow anywhere in the stretch matters more than the usual sky.
        if let wet = codes.filter({ $0 >= 51 }).max() { return wet }
        return Dictionary(grouping: codes, by: { $0 }).max { ($0.value.count, $0.key) < ($1.value.count, $1.key) }?.key ?? 3
    }
    var isDay: Bool { hours.filter(\.isDay).count * 2 >= hours.count }
    var precipitation: Double { hours.map(\.precipitation).reduce(0, +) }
    var probability: Int { hours.map(\.probability).max() ?? 0 }

    func average(_ value: (Forecast.Hour) -> Double?) -> Double? {
        let found = hours.compactMap(value)
        return found.isEmpty ? nil : found.reduce(0, +) / Double(found.count)
    }

    func highest(_ value: (Forecast.Hour) -> Double?) -> Double? { hours.compactMap(value).max() }

    /// The average direction, going the short way round the compass.
    var windDirection: Double? {
        let angles = hours.compactMap(\.windDirection).map { $0 * .pi / 180 }
        guard !angles.isEmpty else { return nil }
        let degrees = atan2(angles.map(sin).reduce(0, +), angles.map(cos).reduce(0, +)) * 180 / .pi
        return (degrees + 360).truncatingRemainder(dividingBy: 360)
    }
}

extension Forecast {
    /// The current stretch of the day and the ones after it.
    func dayParts(from now: Date = .now, count: Int = 3) -> [DayPart] {
        var calendar = Calendar(identifier: .gregorian)
        calendar.timeZone = timeZone
        var parts: [DayPart] = []
        for hour in upcomingHours(from: now, count: 48) {
            let clock = calendar.component(.hour, from: hour.start)
            let name = ["Overnight", "Morning", "Afternoon", "Evening"][clock / 6]
            if parts.last?.name == name {
                parts[parts.count - 1].hours.append(hour)
            } else {
                if parts.count == count { break }
                parts.append(DayPart(name: name, hours: [hour]))
            }
        }
        return parts
    }

    /// The hour that holds `now`, or the next one.
    func hour(at now: Date = .now) -> Hour? { upcomingHours(from: now, count: 1).first }

    func hour(hoursAgo count: Int, from now: Date = .now) -> Hour? {
        guard let current = hour(at: now) else { return nil }
        let start = current.start.addingTimeInterval(Double(-count) * 3600)
        return hours.first { $0.start == start }
    }

    /// Rain and melted snow that fell in the last full hour.
    func rainLastHour(from now: Date = .now) -> Double? { hour(hoursAgo: 1, from: now)?.precipitation }

    func rainNextDay(from now: Date = .now) -> Double {
        upcomingHours(from: now).map(\.precipitation).reduce(0, +)
    }

    func pressureDifference(from now: Date = .now) -> Double? {
        guard let pressure = current.pressure, let earlier = hour(hoursAgo: 3, from: now)?.pressure else { return nil }
        return pressure - earlier
    }

    var dewPoint: Double { Readings.dewPoint(temperature: current.temperature, humidity: current.humidity) }

    /// The end of the last hour today that needs sun protection (UV 3 or more).
    func sunProtectionEnds(from now: Date = .now) -> Date? {
        var calendar = Calendar(identifier: .gregorian)
        calendar.timeZone = timeZone
        return upcomingHours(from: now)
            .last { calendar.isDate($0.start, inSameDayAs: now) && ($0.uv ?? 0).rounded() >= 3 }?
            .start.addingTimeInterval(3600)
    }
}

/// One entry in the data points card.
enum DataPoint: String, Codable, CaseIterable, Identifiable {
    case actual, feelsLike, high, low, dewPoint
    case rainChance, rainLastHour, rainNextDay
    case wind, gusts, windDirection
    case cloudCover, visibility, pressure, humidity, uv, airQuality
    case sunrise, sunset, daylight

    var id: String { rawValue }

    static let standard: [DataPoint] = [.humidity, .airQuality, .uv, .dewPoint, .sunrise, .sunset]

    var title: String {
        switch self {
        case .actual: "Temperature"
        case .feelsLike: "Feels like"
        case .high: "Today’s high"
        case .low: "Today’s low"
        case .dewPoint: "Dew point"
        case .rainChance: "Rain chance"
        case .rainLastHour: "Rain in last hour"
        case .rainNextDay: "Rain next 24 h"
        case .wind: "Wind"
        case .gusts: "Gusts"
        case .windDirection: "Wind direction"
        case .cloudCover: "Cloud cover"
        case .visibility: "Visibility"
        case .pressure: "Pressure"
        case .humidity: "Humidity"
        case .uv: "UV index"
        case .airQuality: "Air quality"
        case .sunrise: "Sunrise"
        case .sunset: "Sunset"
        case .daylight: "Daylight"
        }
    }

    /// "–" when there is no value.
    func value(_ forecast: Forecast, now: Date = .now) -> String {
        let c = forecast.current
        let today = forecast.upcomingDays(from: now).first
        let found: String? = switch self {
        case .actual: c.temperature.degrees
        case .feelsLike: c.feelsLike.degrees
        case .high: today?.high.degrees
        case .low: today?.low.degrees
        case .dewPoint: forecast.dewPoint.degrees
        case .rainChance: forecast.hour(at: now).map { "\($0.probability)%" }
        case .rainLastHour: forecast.rainLastHour(from: now).map(Readings.millimetres)
        case .rainNextDay: Readings.millimetres(forecast.rainNextDay(from: now))
        case .wind: "\(Int(c.windSpeed.rounded())) km/h \(Conditions.compass(c.windDirection))"
        case .gusts: "\(Int(c.windGusts.rounded())) km/h"
        case .windDirection: "\(Int(c.windDirection.rounded()))° \(Conditions.compass(c.windDirection))"
        case .cloudCover: c.cloudCover.map { "\(Int($0.rounded()))%" }
        case .visibility: c.visibility.map(Readings.kilometres)
        case .pressure: c.pressure.map { "\(Int($0.rounded())) hPa" }
        case .humidity: "\(Int(c.humidity.rounded()))%"
        case .uv: c.uv.map { "\(Int($0.rounded())) \(Conditions.uv($0))" }
        case .airQuality: forecast.airQualityIndex.map { "\($0) \(Conditions.airQuality($0))" }
        case .sunrise: today?.sunrise.map(forecast.clock)
        case .sunset: today?.sunset.map(forecast.clock)
        case .daylight: today.flatMap { day in
            guard let rise = day.sunrise, let set = day.sunset else { return nil }
            let minutes = Int(set.timeIntervalSince(rise) / 60)
            return "\(minutes / 60) h \(minutes % 60) min"
        }
        }
        return found ?? "–"
    }
}
