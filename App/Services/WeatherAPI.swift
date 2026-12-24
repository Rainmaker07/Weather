import Foundation

enum APIError: Error { case badStatus(Int), badData }

enum HTTP {
    static let session: URLSession = {
        let config = URLSessionConfiguration.default
        config.requestCachePolicy = .reloadIgnoringLocalCacheData
        return URLSession(configuration: config)
    }()

    static func get(_ base: String, _ query: [String: String], timeout: TimeInterval = 12) async throws -> Data {
        var parts = URLComponents(string: base)!
        parts.queryItems = query.sorted { $0.key < $1.key }.map { URLQueryItem(name: $0.key, value: $0.value) }
        let request = URLRequest(url: parts.url!, cachePolicy: .reloadIgnoringLocalCacheData, timeoutInterval: timeout)
        do {
            return try await load(request)
        } catch where isPassing(error) {
            try await Task.sleep(for: .milliseconds(400))
            return try await load(request)
        }
    }

    private static func load(_ request: URLRequest) async throws -> Data {
        let (data, response) = try await session.data(for: request)
        let status = (response as? HTTPURLResponse)?.statusCode ?? 0
        guard status == 200 else { throw APIError.badStatus(status) }
        return data
    }

    /// Hiccups that are often over a moment later.
    private static func isPassing(_ error: Error) -> Bool {
        switch error {
        case let error as URLError: error.code == .timedOut || error.code == .networkConnectionLost
        case APIError.badStatus(502...504): true
        default: false
        }
    }
}

// MARK: - Open-Meteo: forecast, air quality, place search

enum OpenMeteo {
    static func forecast(for place: Place) async throws -> Forecast {
        let data = try await HTTP.get("https://api.open-meteo.com/v1/forecast", [
            "latitude": String(place.queryLatitude), "longitude": String(place.queryLongitude),
            "current": "temperature_2m,apparent_temperature,relative_humidity_2m,weather_code,is_day,wind_speed_10m,wind_direction_10m,wind_gusts_10m,uv_index,pressure_msl,cloud_cover,visibility",
            "hourly": "temperature_2m,weather_code,is_day,precipitation,precipitation_probability,apparent_temperature,relative_humidity_2m,wind_speed_10m,wind_direction_10m,wind_gusts_10m,uv_index,pressure_msl,cloud_cover,visibility",
            "daily": "weather_code,temperature_2m_min,temperature_2m_max,precipitation_probability_max,precipitation_sum,sunrise,sunset,uv_index_max",
            "timezone": "auto", "timeformat": "unixtime", "forecast_days": "10",
            "past_days": "1",  // For "last hour" and the pressure change just after midnight.
        ])
        return try decodeForecast(data, now: .now)
    }

    /// European Air Quality Index and pollen right now.
    static func air(for place: Place) async throws -> (index: Int?, pollen: Pollen?) {
        let data = try await HTTP.get("https://air-quality-api.open-meteo.com/v1/air-quality", [
            "latitude": String(place.queryLatitude), "longitude": String(place.queryLongitude),
            "current": "european_aqi,alder_pollen,birch_pollen,olive_pollen,grass_pollen,mugwort_pollen,ragweed_pollen",
        ])
        return try decodeAir(data)
    }

    static func decodeAir(_ data: Data) throws -> (index: Int?, pollen: Pollen?) {
        struct Response: Decodable {
            struct Current: Decodable {
                var european_aqi: Double?
                var alder_pollen, birch_pollen, olive_pollen, grass_pollen, mugwort_pollen, ragweed_pollen: Double?
            }
            var current: Current
        }
        let c = try JSONDecoder().decode(Response.self, from: data).current
        // The plant with the most pollen stands for its group.
        let pollen = Pollen(tree: [c.alder_pollen, c.birch_pollen, c.olive_pollen].compactMap { $0 }.max(),
                            grass: c.grass_pollen,
                            weed: [c.mugwort_pollen, c.ragweed_pollen].compactMap { $0 }.max())
        return (c.european_aqi.map { Int($0.rounded()) }, pollen == Pollen() ? nil : pollen)
    }

    static func search(_ text: String) async throws -> [Place] {
        struct Response: Decodable {
            struct Result: Decodable {
                var name: String
                var latitude: Double
                var longitude: Double
                var admin1: String?
                var country: String?
            }
            var results: [Result]?
        }
        let data = try await HTTP.get("https://geocoding-api.open-meteo.com/v1/search", [
            "name": text, "count": "10", "language": "en",
        ])
        return (try JSONDecoder().decode(Response.self, from: data).results ?? []).map {
            Place(name: $0.name, detail: [$0.admin1, $0.country].compactMap { $0 }.joined(separator: ", "),
                  latitude: $0.latitude, longitude: $0.longitude)
        }
    }

    /// The start of a day the service names. It counts in today's offset from UTC, so after the clocks
    /// change its midnights are an hour out: noon is safely within the right day.
    static func midnight(_ time: Double, _ calendar: Calendar) -> Date {
        calendar.startOfDay(for: Date(timeIntervalSince1970: time + 12 * 3600))
    }

    static func decodeForecast(_ data: Data, now: Date) throws -> Forecast {
        let raw = try JSONDecoder().decode(RawForecast.self, from: data)
        let h = raw.hourly, d = raw.daily, c = raw.current
        guard h.temperature_2m.count == h.time.count, h.weather_code.count == h.time.count,
              h.is_day.count == h.time.count, h.precipitation.count == h.time.count,
              h.precipitation_probability.count == h.time.count,
              d.weather_code.count == d.time.count, d.temperature_2m_min.count == d.time.count,
              d.temperature_2m_max.count == d.time.count else { throw APIError.badData }

        // Open-Meteo's precipitation at 15:00 covers 14:00 to 15:00, so the hour
        // that starts at index i takes its rain from index i + 1.
        let hours = h.time.indices.dropLast().compactMap { i -> Forecast.Hour? in
            guard let temperature = h.temperature_2m[i], let code = h.weather_code[i] else { return nil }
            return .init(start: Date(timeIntervalSince1970: h.time[i]), temperature: temperature, code: code,
                         isDay: h.is_day[i] != 0, precipitation: h.precipitation[i + 1] ?? 0,
                         probability: h.precipitation_probability[i + 1] ?? 0,
                         feelsLike: h.apparent_temperature?.at(i), humidity: h.relative_humidity_2m?.at(i),
                         windSpeed: h.wind_speed_10m?.at(i), windDirection: h.wind_direction_10m?.at(i),
                         windGusts: h.wind_gusts_10m?.at(i), uv: h.uv_index?.at(i), pressure: h.pressure_msl?.at(i),
                         cloudCover: h.cloud_cover?.at(i), visibility: h.visibility?.at(i))
        }
        let calendar = Calendars.inZone(raw.timezone)
        let days = d.time.indices.compactMap { i -> Forecast.Day? in
            guard let code = d.weather_code[i], let low = d.temperature_2m_min[i],
                  let high = d.temperature_2m_max[i] else { return nil }
            func date(_ list: [Double?]) -> Date? {
                guard list.indices.contains(i), let value = list[i], value > 0 else { return nil }
                return Date(timeIntervalSince1970: value)
            }
            return .init(date: midnight(d.time[i], calendar), code: code, low: low, high: high,
                         probability: d.precipitation_probability_max.at(i), precipitation: d.precipitation_sum.at(i),
                         sunrise: date(d.sunrise), sunset: date(d.sunset), uvIndex: d.uv_index_max.at(i))
        }
        guard !hours.isEmpty, !days.isEmpty else { throw APIError.badData }
        return Forecast(
            fetchedAt: now, timeZoneID: raw.timezone,
            current: .init(temperature: c.temperature_2m, feelsLike: c.apparent_temperature,
                           humidity: c.relative_humidity_2m, code: c.weather_code, isDay: c.is_day != 0,
                           windSpeed: c.wind_speed_10m, windDirection: c.wind_direction_10m,
                           windGusts: c.wind_gusts_10m, uv: c.uv_index, pressure: c.pressure_msl,
                           cloudCover: c.cloud_cover, visibility: c.visibility),
            hours: hours, days: days, airQualityIndex: nil)
    }

    // Names match the JSON.
    private struct RawForecast: Decodable {
        struct Current: Decodable {
            var temperature_2m, apparent_temperature, relative_humidity_2m: Double
            var weather_code, is_day: Int
            var wind_speed_10m, wind_direction_10m, wind_gusts_10m: Double
            var uv_index, pressure_msl, cloud_cover, visibility: Double?
        }
        struct Hourly: Decodable {
            var time: [Double]
            var temperature_2m: [Double?]
            var weather_code, is_day: [Int?]
            var precipitation: [Double?]
            var precipitation_probability: [Int?]
            var apparent_temperature, relative_humidity_2m, wind_speed_10m, wind_direction_10m, wind_gusts_10m: [Double?]?
            var uv_index, pressure_msl, cloud_cover, visibility: [Double?]?
        }
        struct Daily: Decodable {
            var time: [Double]
            var weather_code: [Int?]
            var temperature_2m_min, temperature_2m_max: [Double?]
            var precipitation_probability_max: [Int?]
            var precipitation_sum, sunrise, sunset, uv_index_max: [Double?]
        }
        var timezone: String
        var current: Current
        var hourly: Hourly
        var daily: Daily
    }
}

private extension Array {
    func at<T>(_ i: Int) -> T? where Element == T? { indices.contains(i) ? self[i] : nil }
}

// MARK: - Bright Sky: official DWD warnings

enum BrightSky {
    static func warnings(for place: Place) async throws -> WarningsState {
        do {
            let data = try await HTTP.get("https://api.brightsky.dev/alerts", [
                "lat": String(place.queryLatitude), "lon": String(place.queryLongitude),
            ])
            return .loaded(try decodeWarnings(data))
        } catch APIError.badStatus(404) {
            return .outsideGermany
        }
    }

    static func decodeWarnings(_ data: Data) throws -> [WeatherWarning] {
        struct Response: Decodable {
            struct Alert: Decodable {
                var alert_id, status, onset: String
                var expires, severity, event_en, event_de, headline_en, description_en, description_de: String?
                var instruction_en, response_type: String?
            }
            var alerts: [Alert]
        }
        return try JSONDecoder().decode(Response.self, from: data).alerts
            .filter { $0.status == "actual" && $0.response_type != "allclear" }
            .map { alert in
                guard let onset = parse(alert.onset) else { throw APIError.badData }
                let title = alert.event_en ?? alert.headline_en ?? alert.event_de ?? "Weather warning"
                return WeatherWarning(
                    id: alert.alert_id, title: title.prefix(1).uppercased() + title.dropFirst(),
                    text: alert.description_en ?? alert.description_de ?? "",
                    instruction: alert.instruction_en,
                    level: ["minor": 1, "moderate": 2, "severe": 3, "extreme": 4][alert.severity ?? ""],
                    onset: onset, expires: alert.expires.flatMap(parse))
            }
            .sorted { ($1.level ?? 0, $0.onset) < ($0.level ?? 0, $1.onset) }
    }

    private static func parse(_ text: String) -> Date? {
        let formatter = ISO8601DateFormatter()
        if let date = formatter.date(from: text) { return date }
        formatter.formatOptions.insert(.withFractionalSeconds)
        return formatter.date(from: text)
    }
}
