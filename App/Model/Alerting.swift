import Foundation

/// What to tell the user about, and what they have been told already. The push server follows the same rules.
struct Alerting: Codable, Equatable {
    var warned: [String] = []
    var rainAt: Date?

    struct Message: Equatable {
        var title: String
        var body: String
    }

    struct Wanted: Equatable {
        var rain: Bool
        var warnings: Bool
        /// DWD level 1 to 4.
        var level: Int
    }

    mutating func messages(rain points: [Radar.Point], warnings: [WeatherWarning], place: String,
                           wanted: Wanted, now: Date = .now) -> [Message] {
        var found: [Message] = []
        let active = warnings.filter { $0.isActive(at: now) }
        if wanted.warnings {
            for warning in active where (warning.level ?? 1) >= wanted.level && !warned.contains(warning.id) {
                found.append(Message(title: "\(warning.title) – \(place)", body: warning.text))
            }
        }
        warned = active.map(\.id)
        // Only for rain that is on its way, and not again for every shower of the same spell.
        if wanted.rain, let first = points.first, first.rate == 0,
           let start = points.first(where: { $0.rate >= 0.1 }), start.minutes <= 45,
           now.timeIntervalSince(rainAt ?? .distantPast) > 2 * 3600 {
            rainAt = now
            found.append(Message(title: "Rain soon – \(place)",
                                 body: "Starting in about \(max(Int(start.minutes.rounded()), 5)) minutes."))
        }
        return found
    }
}
