import CoreLocation
import WeatherKit

/// Apple Weather through WeatherKit. Needs the WeatherKit entitlement, so it only works in a signed build.
enum AppleWeather {
    static func data(for place: Place, timeZone: TimeZone) async throws -> SourceData {
        var calendar = Calendar(identifier: .gregorian)
        calendar.timeZone = timeZone
        let start = calendar.startOfDay(for: .now)
        let end = calendar.date(byAdding: .day, value: 10, to: start)!
        let location = CLLocation(latitude: place.queryLatitude, longitude: place.queryLongitude)
        let (current, hourly, daily) = try await WeatherService.shared.weather(
            for: location, including: .current,
            .hourly(startDate: start, endDate: end), .daily(startDate: start, endDate: end))

        func celsius(_ value: Measurement<UnitTemperature>) -> Double { value.converted(to: .celsius).value }
        func kmh(_ value: Measurement<UnitSpeed>) -> Double { value.converted(to: .kilometersPerHour).value }
        func percent(_ value: Double) -> Int { Int((value * 100).rounded()) }

        var result = SourceData()
        result.current = .init(
            temperature: celsius(current.temperature), feelsLike: celsius(current.apparentTemperature),
            humidity: current.humidity * 100, code: code(current.condition, cloudCover: current.cloudCover), windSpeed: kmh(current.wind.speed),
            windDirection: current.wind.direction.converted(to: .degrees).value,
            windGusts: current.wind.gust.map(kmh),
            pressure: current.pressure.converted(to: .hectopascals).value, cloudCover: current.cloudCover * 100,
            visibility: current.visibility.converted(to: .meters).value)
        for hour in hourly {
            result.hours[hour.date] = .init(
                temperature: celsius(hour.temperature), code: code(hour.condition, cloudCover: hour.cloudCover),
                precipitation: hour.precipitationAmount.converted(to: .millimeters).value,
                probability: percent(hour.precipitationChance))
            result.hours[hour.date]?.feelsLike = celsius(hour.apparentTemperature)
            result.hours[hour.date]?.humidity = hour.humidity * 100
            result.hours[hour.date]?.windSpeed = kmh(hour.wind.speed)
            result.hours[hour.date]?.windDirection = hour.wind.direction.converted(to: .degrees).value
            result.hours[hour.date]?.windGusts = hour.wind.gust.map(kmh)
            result.hours[hour.date]?.pressure = hour.pressure.converted(to: .hectopascals).value
            result.hours[hour.date]?.cloudCover = hour.cloudCover * 100
            result.hours[hour.date]?.visibility = hour.visibility.converted(to: .meters).value
        }
        for day in daily {
            let date = calendar.startOfDay(for: day.date)
            let amounts = result.hours.filter { calendar.startOfDay(for: $0.key) == date }.compactMap(\.value.precipitation)
            // A day has no cloud cover of its own here, so take the average of its hours.
            let clouds = result.hours.filter { calendar.startOfDay(for: $0.key) == date }.compactMap(\.value.cloudCover)
            let cover = clouds.isEmpty ? nil : clouds.reduce(0, +) / Double(clouds.count) / 100
            result.days[date] = .init(
                code: code(day.condition, cloudCover: cover), low: celsius(day.lowTemperature), high: celsius(day.highTemperature),
                precipitation: amounts.isEmpty ? nil : amounts.reduce(0, +),
                probability: percent(day.precipitationChance))
        }
        return result
    }

    /// Apple's conditions as WMO codes. Nil for those with no equivalent.
    /// `cloudCover` is 0 to 1, and stands in for the sky where Apple only says it is windy.
    static func code(_ condition: WeatherCondition, cloudCover: Double? = nil) -> Int? {
        switch condition {
        case .windy, .breezy:
            cloudCover.map { $0 < 0.125 ? 0 : ($0 < 0.375 ? 1 : ($0 < 0.75 ? 2 : 3)) }
        case .blowingDust: 45
        case .tropicalStorm: 65
        case .hurricane: 95
        case .clear, .hot, .frigid: 0
        case .mostlyClear: 1
        case .partlyCloudy: 2
        case .mostlyCloudy, .cloudy: 3
        case .foggy, .haze, .smoky: 45
        case .drizzle: 53
        case .freezingDrizzle: 56
        case .rain: 63
        case .heavyRain: 65
        case .sunShowers: 80
        case .freezingRain, .sleet, .wintryMix: 66
        case .flurries, .sunFlurries: 71
        case .snow, .blowingSnow: 73
        case .heavySnow, .blizzard: 75
        case .hail: 96
        case .thunderstorms, .isolatedThunderstorms, .scatteredThunderstorms, .strongStorms: 95
        default: nil
        }
    }
}
