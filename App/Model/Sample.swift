#if DEBUG
import Foundation

/// Made-up weather for screenshots. Not in the TestFlight build.
struct Sample {
    var place: Place
    var forecast: Forecast
    var warnings: [WeatherWarning]
    var tides = Tides(levels: [])
    var history: [DayRecord] = []
    var climate: Climate?
    var pollenForecast = PollenForecast(region: "Geest, Schleswig-Holstein und Hamburg", rows: [
        .init(plant: "Hazel", days: [1, 1.5, 2]), .init(plant: "Alder", days: [0.5, 1, 1]),
        .init(plant: "Grass", days: [0, 0, 0]),
    ])
    var certainty: [DayCertainty] = []
    var radar = Radar(frames: [], width: 1, height: 1, left: 0, top: 0, x: 0, y: 0)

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
        // For screenshots of other weather: -sampleCode 61 -sampleNight YES
        let code = UserDefaults.standard.object(forKey: "sampleCode") == nil ? 3 : UserDefaults.standard.integer(forKey: "sampleCode")
        let isNight = UserDefaults.standard.bool(forKey: "sampleNight")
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
                                current: .init(temperature: 9, feelsLike: 5, humidity: 82, code: code, isDay: !isNight,
                                               windSpeed: 32, windDirection: 270, windGusts: 51,
                                               uv: 4, pressure: 1012, cloudCover: 62, visibility: 21_000),
                                hours: hours, days: days, airQualityIndex: 34)
        forecast.pollen = Pollen(tree: 40, grass: 2, weed: 0)
        var sample = Sample(
            place: Place(name: "Hamburg", detail: "Germany", latitude: 53.55, longitude: 9.99),
            forecast: forecast,
            warnings: [WeatherWarning(id: "1", title: "Wind gusts",
                                      text: "There is a risk of wind gusts up to 55 km/h from the west, stronger near showers and in exposed places.",
                                      instruction: nil, level: 1, onset: hour.addingTimeInterval(-3600),
                                      expires: hour.addingTimeInterval(6 * 3600)),
                       WeatherWarning(id: "2", title: "Frost", text: "Temperatures may fall below freezing.",
                                      instruction: nil, level: 1, onset: hour,
                                      expires: hour.addingTimeInterval(12 * 3600))])
        sample.tides = Tides(levels: (-24..<72).map { i in
            Tides.Level(date: hour.addingTimeInterval(Double(i) * 3600), height: 1.4 * sin(Double(i) / 12.42 * 2 * .pi))
        })
        sample.certainty = sample.forecast.days.prefix(7).enumerated().map { i, day in
            let spread = 0.6 + Double(i) * 0.6
            return DayCertainty(date: day.date, high: (day.high - spread)...(day.high + spread),
                                low: (day.low - spread)...(day.low + spread), rainChance: day.probability ?? 0)
        }
        sample.history = (-30...0).map { i in
            let high = 9 + 5 * sin(Double(i) / 5) - Double(i) / 6
            return DayRecord(date: calendar.date(byAdding: .day, value: i, to: today)!, low: high - 5, high: high)
        }
        let highs: [Double] = [4, 5, 9, 14, 18, 21, 23, 23, 19, 13, 8, 5]
        let dates = (1...12).map { String(format: "2025-%02d-15", $0) }
        sample.climate = Climate(dates: dates, highs: highs, lows: highs.map { $0 - 6 },
                                 rain: [2.2, 1.9, 1.8, 1.4, 1.8, 2.4, 2.7, 2.6, 2.1, 2.0, 2.1, 2.5],
                                 firstYear: 2016, lastYear: 2025)
        // A band of rain moving in from the west, arriving in about a quarter of an hour.
        let cell = RadarGrid.cell(latitude: 53.55, longitude: 9.99)
        let side = 201
        let frames = (-6...24).map { step in
            let edge = 100 + (step - 3) * 4
            let values = (0..<side * side).map { i -> Int16 in
                let x = i % side, y = i / side
                let depth = edge - x + Int(12 * sin(Double(y) / 17))
                guard depth >= 0, depth < 70 else { return 0 }
                return Int16(max(3, 60 - abs(depth - 30) * 2))
            }
            return Radar.Frame(date: now.addingTimeInterval(Double(step) * 300), values: values)
        }
        sample.radar = Radar(frames: frames, width: side, height: side,
                             left: Int(cell.x.rounded()) - 100, top: Int(cell.y.rounded()) - 100, x: 100, y: 100)
        return sample
    }
}
#endif
