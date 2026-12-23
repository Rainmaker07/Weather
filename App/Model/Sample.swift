#if DEBUG
import Foundation

/// Made-up weather for screenshots. Not in the TestFlight build.
struct Sample {
    var place: Place
    var forecast: Forecast
    var warnings: [WeatherWarning]

    static func hamburg(now: Date = .now) -> Sample {
        let zone = TimeZone(identifier: "Europe/Berlin")!
        var calendar = Calendar(identifier: .gregorian)
        calendar.timeZone = zone
        let hour = calendar.dateInterval(of: .hour, for: now)!.start
        let today = calendar.startOfDay(for: now)

        let hours = (-6..<240).map { i in
            let wet = (2...4).contains(i) || i == -1
            let t = Double(i)
            var hour = Forecast.Hour(start: hour.addingTimeInterval(t * 3600), temperature: 9 + 3 * sin(t / 4),
                                     code: wet ? 61 : 3, isDay: (0..<8).contains((i + 3) % 24), precipitation: wet ? 0.8 : 0,
                                     probability: wet ? 80 : 15)
            hour.feelsLike = hour.temperature - 4
            hour.humidity = 75 + 15 * sin(t / 6)
            hour.windSpeed = 25 + 10 * sin(t / 5)
            hour.windDirection = 250 + 3 * t
            hour.windGusts = 45 + 12 * sin(t / 5)
            hour.uv = max(0, 5 - abs(t - 2))
            hour.pressure = 1012 + 8 * sin(t / 20)
            hour.cloudCover = 60 + 35 * sin(t / 3)
            hour.visibility = 18_000 + 9_000 * sin(t / 4)
            return hour
        }
        let rows: [(Int, Double, Double, Int)] = [
            (61, 4, 9, 90), (61, 5, 8, 80), (3, 3, 7, 30), (2, 1, 5, 10), (0, -2, 3, 0),
            (73, -3, 1, 60), (71, -1, 2, 70), (3, 1, 4, 30), (63, 3, 7, 80), (61, 4, 8, 70),
        ]
        let days = rows.enumerated().map { i, row in
            let date = calendar.date(byAdding: .day, value: i, to: today)!
            return Forecast.Day(date: date, code: row.0, low: row.1, high: row.2, probability: row.3,
                                precipitation: Double(row.3) / 20, sunrise: date.addingTimeInterval(8.6 * 3600),
                                sunset: date.addingTimeInterval(16.05 * 3600), uvIndex: 0.6)
        }
        var forecast = Forecast(fetchedAt: now, timeZoneID: zone.identifier,
                                current: .init(temperature: 9, feelsLike: 5, humidity: 82, code: 3, isDay: true,
                                               windSpeed: 32, windDirection: 270, windGusts: 51,
                                               uv: 4, pressure: 1012, cloudCover: 62, visibility: 21_000),
                                hours: hours, days: days, airQualityIndex: 34)
        forecast.pollen = Pollen(tree: 40, grass: 2, weed: 0)
        return Sample(
            place: Place(name: "Hamburg", detail: "Germany", latitude: 53.55, longitude: 9.99),
            forecast: forecast,
            warnings: [WeatherWarning(id: "1", title: "Wind gusts",
                                      text: "There is a risk of wind gusts up to 55 km/h from the west, stronger near showers and in exposed places.",
                                      instruction: nil, level: 1, onset: hour.addingTimeInterval(-3600),
                                      expires: hour.addingTimeInterval(6 * 3600)),
                       WeatherWarning(id: "2", title: "Frost", text: "Temperatures may fall below freezing.",
                                      instruction: nil, level: 1, onset: hour,
                                      expires: hour.addingTimeInterval(12 * 3600))])
    }
}
#endif
