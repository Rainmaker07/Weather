import Foundation

enum Activity: String, Codable, CaseIterable, Identifiable {
    case walking, running, cycling, hiking, golf, tennis, pickleball, dogWalking, gardening
    case outdoorDining, beach, fishing, photography, stargazing, fieldSports, playground

    var id: String { rawValue }

    var title: String {
        switch self {
        case .walking: "Walking"
        case .running: "Running"
        case .cycling: "Cycling"
        case .hiking: "Hiking"
        case .golf: "Golf"
        case .tennis: "Tennis"
        case .pickleball: "Pickleball"
        case .dogWalking: "Dog Walking"
        case .gardening: "Gardening"
        case .outdoorDining: "Outdoor Dining"
        case .beach: "Beach / Pool"
        case .fishing: "Fishing"
        case .photography: "Photography"
        case .stargazing: "Stargazing"
        case .fieldSports: "Field Sports"
        case .playground: "Playground"
        }
    }

    var icon: String {
        switch self {
        case .walking: "figure.walk"
        case .running: "figure.run"
        case .cycling: "figure.outdoor.cycle"
        case .hiking: "figure.hiking"
        case .golf: "figure.golf"
        case .tennis: "figure.tennis"
        case .pickleball: "figure.pickleball"
        case .dogWalking: "dog.fill"
        case .gardening: "leaf.fill"
        case .outdoorDining: "fork.knife"
        case .beach: "beach.umbrella.fill"
        case .fishing: "figure.fishing"
        case .photography: "camera.fill"
        case .stargazing: "moon.stars.fill"
        case .fieldSports: "figure.soccer"
        case .playground: "figure.play"
        }
    }

    /// The "feels like" range that suits it, and the wind in km/h it puts up with.
    var comfort: (low: Double, high: Double, wind: Double) {
        switch self {
        case .walking, .dogWalking: (5, 24, 30)
        case .running: (3, 18, 28)
        case .cycling: (10, 25, 22)
        case .hiking: (6, 22, 30)
        case .golf: (10, 27, 24)
        case .tennis: (10, 26, 18)
        case .pickleball: (10, 26, 16)
        case .gardening: (10, 26, 28)
        case .outdoorDining: (17, 28, 18)
        case .beach: (23, 33, 24)
        case .fishing: (5, 26, 22)
        case .photography: (-5, 30, 35)
        case .stargazing: (-5, 28, 20)
        case .fieldSports: (8, 23, 28)
        case .playground: (8, 26, 24)
        }
    }
}

enum Tolerance: String, Codable, CaseIterable, Identifiable {
    case less, standard, more
    var id: String { rawValue }
}

enum AfterDark: String, Codable, CaseIterable, Identifiable {
    case avoid, until21
    var id: String { rawValue }
    var name: String { self == .avoid ? "Avoid after dark" : "Allow until 21:00" }
}

/// One activity on the card, and how fussy to be about it.
struct ActivityChoice: Codable, Equatable, Identifiable {
    var activity: Activity
    var afterDark = AfterDark.avoid
    var heat = Tolerance.standard
    var cold = Tolerance.standard
    var rain = Tolerance.standard
    var wind = Tolerance.standard
    var air = Tolerance.standard
    var id: Activity { activity }

    static let standard = [Activity.walking, .running, .cycling].map { ActivityChoice(activity: $0) }
}

/// How well each hour suits an activity. These rules are a rough guide, not a science.
enum Suitability: Int {
    case poor, fair, good

    init(score: Double) { self = score >= 0.75 ? .good : (score >= 0.45 ? .fair : .poor) }
}

enum ActivityRules {
    /// 0 (don't) to 1 (ideal). `localHour` is the clock hour at the place.
    static func score(_ choice: ActivityChoice, hour: Forecast.Hour, localHour: Int, airQuality: Int?,
                      lat: Double, lon: Double) -> Double {
        let activity = choice.activity
        let middle = hour.start.addingTimeInterval(1800)
        let sun = Sky.sunAltitude(middle, lat: lat, lon: lon)
        let comfort = activity.comfort

        if activity == .stargazing { return stargazing(hour, lat: lat, lon: lon) }
        if activity == .photography {
            // The low sun is the point; some cloud helps.
            guard sun > Sky.civil else { return 0 }
            let light = sun <= 8 ? 1.0 : 0.5
            let cloud = hour.cloudCover ?? 50
            let sky = cloud > 85 ? 0.6 : 1.0
            return light * sky * (1 - rainPenalty(hour, choice.rain))
        }
        if sun < Sky.horizon {
            let allowed = choice.afterDark == .until21 && localHour >= 12 && localHour < 21
            if !allowed { return 0 }
        }

        let feels = hour.feelsLike ?? hour.temperature
        let high = comfort.high + shift(choice.heat) * 4
        let low = comfort.low - shift(choice.cold) * 4
        var score = 1.0
        score -= min(max(feels - high, low - feels, 0) / 10, 1)
        score -= rainPenalty(hour, choice.rain)

        let limit = comfort.wind * (1 + shift(choice.wind) * 0.35)
        let wind = max(hour.windSpeed ?? 0, (hour.windGusts ?? 0) * 0.6)
        score -= min(max(wind - limit, 0) / limit, 1)

        if let airQuality {
            // "More sensitive" lowers the level at which it starts to count.
            let start = 60 - shift(choice.air) * 20
            score -= min(max(Double(airQuality) - start, 0) / 40, 1)
        }
        return max(score, 0)
    }

    /// Wants darkness, a clear sky, little moonlight and no rain. Light pollution is not known.
    static func stargazing(_ hour: Forecast.Hour, lat: Double, lon: Double) -> Double {
        let middle = hour.start.addingTimeInterval(1800)
        guard Sky.sunAltitude(middle, lat: lat, lon: lon) < Sky.dark else { return 0 }
        var score = 1 - (hour.cloudCover ?? 100) / 100
        if Sky.moonAltitude(middle, lat: lat, lon: lon) > 0 { score *= 1 - 0.5 * Sky.illumination(middle) }
        if let visibility = hour.visibility, visibility < 10_000 { score *= max(visibility / 10_000, 0.3) }
        return max(score * (1 - rainPenalty(hour, .standard)), 0)
    }

    static func rating(_ score: Double) -> String {
        switch score {
        case 0.75...: "Excellent"
        case 0.55...: "Good"
        case 0.3...: "Fair"
        default: "Poor"
        }
    }

    /// The first longest run of the best hours, or nil when every hour is poor.
    static func best(_ scores: [Double]) -> ClosedRange<Int>? {
        guard let top = scores.max(), Suitability(score: top) != .poor else { return nil }
        var found: ClosedRange<Int>?
        var start: Int?
        for i in 0...scores.count {
            if i < scores.count, scores[i] >= top - 0.05 {
                if start == nil { start = i }
            } else if let first = start {
                if i - first > (found?.count ?? 0) { found = first...(i - 1) }
                start = nil
            }
        }
        return found
    }

    /// -1 for less tolerant, +1 for more.
    private static func shift(_ tolerance: Tolerance) -> Double {
        switch tolerance {
        case .less: -1
        case .standard: 0
        case .more: 1
        }
    }

    private static func rainPenalty(_ hour: Forecast.Hour, _ tolerance: Tolerance) -> Double {
        let chance = Double(hour.probability) / 100 * 0.7
        let amount = hour.precipitation / 1.5
        return min(max(chance, amount) * (1 - shift(tolerance) * 0.4), 1)
    }
}
