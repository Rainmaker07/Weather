import Foundation

/// What the app leaves for the widgets and for the background checks.
struct Snapshot: Codable {
    var place: Place
    var forecast: Forecast?
    var choices: SourceChoices
    var places: [Place]
    /// Where the phone was last found.
    var here: Place?

    static let key = "snapshot"

    /// Only as much as a widget shows, to keep it small.
    static func trimmed(_ forecast: Forecast, now: Date = .now) -> Forecast {
        var result = forecast
        result.hours = forecast.upcomingHours(from: now, count: 36)
        result.days = Array(forecast.upcomingDays(from: now).prefix(4))
        return result
    }

    static func load() -> Snapshot? {
        SharedStore.read(key).flatMap { try? JSONDecoder().decode(Snapshot.self, from: $0) }
    }

    func save() {
        if let data = try? JSONEncoder().encode(self) { SharedStore.write(data, Self.key) }
    }
}
