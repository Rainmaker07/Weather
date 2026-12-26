import SwiftUI

struct DaysView: View {
    @Environment(WeatherStore.self) private var store
    @Environment(CardStore.self) private var layout

    var body: some View {
        ScrollView {
            VStack(alignment: .leading, spacing: 12) {
                Text("Ten days").font(.system(.largeTitle, design: .rounded, weight: .heavy))
                if let forecast = store.forecast {
                    if let problem = store.problem { Label(problem, systemImage: "exclamationmark.circle").panel() }
                    // The same look as the daily card on Today, always with all the days.
                    DailyCard(forecast: forecast, card: layout.cards.first { $0.kind == .daily } ?? CardSettings(.daily),
                              count: 10)
                        .panel()
                    if forecast.usesAppleWeather == true {
                        AppleWeatherCredit().font(.footnote).frame(maxWidth: .infinity)
                    }
                } else {
                    NoForecastView()
                }
            }
            .padding(16)
        }
        .refreshable { await Task { await store.refresh() }.value }
        .background(Palette.ink.ignoresSafeArea())
    }
}
