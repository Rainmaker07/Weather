import Foundation
import Observation

/// The cards that can be put on the Today screen.
enum CardKind: String, Codable, CaseIterable, Identifiable {
    case temperature, hourly, precipitation, wind, uv, humidity, pressure, cloudCover, visibility, dataGrid

    var id: String { rawValue }

    var title: String {
        switch self {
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
        }
    }

    var icon: String {
        switch self {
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
        }
    }

    var styles: [CardStyle] {
        switch self {
        case .temperature, .precipitation, .wind, .uv: [.details, .chart, .icons]
        case .humidity, .pressure, .cloudCover, .visibility: [.details, .chart]
        case .hourly, .dataGrid: []
        }
    }
}

enum CardStyle: String, Codable, Identifiable {
    case details, chart, icons
    var id: String { rawValue }
    var name: String { rawValue.capitalized }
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
    var temperature = TemperatureShown.actual
    var showProbability = true
    var showGusts = true
    var showDewPoint = false
    /// What the data grid shows, in order.
    var points = DataPoint.standard

    var id: CardKind { kind }

    init(_ kind: CardKind) { self.kind = kind }

    // Settings saved by an earlier version may lack newer ones.
    init(from decoder: Decoder) throws {
        let values = try decoder.container(keyedBy: CodingKeys.self)
        self.init(try values.decode(CardKind.self, forKey: .kind))
        func read<T: Decodable>(_ key: CodingKeys, _ current: inout T) {
            if let found = try? values.decodeIfPresent(T.self, forKey: key) { current = found }
        }
        read(.style, &style); read(.compact, &compact); read(.temperature, &temperature)
        read(.showProbability, &showProbability); read(.showGusts, &showGusts)
        read(.showDewPoint, &showDewPoint); read(.points, &points)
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

    static let standard: [CardSettings] = [CardKind.temperature, .hourly, .precipitation, .wind, .dataGrid].map { CardSettings($0) }

    init() {
        saves = true
        cards = UserDefaults.standard.data(forKey: Self.key)
            .flatMap { try? JSONDecoder().decode([CardSettings].self, from: $0) } ?? Self.standard
    }

    #if DEBUG
    /// For screenshots: nothing is saved.
    init(sample: [CardSettings]) {
        saves = false
        cards = sample
    }
    #endif

    var hidden: [CardKind] { CardKind.allCases.filter { kind in !cards.contains { $0.kind == kind } } }
}
