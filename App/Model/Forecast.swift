import Foundation
import os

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

    /// Whether the weather services would get the same question for both.
    func isSameSpot(as other: Place) -> Bool {
        queryLatitude == other.queryLatitude && queryLongitude == other.queryLongitude
    }

    /// Close enough that what is on screen still roughly holds while newer values load.
    func isNear(_ other: Place) -> Bool { kilometres(to: other.latitude, other.longitude) < 5 }

    /// Good for short distances.
    func kilometres(to latitude: Double, _ longitude: Double) -> Double {
        let north = (latitude - self.latitude) * 111
        let east = (longitude - self.longitude) * 111 * cos(self.latitude * .pi / 180)
        return (north * north + east * east).squareRoot()
    }
}

/// Calendars are slow to make and the cards ask for them all the time, so each time zone's is kept.
enum Calendars {
    private static let made = OSAllocatedUnfairLock(initialState: [String: Calendar]())

    static func inZone(_ identifier: String) -> Calendar {
        made.withLock { made in
            if let calendar = made[identifier] { return calendar }
            var calendar = Calendar(identifier: .gregorian)
            calendar.timeZone = TimeZone(identifier: identifier) ?? .current
            made[identifier] = calendar
            return calendar
        }
    }
}

/// Answers that take a while to work out and are asked for on every redraw.
enum Memo {
    private static let made = OSAllocatedUnfairLock(initialState: [String: any Sendable]())

    static func value<T: Sendable>(_ key: String, _ make: () -> T) -> T {
        if let stored = made.withLock({ $0[key] }), let found = stored as? T { return found }
        let fresh = make()
        made.withLock {
            if $0.count > 100 { $0 = [:] }
            $0[key] = fresh
        }
        return fresh
    }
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
    /// When the two above were fetched. Nil in older saved forecasts.
    var airFetchedAt: Date?
    /// Where a chosen source couldn't be used. Optional so that older saved forecasts still load.
    var notes: [String]?
    var usesDWDStations: Bool?
    var usesAppleWeather: Bool?

    var calendar: Calendar { Calendars.inZone(timeZoneID) }
    var timeZone: TimeZone { calendar.timeZone }

    func upcomingHours(from now: Date = .now, count: Int = 24) -> [Hour] {
        Array(hours.lazy.filter { $0.start.addingTimeInterval(3600) > now }.prefix(count))
    }

    /// Fetched within ten minutes and within the current hour, so "Now" is right.
    func isRecent(at now: Date = .now) -> Bool {
        let hour = calendar.dateInterval(of: .hour, for: now)?.start ?? now
        return fetchedAt >= hour && now.timeIntervalSince(fetchedAt) < 600
    }

    /// Once the last reading is over an hour old, the forecast for this hour is a better guess at the weather now.
    func broughtUpToDate(at now: Date = .now) -> Forecast {
        guard now.timeIntervalSince(fetchedAt) > 3600, let hour = hour(at: now), hour.start <= now else { return self }
        var result = self
        let c = current
        result.current = Current(
            temperature: hour.temperature, feelsLike: hour.feelsLike ?? hour.temperature, humidity: hour.humidity ?? c.humidity,
            code: hour.code, isDay: hour.isDay, windSpeed: hour.windSpeed ?? c.windSpeed,
            windDirection: hour.windDirection ?? c.windDirection, windGusts: hour.windGusts ?? c.windGusts,
            uv: hour.uv, pressure: hour.pressure, cloudCover: hour.cloudCover, visibility: hour.visibility)
        return result
    }

    /// Takes over the air quality and pollen of an earlier forecast, unless they are too old to mean anything.
    mutating func keepAir(from earlier: Forecast?, at now: Date = .now) {
        guard let earlier, let time = earlier.airFetchedAt, now.timeIntervalSince(time) < 3 * 3600 else { return }
        airQualityIndex = earlier.airQualityIndex
        pollen = earlier.pollen
        airFetchedAt = time
    }

    /// Days from today on, so a saved forecast never shows yesterday as today.
    func upcomingDays(from now: Date = .now) -> [Day] {
        let today = calendar.startOfDay(for: now)
        return days.filter { $0.date >= today }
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

    /// The warnings in force or still to come.
    func active(at now: Date) -> [WeatherWarning] {
        guard case .loaded(let all) = self else { return [] }
        return all.filter { $0.isActive(at: now) }
    }

    func hasActive(at now: Date) -> Bool { !active(at: now).isEmpty }
}
