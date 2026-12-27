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
        return WeatherEntry(date: .now, content: WidgetContent(place: found.name, forecast: found.forecast, date: .now))
    }

    func timeline(for configuration: WeatherIntent, in context: Context) async -> Timeline<WeatherEntry> {
        let found = await load(configuration)
        let now = Date.now
        // Now and then each full hour, so that the widget moves on even if iOS doesn't ask again.
        let hour = Calendar.current.dateInterval(of: .hour, for: now)?.start ?? now
        let dates = [now] + (1...5).map { hour.addingTimeInterval(Double($0) * 3600) }
        let entries = dates.map { date in
            WeatherEntry(date: date, content: WidgetContent(place: found.name,
                                                            forecast: found.forecast?.broughtUpToDate(at: date), date: date))
        }
        return Timeline(entries: entries, policy: .after(now.addingTimeInterval(found.forecast == nil ? 900 : 1800)))
    }

    /// What the app saved if that is fresh enough, else a new forecast.
    private func load(_ configuration: WeatherIntent) async -> (name: String, forecast: Forecast?) {
        let saved = Snapshot.load()
        let chosen = configuration.place.flatMap { entity in
            saved?.places.first { "\($0.queryLatitude),\($0.queryLongitude)" == entity.id }
        }
        guard let place = chosen ?? saved?.place else { return ("Petrichor", nil) }
        let own = saved.flatMap { $0.place.isSameSpot(as: place) ? $0.forecast : nil }
        if let own, Date.now.timeIntervalSince(own.fetchedAt) < 1800 { return (place.name, own) }
        guard let base = try? await OpenMeteo.forecast(for: place) else { return (place.name, own) }
        let choices = saved?.choices ?? SourceChoices()
        let data = await Sources.fetch(choices.extra, for: place, timeZone: base.timeZone)
        return (place.name, base.applying(choices, data))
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
