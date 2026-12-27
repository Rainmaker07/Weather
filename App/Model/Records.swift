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
    private(set) var pollenForecast: Fetched<PollenForecast> = .loading
    private(set) var certainty: Fetched<[DayCertainty]> = .loading

    /// The full-screen radar belongs to its card, which therefore stays while the radar is open.
    var isRadarOpen = false

    private var spot: Place?
    /// Goes up with each new spot, so that late answers for an earlier one are dropped.
    private var visit = 0
    private var fetched: [CardKind: Date] = [:]
    /// Loads under way. They belong to the store, so a screen that changes doesn't cut them short,
    /// and asking twice doesn't fetch twice.
    private var running: [CardKind: Task<Void, Never>] = [:]
    private let usesSampleData: Bool

    init() { usesSampleData = false }

    #if DEBUG
    init(sample: Sample) {
        usesSampleData = true
        tides = .ready(sample.tides)
        history = .ready(sample.history)
        climate = sample.climate.map { .ready($0) } ?? .failed
        radar = .ready(sample.radar)
        pollenForecast = .ready(sample.pollenForecast)
        certainty = .ready(sample.certainty)
    }
    #endif

    /// Fetches what `kinds` need and is missing or old, all at the same time.
    func load(for place: Place, kinds: [CardKind]) async {
        guard !usesSampleData else { return }
        if spot.map({ !$0.isSameSpot(as: place) }) ?? true { move(to: place) }
        var jobs: [Task<Void, Never>] = []
        let lifetimes: [(kind: CardKind, hours: Double)] = [(.rain, 1.0 / 12), (.tides, 3), (.history, 3), (.monthly, 24), (.pollen, 3)]
        for (kind, hours) in lifetimes where kinds.contains(kind) && isOld(kind, hours: hours) {
            jobs.append(job(kind, place))
        }
        for job in jobs { await job.value }
    }

    private func move(to place: Place) {
        let isNear = spot?.isNear(place) ?? false
        spot = place
        visit += 1
        running.values.forEach { $0.cancel() }
        running = [:]
        fetched = [:]
        guard !isNear else { return }
        tides = .loading
        history = .loading
        climate = .loading
        radar = .loading
        pollenForecast = .loading
        certainty = .loading
        certaintyFetched = nil
    }

    private var certaintyFetched: Date?

    /// For the ten days screen, which has no card of its own to ask for it.
    func loadCertainty(for place: Place) async {
        guard !usesSampleData else { return }
        if spot.map({ !$0.isSameSpot(as: place) }) ?? true { move(to: place) }
        if let time = certaintyFetched, -time.timeIntervalSinceNow < 3 * 3600 { return }
        let started = visit
        let result: Fetched<[DayCertainty]>
        do { result = .ready(try await DayCertainty.load(for: place)) } catch { result = .failed }
        guard visit == started else { return }
        if result != .failed { certaintyFetched = .now } else if certainty.value != nil { return }
        certainty = result
    }

    private func job(_ kind: CardKind, _ place: Place) -> Task<Void, Never> {
        if let job = running[kind] { return job }
        let started = visit
        let job = Task {
            switch kind {
            // An old picture of the rain would mislead, so it isn't kept.
            case .rain: await update(kind, \.radar, started, keepsOld: false) { try await BrightSky.radar(for: place) }
            case .tides: await update(kind, \.tides, started) { try await OpenMeteo.tides(for: place) }
            case .history: await update(kind, \.history, started) { try await OpenMeteo.history(for: place) }
            case .monthly: await update(kind, \.climate, started) { try await Self.climate(for: place) }
            case .pollen: await update(kind, \.pollenForecast, started) { try await PollenForecast.load(for: place) }
            default: break
            }
            if visit == started { running[kind] = nil }
        }
        running[kind] = job
        return job
    }

    /// `get` answers nil when there is nothing for the place.
    private func update<Value>(_ kind: CardKind, _ path: ReferenceWritableKeyPath<RecordStore, Fetched<Value>>,
                               _ started: Int, keepsOld: Bool = true,
                               get: () async throws -> Value?) async {
        let result: Fetched<Value>
        do { result = try await get().map { .ready($0) } ?? .absent } catch { result = .failed }
        guard visit == started else { return }
        if result != .failed {
            fetched[kind] = .now
        } else if keepsOld, self[keyPath: path].value != nil {
            return
        }
        self[keyPath: path] = result
    }

    /// Whether the next-hour card belongs on the screen.
    func showsRain(_ card: CardSettings) -> Bool {
        switch radar {
        case .absent: false
        case .ready(let radar): card.alwaysShow || isRadarOpen || radar.nextHour().contains { $0.rate > 0 }
        case .loading, .failed: card.alwaysShow || isRadarOpen
        }
    }

    private func isOld(_ kind: CardKind, hours: Double) -> Bool {
        // After midnight, "today" in the history is yesterday.
        fetched[kind].map { -$0.timeIntervalSinceNow > hours * 3600 || !Calendar.current.isDateInToday($0) } ?? true
    }

    /// Ten years of daily records is a big request, so the result is kept for each place.
    private nonisolated static func climate(for place: Place) async throws -> Climate {
        let lastYear = Calendar(identifier: .gregorian).component(.year, from: .now) - 1
        let file = URL.applicationSupportDirectory
            .appending(path: "climate_\(place.queryLatitude)_\(place.queryLongitude).json")
        let saved = (try? Data(contentsOf: file)).flatMap { try? JSONDecoder().decode(Climate.self, from: $0) }
        if let saved, saved.lastYear == lastYear { return saved }
        let fresh: Climate
        do {
            fresh = try await OpenMeteo.climate(for: place, firstYear: lastYear - 9, lastYear: lastYear)
        } catch {
            guard let saved else { throw error }
            return saved
        }
        try? FileManager.default.createDirectory(at: .applicationSupportDirectory, withIntermediateDirectories: true)
        try? JSONEncoder().encode(fresh).write(to: file, options: .atomic)
        return fresh
    }
}
