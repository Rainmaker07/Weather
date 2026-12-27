import Foundation

/// How much the runs of one weather model agree. The more they differ, the less sure the forecast is.
struct DayCertainty: Equatable, Identifiable {
    var date: Date
    /// The middle eight tenths of the runs' highs and lows.
    var high: ClosedRange<Double>
    var low: ClosedRange<Double>
    /// Share of runs, 0 to 100, with at least 1 mm.
    var rainChance: Int
    var id: Date { date }

    var verdict: String {
        switch max(high.upperBound - high.lowerBound, low.upperBound - low.lowerBound) {
        case ..<3: "Fairly sure"
        case ..<6: "Some doubt"
        default: "Uncertain"
        }
    }

    static func text(_ range: ClosedRange<Double>) -> String {
        let low = Int(range.lowerBound.rounded()), high = Int(range.upperBound.rounded())
        return low == high ? "\(low)°" : "\(low) to \(high)°"
    }

    static func decode(_ data: Data) throws -> [DayCertainty] {
        guard let root = try JSONSerialization.jsonObject(with: data) as? [String: Any],
              let zone = root["timezone"] as? String, let hourly = root["hourly"] as? [String: Any],
              let times = (hourly["time"] as? [NSNumber])?.map(\.doubleValue) else { throw APIError.badData }
        func members(_ name: String) -> [[Double?]] {
            hourly.keys.filter { $0 == name || $0.hasPrefix(name + "_member") }.sorted().compactMap { key in
                (hourly[key] as? [Any])?.map { ($0 as? NSNumber)?.doubleValue }
            }
        }
        let temperatures = members("temperature_2m"), rain = members("precipitation")
        guard temperatures.count > 1 else { throw APIError.badData }
        let calendar = Calendars.inZone(zone)
        var hoursOfDay: [Date: [Int]] = [:]
        for (i, time) in times.enumerated() {
            hoursOfDay[calendar.startOfDay(for: Date(timeIntervalSince1970: time)), default: []].append(i)
        }
        return hoursOfDay.keys.sorted().compactMap { date in
            let hours = hoursOfDay[date]!
            var highs: [Double] = [], lows: [Double] = [], wet = 0, runs = 0
            for member in temperatures {
                let values = hours.compactMap { member.indices.contains($0) ? member[$0] : nil }
                guard values.count >= 20 else { continue }  // A part day would give a wrong high or low.
                highs.append(values.max()!)
                lows.append(values.min()!)
            }
            for member in rain {
                let values = hours.compactMap { member.indices.contains($0) ? member[$0] : nil }
                guard values.count >= 20 else { continue }
                runs += 1
                if values.reduce(0, +) >= 1 { wet += 1 }
            }
            guard highs.count > 1 else { return nil }
            func middle(_ values: [Double]) -> ClosedRange<Double> {
                let sorted = values.sorted(), last = Double(sorted.count - 1)
                return sorted[Int((last * 0.1).rounded())]...sorted[Int((last * 0.9).rounded())]
            }
            return DayCertainty(date: date, high: middle(highs), low: middle(lows),
                                rainChance: runs == 0 ? 0 : Int((Double(wet) / Double(runs) * 100).rounded()))
        }
    }

    static func load(for place: Place) async throws -> [DayCertainty] {
        let data = try await HTTP.get("https://ensemble-api.open-meteo.com/v1/ensemble", [
            "latitude": String(place.queryLatitude), "longitude": String(place.queryLongitude),
            "models": "icon_seamless", "hourly": "temperature_2m,precipitation",
            "timezone": "auto", "timeformat": "unixtime", "forecast_days": "7",
        ], timeout: 20)
        return try decode(data)
    }
}
