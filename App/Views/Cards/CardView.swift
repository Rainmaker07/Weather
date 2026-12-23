import SwiftUI

/// One card: a title and, below it, the chosen look. `edit` is nil in the settings preview.
struct CardView: View {
    var card: CardSettings
    var forecast: Forecast
    var edit: (() -> Void)?
    var pick: ((HourValue) -> Void)?

    var body: some View {
        VStack(alignment: .leading, spacing: card.compact ? 8 : 12) {
            HStack {
                Label(card.kind.title, systemImage: card.kind.icon)
                    .font(.subheadline.weight(.semibold)).foregroundStyle(Palette.muted)
                Spacer()
                if let edit {
                    Button(action: edit) {
                        Image(systemName: "slider.horizontal.3").foregroundStyle(Palette.muted)
                            .frame(width: 44, height: 24, alignment: .trailing)
                    }
                    .accessibilityLabel("Settings for \(card.kind.title)")
                }
            }
            content
        }
        .panel()
    }

    @ViewBuilder
    private var content: some View {
        switch (card.kind, card.style) {
        case (.hourly, _): HourlyCard(forecast: forecast, card: card, pick: pick)
        case (.daily, _): DailyCard(forecast: forecast, card: card, count: card.dayCount)
        case (.airQuality, _): AirQualityCard(forecast: forecast, compact: card.compact)
        case (.pollen, _): PollenCard(forecast: forecast, compact: card.compact)
        case (.alerts, _): EmptyView()  // Drawn by AlertsCard, which has no panel.
        case (.dataGrid, _): DataGridCard(forecast: forecast, card: card)
        case (.temperature, .details): TemperatureDetails(forecast: forecast, card: card)
        case (.precipitation, .details): PrecipitationDetails(forecast: forecast, card: card)
        case (.wind, .details): WindDetails(forecast: forecast, card: card)
        case (.uv, .details): UVDetails(forecast: forecast, card: card)
        case (.humidity, .details): HumidityDetails(forecast: forecast, card: card)
        case (.pressure, .details): PressureDetails(forecast: forecast, card: card)
        case (.cloudCover, .details): CloudDetails(forecast: forecast, card: card)
        case (.visibility, .details): VisibilityDetails(forecast: forecast, card: card)
        case (_, .chart): CardChart(forecast: forecast, card: card)
        case (_, .icons): DayPartsCard(forecast: forecast, card: card)
        default: EmptyView()
        }
    }
}
