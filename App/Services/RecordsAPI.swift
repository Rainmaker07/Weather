import Foundation

// MARK: - Open-Meteo: sea level, past days, long-term records

extension OpenMeteo {
    /// Nil when there is no sea close by.
    static func tides(for place: Place) async throws -> Tides? {
        do {
            let data = try await HTTP.get("https://marine-api.open-meteo.com/v1/marine", [
                "latitude": String(place.queryLatitude), "longitude": String(place.queryLongitude),
                "hourly": "sea_level_height_msl", "timeformat": "unixtime", "past_days": "1", "forecast_days": "3",
            ])
            return try decodeTides(data, near: place)
        } catch APIError.badStatus(400) {
            return nil  // The service's answer where its model has no sea.
        }
    }

    static func decodeTides(_ data: Data, near place: Place) throws -> Tides? {
        struct Response: Decodable {
            struct Hourly: Decodable {
                var time: [Double]
                var sea_level_height_msl: [Double?]
            }
            var latitude, longitude: Double
            var hourly: Hourly
        }
        let response = try JSONDecoder().decode(Response.self, from: data)
        // The service answers for the nearest patch of sea, however far away that is.
        let north = (response.latitude - place.latitude) * 111
        let east = (response.longitude - place.longitude) * 111 * cos(place.latitude * .pi / 180)
        guard (north * north + east * east).squareRoot() < 25 else { return nil }
        let levels = zip(response.hourly.time, response.hourly.sea_level_height_msl).compactMap { time, height in
            height.map { Tides.Level(date: Date(timeIntervalSince1970: time), height: $0) }
        }
        return levels.count > 24 ? Tides(levels: levels) : nil
    }

    /// The last 30 days and today.
    static func history(for place: Place) async throws -> [DayRecord] {
        let data = try await HTTP.get("https://api.open-meteo.com/v1/forecast", [
            "latitude": String(place.queryLatitude), "longitude": String(place.queryLongitude),
            "daily": "temperature_2m_max,temperature_2m_min", "timezone": "auto", "timeformat": "unixtime",
            "past_days": "30", "forecast_days": "1",
        ])
        struct Response: Decodable {
            struct Daily: Decodable {
                var time: [Double]
                var temperature_2m_max, temperature_2m_min: [Double?]
            }
            var daily: Daily
        }
        let daily = try JSONDecoder().decode(Response.self, from: data).daily
        let count = min(daily.time.count, daily.temperature_2m_max.count, daily.temperature_2m_min.count)
        let days = (0..<count).compactMap { i -> DayRecord? in
            guard let high = daily.temperature_2m_max[i], let low = daily.temperature_2m_min[i] else { return nil }
            return DayRecord(date: Date(timeIntervalSince1970: daily.time[i]), low: low, high: high)
        }
        guard days.count > 1 else { throw APIError.badData }
        return days
    }

    static func climate(for place: Place, firstYear: Int, lastYear: Int) async throws -> Climate {
        let data = try await HTTP.get("https://archive-api.open-meteo.com/v1/archive", [
            "latitude": String(place.queryLatitude), "longitude": String(place.queryLongitude),
            "daily": "temperature_2m_max,temperature_2m_min,precipitation_sum", "timezone": "auto",
            "start_date": "\(firstYear)-01-01", "end_date": "\(lastYear)-12-31",
        ])
        struct Response: Decodable {
            struct Daily: Decodable {
                var time: [String]
                var temperature_2m_max, temperature_2m_min, precipitation_sum: [Double?]
            }
            var daily: Daily
        }
        let d = try JSONDecoder().decode(Response.self, from: data).daily
        guard let climate = Climate(dates: d.time, highs: d.temperature_2m_max, lows: d.temperature_2m_min,
                                    rain: d.precipitation_sum, firstYear: firstYear, lastYear: lastYear)
        else { throw APIError.badData }
        return climate
    }
}
