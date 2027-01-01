import AppIntents
import SwiftUI
import WidgetKit

@main
struct PetrichorWidgets: WidgetBundle {
    var body: some Widget { WeatherWidget() }
}

/// One of the places saved in the app, as a choice in the widget's settings.
struct PlaceEntity: AppEntity {
    static var typeDisplayRepresentation: TypeDisplayRepresentation = "Place"
    static var defaultQuery = PlaceQuery()

    var id: String
    var name: String
    var detail: String

    var displayRepresentation: DisplayRepresentation { DisplayRepresentation(title: "\(name)", subtitle: "\(detail)") }

    init(_ place: Place) {
        id = "\(place.queryLatitude),\(place.queryLongitude)"
        name = place.name
        detail = place.detail
    }
}

struct PlaceQuery: EntityQuery {
    func entities(for identifiers: [String]) async throws -> [PlaceEntity] {
        try await suggestedEntities().filter { identifiers.contains($0.id) }
    }

    func suggestedEntities() async throws -> [PlaceEntity] {
        (Snapshot.load()?.places ?? []).map(PlaceEntity.init)
    }
}

struct WeatherIntent: WidgetConfigurationIntent {
    static var title: LocalizedStringResource = "Weather"
    static var description = IntentDescription("Leave the place empty to show the one on screen in the app.")

    @Parameter(title: "Place")
    var place: PlaceEntity?
}

struct WeatherEntry: TimelineEntry {
    var date: Date
    var content: WidgetContent
}

struct Provider: AppIntentTimelineProvider {
    func placeholder(in context: Context) -> WeatherEntry {
        WeatherEntry(date: .now, content: WidgetContent(place: "Petrichor", forecast: nil, date: .now))
    }

    func snapshot(for configuration: WeatherIntent, in context: Context) async -> WeatherEntry {
        let found = await load(configuration)
        return WeatherEntry(date: .now, content: content(found, found.forecast, .now))
    }

    private func content(_ found: Found, _ forecast: Forecast?, _ date: Date) -> WidgetContent {
        WidgetContent(place: found.name ?? "Petrichor", forecast: forecast, date: date, isSetUp: found.name != nil)
    }

    func timeline(for configuration: WeatherIntent, in context: Context) async -> Timeline<WeatherEntry> {
        let found = await load(configuration)
        let now = Date.now
        // Now and then each full hour, so that the widget moves on even if iOS doesn't ask again.
        let hour = Calendar.current.dateInterval(of: .hour, for: now)?.start ?? now
        let dates = [now] + (1...5).map { hour.addingTimeInterval(Double($0) * 3600) }
        let entries = dates.map { date in
            WeatherEntry(date: date, content: content(found, found.forecast?.broughtUpToDate(at: date), date))
        }
        return Timeline(entries: entries, policy: .after(now.addingTimeInterval(found.forecast == nil ? 900 : 1800)))
    }

    /// The name is nil until the app has saved a place.
    private typealias Found = (name: String?, forecast: Forecast?)

    /// What is already there if that is fresh enough, else a new forecast.
    private func load(_ configuration: WeatherIntent) async -> Found {
        let saved = Snapshot.load()
        let chosen = configuration.place.flatMap { entity in
            saved?.places.first { "\($0.queryLatitude),\($0.queryLongitude)" == entity.id }
        }
        guard let place = chosen ?? saved?.place else { return (nil, nil) }
        // Each place's last answer is kept, for when there is no connection.
        let key = "widget \(place.queryLatitude),\(place.queryLongitude)"
        let kept = SharedStore.read(key).flatMap { try? JSONDecoder().decode(Forecast.self, from: $0) }
        let app = saved.flatMap { $0.place.isSameSpot(as: place) ? $0.forecast : nil }
        let own = [app, kept].compactMap { $0 }.max { $0.fetchedAt < $1.fetchedAt }
        if let own, Date.now.timeIntervalSince(own.fetchedAt) < 1800 { return (place.name, own) }
        guard let base = try? await OpenMeteo.forecast(for: place) else { return (place.name, own) }
        let choices = saved?.choices ?? SourceChoices()
        let data = await Sources.fetch(choices.extra, for: place, timeZone: base.timeZone)
        let fresh = base.applying(choices, data)
        if let encoded = try? JSONEncoder().encode(Snapshot.trimmed(fresh)) { SharedStore.write(encoded, key) }
        return (place.name, fresh)
    }
}

struct WeatherWidgetView: View {
    @Environment(\.widgetFamily) private var family
    var entry: WeatherEntry

    var body: some View {
        Group {
            switch family {
            case .systemMedium: MediumWidgetView(content: entry.content)
            case .accessoryCircular: CircularWidgetView(content: entry.content)
            case .accessoryRectangular: RectangularWidgetView(content: entry.content)
            case .accessoryInline: InlineWidgetView(content: entry.content)
            default: SmallWidgetView(content: entry.content)
            }
        }
        .foregroundStyle(Palette.foam)
        .containerBackground(for: .widget) {
            LinearGradient(colors: Palette.sky(entry.content.forecast?.current), startPoint: .top, endPoint: .bottom)
        }
    }
}

struct WeatherWidget: Widget {
    var body: some WidgetConfiguration {
        AppIntentConfiguration(kind: "weather", intent: WeatherIntent.self, provider: Provider()) {
            WeatherWidgetView(entry: $0)
        }
        .configurationDisplayName("Weather")
        .description("The weather now and in the coming hours.")
        .supportedFamilies([.systemSmall, .systemMedium, .accessoryCircular, .accessoryRectangular, .accessoryInline])
    }
}
