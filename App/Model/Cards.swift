import Foundation
import Observation

/// The cards that can be put on the Today screen.
enum CardKind: String, Codable, CaseIterable, Identifiable {
    case alerts, rain, temperature, hourly, daily, precipitation, wind, uv, humidity, pressure, cloudCover, visibility, airQuality, pollen, sun, moon, tides, monthly, history, activities, photography, stargazing, dataGrid

    var id: String { rawValue }

    var title: String {
        switch self {
        case .alerts: "Weather alerts"
        case .daily: "Daily forecast"
        case .airQuality: "Air quality"
        case .pollen: "Pollen"
        case .temperature: "Temperature"
        case .hourly: "Hourly forecast"
        case .precipitation: "Precipitation"
        case .wind: "Wind"
        case .uv: "UV index"
        case .humidity: "Humidity"
        case .pressure: "Pressure"
        case .cloudCover: "Cloud cover"
        case .visibility: "Visibility"
        case .dataGrid: "Data points"
        case .rain: "Next-hour rain"
        case .sun: "Sun"
        case .moon: "Moon"
        case .tides: "Tides"
        case .monthly: "Monthly averages"
        case .history: "30-day history"
        case .activities: "Best time for activities"
        case .photography: "Photography"
        case .stargazing: "Stargazing"
        }
    }

    var icon: String {
        switch self {
        case .alerts: "exclamationmark.triangle.fill"
        case .daily: "calendar"
        case .airQuality: "aqi.medium"
        case .pollen: "leaf.fill"
        case .temperature: "thermometer.medium"
        case .hourly: "clock"
        case .precipitation: "drop.fill"
        case .wind: "wind"
        case .uv: "sun.max.fill"
        case .humidity: "humidity.fill"
        case .pressure: "gauge.with.dots.needle.50percent"
        case .cloudCover: "cloud.fill"
        case .visibility: "eye.fill"
        case .dataGrid: "square.grid.2x2.fill"
        case .rain: "umbrella.fill"
        case .sun: "sunrise.fill"
        case .moon: "moon.fill"
        case .tides: "water.waves"
        case .monthly: "chart.bar.fill"
        case .history: "chart.line.uptrend.xyaxis"
        case .activities: "figure.run"
        case .photography: "camera.fill"
        case .stargazing: "sparkles"
        }
    }

    /// Whether the card can be shown as a small tile, two to a row.
    var canBeTile: Bool {
        switch self {
        case .temperature, .precipitation, .wind, .uv, .humidity, .pressure, .cloudCover, .visibility,
             .airQuality, .pollen, .sun, .moon, .tides, .stargazing: true
        case .alerts, .rain, .hourly, .daily, .monthly, .history, .activities, .photography, .dataGrid: false
        }
    }

    var styles: [CardStyle] {
        switch self {
        case .temperature, .precipitation, .wind, .uv: [.details, .chart, .icons]
        case .humidity, .pressure, .cloudCover, .visibility: [.details, .chart]
        case .hourly: [.horizontalStack, .horizontalChart, .verticalChart, .verticalStack]
        case .daily: [.verticalChart, .horizontalChart, .horizontalStack, .verticalStack]
        case .alerts: [.systemCard, .redCard, .justified, .centred]
        case .monthly: [.verticalChart, .horizontalChart]
        case .rain: [.tallBars, .shortBars, .line, .text]
        case .airQuality, .pollen, .dataGrid, .sun, .moon, .tides, .history, .activities, .photography, .stargazing: []
        }
    }
}

enum CardStyle: String, Codable, Identifiable {
    case details, chart, icons
    case horizontalChart, verticalChart, horizontalStack, verticalStack
    case systemCard, redCard, justified, centred
    case tallBars, shortBars, line, text

    var id: String { rawValue }
    var name: String {
        switch self {
        case .details: "Details"
        case .chart: "Chart"
        case .icons: "Icons"
        case .horizontalChart: "Horizontal chart"
        case .verticalChart: "Vertical chart"
        case .horizontalStack: "Horizontal stack"
        case .verticalStack: "Vertical stack"
        case .systemCard: "System card"
        case .redCard: "Red card"
        case .justified: "Simple, justified"
        case .centred: "Simple, centred"
        case .tallBars: "Tall bar chart"
        case .shortBars: "Short bar chart"
        case .line: "Line chart"
        case .text: "Text"
        }
    }
}

/// Which temperature the temperature card shows.
enum TemperatureShown: String, Codable, CaseIterable, Identifiable {
    case actual, feelsLike, both
    var id: String { rawValue }
    var name: String {
        switch self {
        case .actual: "Temperature"
        case .feelsLike: "Feels like"
        case .both: "Both"
        }
    }
}

struct CardSettings: Codable, Equatable, Identifiable {
    var kind: CardKind
    var style = CardStyle.details
    var compact = false
    var tile = false
    var temperature = TemperatureShown.actual
    var showProbability = true
    var showGusts = true
    var showDewPoint = false
    /// What the data grid shows, in order.
    var points = DataPoint.standard

    // Hourly forecast.
    var showLine = true
    var lineColor = LineColor.warmth
    var lineOnIcon = true
    var hourValues: [HourValue] = [.rainChance]
    var showValuePicker = false
    var picked = HourValue.rainChance
    var showConditionText = false
    var showSun = true
    var hourCount = 24

    // Daily forecast (which also uses showLine).
    var dayFeels = false
    var dayValues: [DayValue] = [.rainChance]
    var showDates = false
    var dayCount = 7

    var activities = ActivityChoice.standard

    // Next-hour rain.
    var showMapToggle = true
    var alwaysShow = false
    var smoothLine = true

    var id: CardKind { kind }

    /// What stands above the card. Without this, "Temperature 5°" could be the feels-like one.
    var title: String { kind == .temperature && temperature == .feelsLike ? temperature.name : kind.title }

    var isTile: Bool { tile && kind.canBeTile }

    /// The cards as rows of the Today screen: two small tiles that follow each other share one.
    static func rows(_ cards: [CardSettings]) -> [[CardSettings]] {
        var rows: [[CardSettings]] = []
        for card in cards {
            if card.isTile, let last = rows.last, last.count == 1, last[0].isTile {
                rows[rows.count - 1].append(card)
            } else {
                rows.append([card])
            }
        }
        return rows
    }

    init(_ kind: CardKind) {
        self.kind = kind
        style = kind.styles.first ?? .details
    }

    // Settings saved by an earlier version may lack newer ones.
    init(from decoder: Decoder) throws {
        let values = try decoder.container(keyedBy: CodingKeys.self)
        self.init(try values.decode(CardKind.self, forKey: .kind))
        func read<T: Decodable>(_ key: CodingKeys, _ current: inout T) {
            if let found = try? values.decodeIfPresent(T.self, forKey: key) { current = found }
        }
        read(.style, &style); read(.compact, &compact); read(.tile, &tile); read(.temperature, &temperature)
        read(.showProbability, &showProbability); read(.showGusts, &showGusts)
        read(.showDewPoint, &showDewPoint); read(.points, &points)
        read(.showLine, &showLine); read(.lineColor, &lineColor); read(.lineOnIcon, &lineOnIcon)
        read(.hourValues, &hourValues); read(.showValuePicker, &showValuePicker); read(.picked, &picked)
        read(.showConditionText, &showConditionText); read(.showSun, &showSun); read(.hourCount, &hourCount)
        read(.dayFeels, &dayFeels); read(.dayValues, &dayValues); read(.showDates, &showDates); read(.dayCount, &dayCount)
        read(.activities, &activities)
        read(.showMapToggle, &showMapToggle); read(.alwaysShow, &alwaysShow); read(.smoothLine, &smoothLine)
        // A look saved before this card offered a choice.
        if !kind.styles.isEmpty, !kind.styles.contains(style) { style = kind.styles[0] }
    }
}

/// The cards on the Today screen, in order.
@MainActor
@Observable
final class CardStore {
    var cards: [CardSettings] {
        didSet { if saves { UserDefaults.standard.set(try? JSONEncoder().encode(cards), forKey: Self.key) } }
    }
    private let saves: Bool
    private static let key = "cards"

    private static let versionKey = "cardsVersion"

    /// The hourly forecast is at the top of the screen, so it isn't a card here.
    static let standard: [CardSettings] = [CardKind.alerts, .temperature, .daily, .precipitation, .wind, .dataGrid]
        .map { CardSettings($0) }

    /// Puts cards that are new in this version into an arrangement saved before them.
    static func upgraded(_ saved: [CardSettings], from version: Int) -> [CardSettings] {
        var cards = saved
        if version < 2 {
            if !cards.contains(where: { $0.kind == .alerts }) { cards.insert(CardSettings(.alerts), at: 0) }
            if !cards.contains(where: { $0.kind == .daily }) {
                let hourly = cards.firstIndex { $0.kind == .hourly }
                cards.insert(CardSettings(.daily), at: hourly.map { $0 + 1 } ?? cards.count)
            }
        }
        // Version 3 shows the hours at the top. An hourly card that was never changed would say it twice.
        if version < 3 { cards.removeAll { $0 == CardSettings(.hourly) } }
        return cards
    }

    init() {
        saves = true
        let saved = UserDefaults.standard.data(forKey: Self.key)
            .flatMap { try? JSONDecoder().decode([CardSettings].self, from: $0) }
        let version = UserDefaults.standard.integer(forKey: Self.versionKey)
        cards = saved.map { Self.upgraded($0, from: version) } ?? Self.standard
        UserDefaults.standard.set(3, forKey: Self.versionKey)
        // didSet doesn't run here, and the upgrade must not be lost.
        if saved != nil, version < 3 {
            UserDefaults.standard.set(try? JSONEncoder().encode(cards), forKey: Self.key)
        }
    }

    #if DEBUG
    /// For screenshots: nothing is saved.
    init(sample: [CardSettings]) {
        saves = false
        cards = sample
    }
    #endif

    func remove(_ kind: CardKind) { cards.removeAll { $0.kind == kind } }

    /// Past the next card that is on the screen; hidden ones don't count.
    func move(_ kind: CardKind, by step: Int, among shown: [CardKind]) {
        guard let from = shown.firstIndex(of: kind), shown.indices.contains(from + step),
              let i = cards.firstIndex(where: { $0.kind == kind }),
              let j = cards.firstIndex(where: { $0.kind == shown[from + step] }) else { return }
        var moved = cards
        moved.insert(moved.remove(at: i), at: j)
        cards = moved
    }

    var hidden: [CardKind] { CardKind.allCases.filter { kind in !cards.contains { $0.kind == kind } } }
}

/// Ready-made sets of cards.
enum CardLayout: String, CaseIterable, Identifiable {
    case simple, detailed, outdoor

    var id: String { rawValue }
    var name: String { rawValue.capitalized }

    var about: String {
        switch self {
        case .simple: "Warnings, the coming days and a few figures."
        case .detailed: "Charts, radar, air, sun and moon."
        case .outdoor: "Rain, wind, UV, pollen and the best time to go out."
        }
    }

    var cards: [CardSettings] {
        func card(_ kind: CardKind, style: CardStyle? = nil, tile: Bool = false) -> CardSettings {
            var card = CardSettings(kind)
            if let style { card.style = style }
            card.tile = tile
            return card
        }
        return switch self {
        case .simple: [card(.alerts), card(.daily), card(.dataGrid)]
        case .detailed:
            [card(.alerts), card(.rain), card(.temperature, style: .chart), card(.daily), card(.precipitation),
             card(.wind), card(.uv, tile: true), card(.humidity, tile: true), card(.pressure, tile: true),
             card(.airQuality, tile: true), card(.sun), card(.moon)]
        case .outdoor:
            [card(.alerts), card(.rain), card(.wind), card(.uv, tile: true), card(.airQuality, tile: true),
             card(.pollen), card(.activities), card(.daily), card(.sun)]
        }
    }
}
