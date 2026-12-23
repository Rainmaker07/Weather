import Foundation
import Observation

/// Sea level near a coast, hour by hour, from a model.
struct Tides: Equatable {
    struct Level: Equatable {
        var date: Date
        /// Metres above mean sea level.
        var height: Double
    }
    struct Turn: Equatable {
        var date: Date
        var height: Double
        var isHigh: Bool
    }
    var levels: [Level]

    /// High and low waters, placed between the hours by fitting a curve through three of them.
    var turns: [Turn] {
        guard levels.count > 2 else { return [] }
        return (1..<levels.count - 1).compactMap { i in
            let a = levels[i - 1].height, b = levels[i].height, c = levels[i + 1].height
            let isHigh = b > a && b >= c
            guard isHigh || (b < a && b <= c) else { return nil }
            let curve = a - 2 * b + c
            let offset = curve == 0 ? 0 : 0.5 * (a - c) / curve
            return Turn(date: levels[i].date.addingTimeInterval(offset * 3600),
                        height: b - 0.25 * (a - c) * offset, isHigh: isHigh)
        }
    }

    /// The level at `now`, and whether it is going up.
    func now(_ now: Date = .now) -> (height: Double, rising: Bool)? {
        guard let i = levels.lastIndex(where: { $0.date <= now }), i + 1 < levels.count else { return nil }
        let a = levels[i], b = levels[i + 1]
        let part = now.timeIntervalSince(a.date) / b.date.timeIntervalSince(a.date)
        return (a.height + (b.height - a.height) * part, b.height > a.height)
    }
}

/// One past day, or today.
struct DayRecord: Equatable, Identifiable {
    var date: Date
    var low: Double
    var high: Double
    var id: Date { date }
}

/// What is usual for a place, month by month.
struct Climate: Codable, Equatable {
    struct Month: Codable, Equatable {
        var high: Double
        var low: Double
        /// Millimetres in the whole month.
        var rain: Double
    }
    /// January first; always twelve.
    var months: [Month]
    var firstYear: Int
    var lastYear: Int

    /// From daily values, with dates as "2024-03-31". Nil if a month has no data.
    init?(dates: [String], highs: [Double?], lows: [Double?], rain: [Double?], firstYear: Int, lastYear: Int) {
        var sums = [(high: Double, low: Double, days: Double, rain: Double, rainDays: Double)](
            repeating: (0, 0, 0, 0, 0), count: 12)
        for (i, date) in dates.enumerated() {
            guard date.count == 10, let month = Int(date.dropFirst(5).prefix(2)), (1...12).contains(month) else { continue }
            if i < highs.count, i < lows.count, let high = highs[i], let low = lows[i] {
                sums[month - 1].high += high
                sums[month - 1].low += low
                sums[month - 1].days += 1
            }
            if i < rain.count, let amount = rain[i] {
                sums[month - 1].rain += amount
                sums[month - 1].rainDays += 1
            }
        }
        guard sums.allSatisfy({ $0.days > 0 && $0.rainDays > 0 }) else { return nil }
        let length = [31, 28.25, 31, 30, 31, 30, 31, 31, 30, 31, 30, 31]
        months = sums.enumerated().map { i, s in
            Month(high: s.high / s.days, low: s.low / s.days, rain: s.rain / s.rainDays * length[i])
        }
        self.firstYear = firstYear
        self.lastYear = lastYear
    }
}

enum Fetched<Value: Equatable>: Equatable {
    case loading
    case ready(Value)
    /// There is nothing for this place (tides inland).
    case absent
    case failed

    var value: Value? { if case .ready(let value) = self { value } else { nil } }
}

/// The slower-changing data some cards need. Fetched only when such a card is on the screen.
@MainActor
@Observable
final class RecordStore {
    private(set) var tides: Fetched<Tides> = .loading
    private(set) var history: Fetched<[DayRecord]> = .loading
    private(set) var climate: Fetched<Climate> = .loading
    private(set) var radar: Fetched<Radar> = .loading

    private var spot = ""
    private var fetched: [CardKind: Date] = [:]
    private let usesSampleData: Bool

    init() { usesSampleData = false }

    #if DEBUG
    init(sample: Sample) {
        usesSampleData = true
        tides = .ready(sample.tides)
        history = .ready(sample.history)
        climate = sample.climate.map { .ready($0) } ?? .failed
        radar = .ready(sample.radar)
    }
    #endif

    func load(for place: Place, kinds: [CardKind]) async {
        guard !usesSampleData else { return }
        let here = "\(place.queryLatitude),\(place.queryLongitude)"
        if here != spot {
            spot = here
            fetched = [:]
            tides = .loading
            history = .loading
            climate = .loading
            radar = .loading
        }
        // First, as the card is the most pressing.
        if kinds.contains(.rain), isOld(.rain, hours: 1.0 / 12) {
            let result: Fetched<Radar>
            do {
                result = try await BrightSky.radar(for: place).map { .ready($0) } ?? .absent
            } catch {
                // An old picture of the rain would mislead.
                result = .failed
            }
            guard spot == here else { return }
            radar = result
            if result != .failed { fetched[.rain] = .now }
        }
        if kinds.contains(.tides), isOld(.tides, hours: 3) {
            let result: Fetched<Tides>
            do {
                result = try await OpenMeteo.tides(for: place).map { .ready($0) } ?? .absent
            } catch {
                result = tides.value.map { .ready($0) } ?? .failed
            }
            guard spot == here else { return }
            tides = result
            if result != .failed { fetched[.tides] = .now }
        }
        if kinds.contains(.history), isOld(.history, hours: 3) {
            let found = try? await OpenMeteo.history(for: place)
            guard spot == here else { return }
            if let found {
                history = .ready(found)
                fetched[.history] = .now
            } else if history.value == nil {
                history = .failed
            }
        }
        if kinds.contains(.monthly), isOld(.monthly, hours: 24) {
            let found = await Self.climate(for: place)
            guard spot == here else { return }
            if let found {
                climate = .ready(found)
                fetched[.monthly] = .now
            } else if climate.value == nil {
                climate = .failed
            }
        }
    }

    /// Whether the next-hour card belongs on the screen.
    func showsRain(_ card: CardSettings) -> Bool {
        switch radar {
        case .absent: false
        case .ready(let radar): card.alwaysShow || radar.nextHour().contains { $0.rate > 0 }
        case .loading, .failed: card.alwaysShow
        }
    }

    private func isOld(_ kind: CardKind, hours: Double) -> Bool {
        fetched[kind].map { -$0.timeIntervalSinceNow > hours * 3600 } ?? true
    }

    /// Ten years of daily records is a big request, so the result is kept for each place.
    private nonisolated static func climate(for place: Place) async -> Climate? {
        let lastYear = Calendar(identifier: .gregorian).component(.year, from: .now) - 1
        let file = URL.applicationSupportDirectory
            .appending(path: "climate_\(place.queryLatitude)_\(place.queryLongitude).json")
        let saved = (try? Data(contentsOf: file)).flatMap { try? JSONDecoder().decode(Climate.self, from: $0) }
        if let saved, saved.lastYear == lastYear { return saved }
        guard let fresh = try? await OpenMeteo.climate(for: place, firstYear: lastYear - 9, lastYear: lastYear) else {
            return saved
        }
        try? FileManager.default.createDirectory(at: .applicationSupportDirectory, withIntermediateDirectories: true)
        try? JSONEncoder().encode(fresh).write(to: file, options: .atomic)
        return fresh
    }
}
