import Foundation

/// Where a value can come from. None costs extra or needs a key.
enum WeatherSource: String, Codable, CaseIterable, Identifiable {
    case automatic, icon, ecmwf, gfs, meteoFrance, brightSky, apple

    var id: String { rawValue }

    var name: String {
        switch self {
        case .automatic: "Automatic (Open-Meteo)"
        case .icon: "DWD ICON model"
        case .ecmwf: "ECMWF model"
        case .gfs: "NOAA GFS model"
        case .meteoFrance: "Météo-France model"
        case .brightSky: "DWD stations (Bright Sky)"
        case .apple: "Apple Weather"
        }
    }

    /// The `models` value Open-Meteo expects. Nil for sources that aren't Open-Meteo models.
    var openMeteoModel: String? {
        switch self {
        case .icon: "icon_seamless"
        case .ecmwf: "ecmwf_ifs025"
        case .gfs: "gfs_seamless"
        case .meteoFrance: "meteofrance_seamless"
        case .automatic, .brightSky, .apple: nil
        }
    }
}

/// Which source to use for each group of values.
struct SourceChoices: Codable, Equatable {
    var temperature = WeatherSource.automatic
    var conditions = WeatherSource.automatic
    var rain = WeatherSource.automatic
    var wind = WeatherSource.automatic
    var humidity = WeatherSource.automatic
    var pressure = WeatherSource.automatic
    var cloudCover = WeatherSource.automatic
    var visibility = WeatherSource.automatic

    static let groups: [(title: String, path: WritableKeyPath<SourceChoices, WeatherSource>)] = [
        ("Temperature and feels like", \.temperature), ("Conditions", \.conditions), ("Rain and snow", \.rain),
        ("Wind", \.wind), ("Humidity and dew point", \.humidity), ("Pressure", \.pressure),
        ("Cloud cover", \.cloudCover), ("Visibility", \.visibility),
    ]

    var all: [WeatherSource] { Self.groups.map { self[keyPath: $0.path] } }
    /// The sources that need a request of their own.
    var extra: Set<WeatherSource> { Set(all).subtracting([.automatic]) }

    /// The single source used for everything, or nil when they are mixed.
    var everything: WeatherSource? {
        get { Set(all).count == 1 ? temperature : nil }
        set {
            guard let newValue else { return }
            for group in Self.groups { self[keyPath: group.path] = newValue }
        }
    }

    init() {}

    // Choices saved by an earlier version lack the newer groups.
    init(from decoder: Decoder) throws {
        let values = try decoder.container(keyedBy: CodingKeys.self)
        func read(_ key: CodingKeys) -> WeatherSource {
            (try? values.decodeIfPresent(WeatherSource.self, forKey: key)) ?? .automatic
        }
        temperature = read(.temperature); conditions = read(.conditions); rain = read(.rain)
        wind = read(.wind); humidity = read(.humidity); pressure = read(.pressure)
        cloudCover = read(.cloudCover); visibility = read(.visibility)
    }

    private static let key = "sourceChoices"

    static func load() -> SourceChoices {
        UserDefaults.standard.data(forKey: key).flatMap { try? JSONDecoder().decode(SourceChoices.self, from: $0) }
            ?? SourceChoices()
    }

    func save() {
        UserDefaults.standard.set(try? JSONEncoder().encode(self), forKey: Self.key)
    }
}

/// What one source says. Anything it doesn't provide is nil.
struct SourceData: Equatable {
    struct Values: Equatable {
        var temperature: Double?
        var feelsLike: Double?
        var humidity: Double?
        var code: Int?
        var windSpeed: Double?
        var windDirection: Double?
        var windGusts: Double?
        var precipitation: Double?
        var probability: Int?
        var pressure: Double?
        var cloudCover: Double?
        var visibility: Double?
    }

    struct Day: Equatable {
        var code: Int?
        var low: Double?
        var high: Double?
        var precipitation: Double?
        var probability: Int?
    }

    var current = Values()
    /// Keyed by the start of the hour.
    var hours: [Date: Values] = [:]
    /// Keyed by local midnight.
    var days: [Date: Day] = [:]

    /// The hours of each day, keyed by local midnight.
    func hoursByDay(_ calendar: Calendar) -> [Date: [Values]] {
        Dictionary(grouping: hours) { calendar.startOfDay(for: $0.key) }.mapValues { $0.map(\.value) }
    }
}

extension Forecast {
    /// Replaces values with those of the chosen sources. Where a source has no value,
    /// the automatic one stays, and `notes` says so.
    func applying(_ choices: SourceChoices, _ data: [WeatherSource: SourceData], now: Date = .now) -> Forecast {
        var result = self
        var gaps: [WeatherSource: Set<String>] = [:]

        /// Gaps in the past aren't worth a note, so `report` is false there.
        func pick<T>(_ base: T, _ source: WeatherSource, _ label: String, report: Bool = true,
                     _ value: (SourceData) -> T?) -> T {
            guard source != .automatic, let there = data[source] else { return base }
            if let found = value(there) { return found }
            if report { gaps[source, default: []].insert(label) }
            return base
        }

        let c = current
        result.current.temperature = pick(c.temperature, choices.temperature, "temperature") { $0.current.temperature }
        result.current.feelsLike = pick(c.feelsLike, choices.temperature, "feels like") { $0.current.feelsLike }
        result.current.code = pick(c.code, choices.conditions, "conditions") { $0.current.code }
        result.current.humidity = pick(c.humidity, choices.humidity, "humidity") { $0.current.humidity }
        result.current.windSpeed = pick(c.windSpeed, choices.wind, "wind") { $0.current.windSpeed }
        result.current.windDirection = pick(c.windDirection, choices.wind, "wind") { $0.current.windDirection }
        result.current.windGusts = pick(c.windGusts, choices.wind, "gusts") { $0.current.windGusts }

        result.current.pressure = pick(c.pressure, choices.pressure, "pressure") { $0.current.pressure.map { Optional($0) } }
        result.current.cloudCover = pick(c.cloudCover, choices.cloudCover, "cloud cover") { $0.current.cloudCover.map { Optional($0) } }
        result.current.visibility = pick(c.visibility, choices.visibility, "visibility") { $0.current.visibility.map { Optional($0) } }

        result.hours = hours.map { hour in
            var h = hour
            let report = hour.start.addingTimeInterval(3600) > now
            func take<T>(_ path: WritableKeyPath<Forecast.Hour, T>, _ source: WeatherSource, _ label: String,
                         _ value: (SourceData.Values) -> T?) {
                h[keyPath: path] = pick(hour[keyPath: path], source, label, report: report) { $0.hours[hour.start].flatMap(value) }
            }
            take(\.temperature, choices.temperature, "temperature") { $0.temperature }
            take(\.feelsLike, choices.temperature, "feels like") { $0.feelsLike.map { Optional($0) } }
            take(\.code, choices.conditions, "conditions") { $0.code }
            take(\.precipitation, choices.rain, "rain amount") { $0.precipitation }
            take(\.probability, choices.rain, "rain chance") { $0.probability }
            take(\.humidity, choices.humidity, "humidity") { $0.humidity.map { Optional($0) } }
            take(\.windSpeed, choices.wind, "wind") { $0.windSpeed.map { Optional($0) } }
            take(\.windDirection, choices.wind, "wind") { $0.windDirection.map { Optional($0) } }
            take(\.windGusts, choices.wind, "gusts") { $0.windGusts.map { Optional($0) } }
            take(\.pressure, choices.pressure, "pressure") { $0.pressure.map { Optional($0) } }
            take(\.cloudCover, choices.cloudCover, "cloud cover") { $0.cloudCover.map { Optional($0) } }
            take(\.visibility, choices.visibility, "visibility") { $0.visibility.map { Optional($0) } }
            // Two sources differ by more than the pressure changes, so a gap here must stay one.
            if !report, let there = data[choices.pressure], there.hours[hour.start]?.pressure == nil { h.pressure = nil }
            return h
        }

        let today = calendar.startOfDay(for: now)
        result.days = days.map { day in
            guard day.date >= today else { return day }
            var d = day
            d.low = pick(day.low, choices.temperature, "daily temperatures") { $0.days[day.date]?.low }
            d.high = pick(day.high, choices.temperature, "daily temperatures") { $0.days[day.date]?.high }
            d.code = pick(day.code, choices.conditions, "daily conditions") { $0.days[day.date]?.code }
            d.precipitation = pick(day.precipitation, choices.rain, "rain amount") { $0.days[day.date]?.precipitation.map { Optional($0) } }
            d.probability = pick(day.probability, choices.rain, "rain chance") { $0.days[day.date]?.probability.map { Optional($0) } }
            return d
        }

        var notes = choices.extra.filter { data[$0] == nil }.map {
            "Couldn’t get \($0.name) here, so Automatic is used instead."
        }
        notes += gaps.map { source, labels in
            "\(source.name) lacks some values (\(labels.sorted().joined(separator: ", "))). Automatic fills the gaps."
        }
        result.notes = notes.sorted()
        result.usesDWDStations = data[.brightSky] != nil
        result.usesAppleWeather = data[.apple] != nil
        return result
    }
}
