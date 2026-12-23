import Foundation

struct Place: Codable, Hashable {
    var name: String
    var detail: String
    var latitude: Double
    var longitude: Double
    /// True when this place follows the phone's location.
    var isCurrentLocation = false

    /// Roughly 1 km. The weather services never receive the exact position.
    var queryLatitude: Double { (latitude * 100).rounded() / 100 }
    var queryLongitude: Double { (longitude * 100).rounded() / 100 }
}

struct Forecast: Codable, Equatable {
    struct Current: Codable, Equatable {
        var temperature: Double
        var feelsLike: Double
        var humidity: Double
        var code: Int
        var isDay: Bool
        var windSpeed: Double
        /// Degrees the wind is blowing from.
        var windDirection: Double
        var windGusts: Double
        // Optional: not every source has them, and older saved forecasts lack them.
        var uv: Double?
        /// Sea level pressure in hPa.
        var pressure: Double?
        /// Percent.
        var cloudCover: Double?
        /// Metres.
        var visibility: Double?
    }

    /// The hour that starts at `start`.
    struct Hour: Codable, Equatable, Identifiable {
        var start: Date
        var temperature: Double
        var code: Int
        var isDay: Bool
        var precipitation: Double
        var probability: Int
        var feelsLike: Double?
        var humidity: Double?
        var windSpeed: Double?
        var windDirection: Double?
        var windGusts: Double?
        var uv: Double?
        var pressure: Double?
        var cloudCover: Double?
        var visibility: Double?
        var id: Date { start }
    }

    struct Day: Codable, Equatable, Identifiable {
        var date: Date
        var code: Int
        var low: Double
        var high: Double
        var probability: Int?
        var precipitation: Double?
        var sunrise: Date?
        var sunset: Date?
        var uvIndex: Double?
        var id: Date { date }
    }

    var fetchedAt: Date
    var timeZoneID: String
    var current: Current
    var hours: [Hour]
    var days: [Day]
    var airQualityIndex: Int?
    var pollen: Pollen?
    /// Where a chosen source couldn't be used. Optional so that older saved forecasts still load.
    var notes: [String]?
    var usesDWDStations: Bool?
    var usesAppleWeather: Bool?

    var timeZone: TimeZone { TimeZone(identifier: timeZoneID) ?? .current }

    func upcomingHours(from now: Date = .now, count: Int = 24) -> [Hour] {
        Array(hours.filter { $0.start.addingTimeInterval(3600) > now }.prefix(count))
    }

    /// Days from today on, so a saved forecast never shows yesterday as today.
    func upcomingDays(from now: Date = .now) -> [Day] {
        var calendar = Calendar(identifier: .gregorian)
        calendar.timeZone = timeZone
        let today = calendar.startOfDay(for: now)
        return days.filter { calendar.startOfDay(for: $0.date) >= today }
    }
}

struct WeatherWarning: Codable, Equatable, Identifiable {
    var id: String
    var title: String
    var text: String
    var instruction: String?
    /// DWD scale: 1 (weather warning) to 4 (extreme). Nil when DWD gives none.
    var level: Int?
    var onset: Date
    var expires: Date?

    func isActive(at now: Date) -> Bool { expires.map { $0 > now } ?? true }
}

/// "Could not check" is never shown as "no warnings".
enum WarningsState: Equatable {
    case loading
    case loaded([WeatherWarning])
    case outsideGermany
    case failed
}
