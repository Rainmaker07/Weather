import Foundation

extension OpenMeteo {
    /// One weather model's values, to mix into the automatic forecast.
    static func data(model: String, for place: Place) async throws -> SourceData {
        let data = try await HTTP.get("https://api.open-meteo.com/v1/forecast", [
            "latitude": String(place.queryLatitude), "longitude": String(place.queryLongitude), "models": model,
            "current": "temperature_2m,apparent_temperature,relative_humidity_2m,weather_code,wind_speed_10m,wind_direction_10m,wind_gusts_10m,pressure_msl,cloud_cover,visibility",
            "hourly": "temperature_2m,weather_code,precipitation,precipitation_probability,apparent_temperature,relative_humidity_2m,wind_speed_10m,wind_direction_10m,wind_gusts_10m,pressure_msl,cloud_cover,visibility",
            "daily": "weather_code,temperature_2m_min,temperature_2m_max,precipitation_probability_max,precipitation_sum",
            "timezone": "auto", "timeformat": "unixtime", "forecast_days": "10",
        ])
        return try decodeSource(data)
    }

    static func decodeSource(_ data: Data) throws -> SourceData {
        // Models differ in what they provide, so everything is optional.
        struct Response: Decodable {
            struct Current: Decodable {
                var temperature_2m, apparent_temperature, relative_humidity_2m: Double?
                var weather_code: Int?
                var wind_speed_10m, wind_direction_10m, wind_gusts_10m: Double?
                var pressure_msl, cloud_cover, visibility: Double?
            }
            struct Hourly: Decodable {
                var time: [Double]
                var temperature_2m, precipitation: [Double?]?
                var weather_code, precipitation_probability: [Int?]?
                var apparent_temperature, relative_humidity_2m, wind_speed_10m, wind_direction_10m: [Double?]?
                var wind_gusts_10m, pressure_msl, cloud_cover, visibility: [Double?]?
            }
            struct Daily: Decodable {
                var time: [Double]
                var weather_code, precipitation_probability_max: [Int?]?
                var temperature_2m_min, temperature_2m_max, precipitation_sum: [Double?]?
            }
            var current: Current
            var hourly: Hourly
            var daily: Daily
        }
        let raw = try JSONDecoder().decode(Response.self, from: data)
        func at<T>(_ list: [T?]?, _ i: Int) -> T? {
            guard let list, list.indices.contains(i) else { return nil }
            return list[i]
        }

        var result = SourceData()
        let c = raw.current
        result.current = .init(temperature: c.temperature_2m, feelsLike: c.apparent_temperature,
                               humidity: c.relative_humidity_2m, code: c.weather_code, windSpeed: c.wind_speed_10m,
                               windDirection: c.wind_direction_10m, windGusts: c.wind_gusts_10m,
                               pressure: c.pressure_msl, cloudCover: c.cloud_cover, visibility: c.visibility)
        let h = raw.hourly
        for i in h.time.indices {
            // As in the main forecast, precipitation at index i + 1 falls in the hour starting at i.
            result.hours[Date(timeIntervalSince1970: h.time[i])] = .init(
                temperature: at(h.temperature_2m, i), code: at(h.weather_code, i),
                precipitation: at(h.precipitation, i + 1), probability: at(h.precipitation_probability, i + 1))
            let time = Date(timeIntervalSince1970: h.time[i])
            result.hours[time]?.feelsLike = at(h.apparent_temperature, i)
            result.hours[time]?.humidity = at(h.relative_humidity_2m, i)
            result.hours[time]?.windSpeed = at(h.wind_speed_10m, i)
            result.hours[time]?.windDirection = at(h.wind_direction_10m, i)
            result.hours[time]?.windGusts = at(h.wind_gusts_10m, i)
            result.hours[time]?.pressure = at(h.pressure_msl, i)
            result.hours[time]?.cloudCover = at(h.cloud_cover, i)
            result.hours[time]?.visibility = at(h.visibility, i)
        }
        let d = raw.daily
        for i in d.time.indices {
            result.days[Date(timeIntervalSince1970: d.time[i])] = .init(
                code: at(d.weather_code, i), low: at(d.temperature_2m_min, i), high: at(d.temperature_2m_max, i),
                precipitation: at(d.precipitation_sum, i), probability: at(d.precipitation_probability_max, i))
        }
        return result
    }
}

extension BrightSky {
    private struct Record: Decodable {
        var timestamp: String
        var temperature, relative_humidity, cloud_cover, pressure_msl, visibility: Double?
        var wind_speed, wind_direction, wind_gust_speed: Double?
        var wind_speed_10, wind_direction_10, wind_gust_speed_10: Double?
        var precipitation, precipitation_60: Double?
        var precipitation_probability: Double?
        var icon: String?
    }

    /// DWD station readings and forecasts. Only covers Germany and its surroundings.
    static func data(for place: Place, timeZone: TimeZone) async throws -> SourceData {
        var calendar = Calendar(identifier: .gregorian)
        calendar.timeZone = timeZone
        let day = DateFormatter()
        day.locale = Locale(identifier: "en_US_POSIX")
        day.timeZone = timeZone
        day.dateFormat = "yyyy-MM-dd"
        let query = ["lat": String(place.queryLatitude), "lon": String(place.queryLongitude), "tz": timeZone.identifier]
        let range = query.merging([
            "date": day.string(from: .now),
            "last_date": day.string(from: calendar.date(byAdding: .day, value: 10, to: .now)!),
        ]) { a, _ in a }

        async let current = HTTP.get("https://api.brightsky.dev/current_weather", query)
        async let hourly = HTTP.get("https://api.brightsky.dev/weather", range)
        return try decodeSource(current: try await current, hourly: try await hourly, calendar: calendar)
    }

    static func decodeSource(current: Data, hourly: Data, calendar: Calendar) throws -> SourceData {
        struct Current: Decodable { var weather: Record }
        struct Hourly: Decodable { var weather: [Record] }
        let now = try JSONDecoder().decode(Current.self, from: current).weather
        let records = try JSONDecoder().decode(Hourly.self, from: hourly).weather
        let iso = ISO8601DateFormatter()
        var byTime: [Date: Record] = [:]
        for record in records {
            if let time = iso.date(from: record.timestamp) { byTime[time] = record }
        }

        var result = SourceData()
        result.current = .init(temperature: now.temperature, humidity: now.relative_humidity,
                               code: code(now.icon, rain: now.precipitation_60, cloud: now.cloud_cover),
                               windSpeed: now.wind_speed_10, windDirection: now.wind_direction_10,
                               windGusts: now.wind_gust_speed_10, pressure: now.pressure_msl,
                               cloudCover: now.cloud_cover, visibility: now.visibility)
        for (time, record) in byTime {
            // Precipitation at a timestamp covers the hour before it.
            let next = byTime[time.addingTimeInterval(3600)]
            result.hours[time] = .init(
                temperature: record.temperature,
                code: code(record.icon, rain: next?.precipitation, cloud: record.cloud_cover),
                precipitation: next?.precipitation,
                probability: next?.precipitation_probability.map { Int($0.rounded()) })
            result.hours[time]?.humidity = record.relative_humidity
            result.hours[time]?.windSpeed = record.wind_speed
            result.hours[time]?.windDirection = record.wind_direction
            result.hours[time]?.windGusts = record.wind_gust_speed
            result.hours[time]?.pressure = record.pressure_msl
            result.hours[time]?.cloudCover = record.cloud_cover
            result.hours[time]?.visibility = record.visibility
        }

        // Bright Sky has no daily values, so they are built from the hours.
        for (date, times) in Dictionary(grouping: result.hours.keys, by: { calendar.startOfDay(for: $0) }) {
            let hours = times.compactMap { result.hours[$0] }
            let temperatures = hours.compactMap(\.temperature)
            guard temperatures.count >= 20 else { continue }  // A part day would give a wrong high or low.
            let codes = hours.compactMap(\.code)
            let wet = codes.filter { $0 >= 51 }
            let usual = Dictionary(grouping: codes, by: { $0 }).max { ($0.value.count, $0.key) < ($1.value.count, $1.key) }?.key
            let rain = hours.compactMap(\.precipitation)
            result.days[date] = .init(
                code: wet.max() ?? usual, low: temperatures.min(), high: temperatures.max(),
                precipitation: rain.isEmpty ? nil : rain.reduce(0, +),
                probability: hours.compactMap(\.probability).max())
        }
        return result
    }

    /// Bright Sky's icon names as WMO codes.
    private static func code(_ icon: String?, rain: Double?, cloud: Double?) -> Int? {
        let amount = rain ?? 0
        switch icon {
        case "clear-day", "clear-night": return 0
        case "partly-cloudy-day", "partly-cloudy-night": return 2
        case "cloudy": return 3
        case "fog": return 45
        case "wind": return cloud.map { $0 > 75 ? 3 : ($0 > 25 ? 2 : 0) }
        case "rain": return amount >= 7.6 ? 65 : (amount >= 2.5 ? 63 : 61)
        case "sleet": return 66
        case "snow": return amount >= 2.5 ? 73 : 71
        case "hail": return 96
        case "thunderstorm": return 95
        default: return nil
        }
    }
}
