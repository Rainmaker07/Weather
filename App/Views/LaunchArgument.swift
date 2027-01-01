import Foundation

/// The build's screenshots open the app on particular screens. None of this is in the TestFlight build.
enum LaunchArgument {
    static func isSet(_ name: String) -> Bool {
        #if DEBUG
        ProcessInfo.processInfo.arguments.contains(name)
        #else
        false
        #endif
    }

    static func value(_ name: String) -> String? {
        #if DEBUG
        let arguments = ProcessInfo.processInfo.arguments
        guard let i = arguments.firstIndex(of: name), arguments.indices.contains(i + 1) else { return nil }
        return arguments[i + 1]
        #else
        nil
        #endif
    }

    /// --detail day, chart or the name of a card.
    static var detail: DetailRoute? {
        switch value("--detail") {
        case "day": .day(Calendar.current.startOfDay(for: .now.addingTimeInterval(86400)))
        case "chart": .chart(.temperature)
        case let name?: CardKind(rawValue: name).map { .card($0) }
        case nil: nil
        }
    }

    /// --cards details:wind,uv shows these cards and nothing above them.
    static var cards: [CardSettings]? {
        guard let parts = value("--cards")?.split(separator: ":"), parts.count == 2 else { return nil }
        return parts[1].split(separator: ",").compactMap { CardKind(rawValue: String($0)) }.map {
            var card = CardSettings($0)
            card.style = CardStyle(rawValue: String(parts[0])) ?? .details
            card.compact = parts[0] == "compact"
            card.tile = parts[0] == "tile"
            card.temperature = .both
            card.alwaysShow = true
            return card
        }
    }

    /// -still YES keeps the background from moving.
    static var isStill: Bool {
        #if DEBUG
        UserDefaults.standard.bool(forKey: "still")
        #else
        false
        #endif
    }
}
