import Foundation

/// DWD's pollen forecast for one part of Germany: today and the two days after.
struct PollenForecast: Equatable {
    struct Row: Equatable, Identifiable {
        var plant: String
        /// DWD's index: 0 none to 3 high, in half steps. Nil where DWD gives none.
        var days: [Double?]
        var id: String { plant }
    }
    var region: String
    var rows: [Row]

    /// The strongest plant of a group today.
    func today(_ kind: PollenKind) -> PollenLevel? {
        let plants = switch kind {
        case .tree: ["Hazel", "Alder", "Ash", "Birch"]
        case .grass: ["Grass", "Rye"]
        case .weed: ["Mugwort", "Ragweed"]
        }
        guard let highest = rows.filter({ plants.contains($0.plant) }).compactMap({ $0.days.first ?? nil }).max() else { return nil }
        switch highest {
        case ..<0.5: return .minimal
        case ..<1.5: return .low
        case ..<2.5: return .medium
        default: return .high
        }
    }

    static func name(_ index: Double?) -> String {
        guard let index else { return "–" }
        return ["None", "Very low", "Low", "Low–med", "Medium", "Med–high", "High"][min(max(Int((index * 2).rounded()), 0), 6)]
    }

    /// DWD's keys and what they are in English.
    private static let plants: [(keys: [String], name: String)] = [
        (["Hasel"], "Hazel"), (["Erle"], "Alder"), (["Esche"], "Ash"), (["Birke"], "Birch"),
        (["Graeser", "Gräser"], "Grass"), (["Roggen"], "Rye"), (["Beifuss", "Beifuß"], "Mugwort"), (["Ambrosia"], "Ragweed"),
    ]

    /// Places spread over each of DWD's areas. The nearest one decides, which is right except close to a border.
    private static let points: [(region: Int, part: Int, lat: Double, lon: Double)] = [
        (10, 11, 54.9, 8.4), (10, 11, 54.5, 9.0), (10, 11, 53.9, 9.1), (10, 11, 54.2, 8.9),
        (10, 12, 53.55, 9.99), (10, 12, 54.32, 10.13), (10, 12, 53.87, 10.69), (10, 12, 54.78, 9.43),
        (20, -1, 54.09, 12.13), (20, -1, 53.63, 11.41), (20, -1, 53.56, 13.26), (20, -1, 54.31, 13.09),
        (30, 31, 53.08, 8.8), (30, 31, 53.14, 8.22), (30, 31, 52.27, 8.05), (30, 31, 53.37, 7.21), (30, 31, 52.6, 7.4),
        (30, 32, 52.37, 9.73), (30, 32, 52.27, 10.52), (30, 32, 53.25, 10.41), (30, 32, 51.54, 9.93), (30, 32, 52.95, 9.9),
        (40, 41, 51.23, 6.78), (40, 41, 50.94, 6.96), (40, 41, 51.51, 7.46), (40, 41, 51.96, 7.63), (40, 41, 50.78, 6.08),
        (40, 42, 52.02, 8.53), (40, 42, 51.72, 8.75), (40, 42, 52.29, 8.92),
        (40, 43, 50.87, 8.02), (40, 43, 51.2, 8.3), (40, 43, 50.5, 6.5), (40, 43, 51.3, 8.0),
        (50, -1, 52.52, 13.4), (50, -1, 52.4, 13.06), (50, -1, 51.76, 14.33), (50, -1, 52.35, 14.55), (50, -1, 53.0, 12.8),
        (60, 61, 52.13, 11.63), (60, 61, 51.48, 11.97), (60, 61, 51.84, 12.24), (60, 61, 52.6, 11.85),
        (60, 62, 51.83, 10.79), (60, 62, 51.72, 11.03),
        (70, 71, 50.98, 11.03), (70, 71, 50.93, 11.59), (70, 71, 51.5, 10.79),
        (70, 72, 50.61, 10.69), (70, 72, 50.65, 11.36), (70, 72, 50.36, 10.8),
        (80, 81, 51.34, 12.37), (80, 81, 51.05, 13.74), (80, 81, 51.18, 14.43), (80, 81, 51.3, 13.0),
        (80, 82, 50.83, 12.92), (80, 82, 50.5, 12.14), (80, 82, 50.58, 12.9), (80, 82, 50.9, 14.8),
        (90, 91, 51.31, 9.49), (90, 91, 50.55, 9.68), (90, 91, 50.81, 8.77), (90, 91, 50.58, 8.67),
        (90, 92, 50.11, 8.68), (90, 92, 49.87, 8.65), (90, 92, 50.08, 8.24),
        (100, 101, 49.99, 8.27), (100, 101, 49.44, 7.77), (100, 101, 49.75, 6.64), (100, 101, 49.63, 8.36), (100, 101, 50.35, 7.59),
        (100, 102, 50.56, 7.9), (100, 102, 50.2, 6.8), (100, 102, 49.95, 7.3),
        (100, 103, 49.24, 6.99), (100, 103, 49.47, 7.17),
        (110, 111, 47.99, 7.85), (110, 111, 49.01, 8.4), (110, 111, 49.49, 8.47), (110, 111, 49.4, 8.69), (110, 111, 47.6, 7.66),
        (110, 112, 48.78, 9.18), (110, 112, 49.14, 9.22), (110, 112, 47.66, 9.48), (110, 112, 48.4, 9.99), (110, 112, 49.11, 9.74),
        (110, 113, 48.06, 8.46), (110, 113, 48.46, 8.41), (110, 113, 48.3, 9.2), (110, 113, 47.87, 8.0),
        (120, 121, 47.73, 10.32), (120, 121, 48.14, 11.58), (120, 121, 47.86, 12.12), (120, 121, 49.0, 13.1), (120, 121, 47.5, 11.1),
        (120, 122, 48.57, 13.43), (120, 122, 49.02, 12.1), (120, 122, 48.77, 11.42), (120, 122, 48.37, 10.9),
        (120, 123, 49.45, 11.08), (120, 123, 49.89, 10.89), (120, 123, 50.31, 11.92), (120, 123, 49.95, 11.58), (120, 123, 49.3, 10.57),
        (120, 124, 49.79, 9.94), (120, 124, 50.05, 10.23), (120, 124, 49.97, 9.15),
    ]

    /// Nil outside Germany and its close surroundings.
    static func area(latitude: Double, longitude: Double) -> (region: Int, part: Int)? {
        guard (47.2...55.1).contains(latitude), (5.8...15.1).contains(longitude) else { return nil }
        let scale = cos(latitude * .pi / 180)
        func distance(_ p: (region: Int, part: Int, lat: Double, lon: Double)) -> Double {
            let north = p.lat - latitude, east = (p.lon - longitude) * scale
            return north * north + east * east
        }
        return points.min { distance($0) < distance($1) }.map { ($0.region, $0.part) }
    }

    static func decode(_ data: Data, region: Int, part: Int, now: Date = .now) throws -> PollenForecast? {
        struct Response: Decodable {
            struct Entry: Decodable {
                struct Days: Decodable { var today, tomorrow, dayafter_to: String? }
                var region_id, partregion_id: Int
                var region_name, partregion_name: String?
                var Pollen: [String: Days]
            }
            var last_update: String
            var content: [Entry]
        }
        let response = try JSONDecoder().decode(Response.self, from: data)
        guard let entry = response.content.first(where: {
            $0.region_id == region && (part < 0 || $0.partregion_id == part)
        }) else { return nil }
        // "today" means the day DWD issued it, so an older file is read from a later column.
        let zone = "Europe/Berlin"
        let formatter = DateFormatter()
        formatter.locale = Locale(identifier: "en_US_POSIX")
        formatter.timeZone = TimeZone(identifier: zone)
        formatter.dateFormat = "yyyy-MM-dd"
        let calendar = Calendars.inZone(zone)
        let age = formatter.date(from: String(response.last_update.prefix(10))).map {
            calendar.dateComponents([.day], from: $0, to: calendar.startOfDay(for: now)).day ?? 0
        } ?? 0
        guard age < 3 else { throw APIError.badData }
        /// "1-2" is halfway between 1 and 2; "-1" means no figure.
        func index(_ text: String?) -> Double? {
            guard let text, text != "-1" else { return nil }
            let parts = text.split(separator: "-").compactMap { Double($0) }
            return parts.isEmpty ? nil : parts.reduce(0, +) / Double(parts.count)
        }
        let rows = plants.compactMap { plant -> Row? in
            guard let days = plant.keys.compactMap({ entry.Pollen[$0] }).first else { return nil }
            let all = [days.today, days.tomorrow, days.dayafter_to].map(index)
            return Row(plant: plant.name, days: Array(all.dropFirst(max(age, 0))) + Array(repeating: nil, count: max(age, 0)))
        }
        guard !rows.isEmpty else { throw APIError.badData }
        let name = entry.partregion_name.flatMap { $0.isEmpty ? nil : $0 } ?? entry.region_name ?? ""
        return PollenForecast(region: name, rows: rows)
    }

    /// Nil outside the area DWD covers.
    static func load(for place: Place) async throws -> PollenForecast? {
        guard let area = area(latitude: place.latitude, longitude: place.longitude) else { return nil }
        // The request is the same for everyone and carries no position.
        let data = try await HTTP.get("https://opendata.dwd.de/climate_environment/health/alerts/s31fg.json", [:])
        return try decode(data, region: area.region, part: area.part)
    }
}
