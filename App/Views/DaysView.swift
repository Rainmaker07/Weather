import SwiftUI

struct DaysView: View {
    @Environment(WeatherStore.self) private var store

    var body: some View {
        ScrollView {
            VStack(alignment: .leading, spacing: 12) {
                Text("Ten days").font(.system(.largeTitle, design: .rounded, weight: .heavy))
                if let forecast = store.forecast {
                    let days = forecast.upcomingDays()
                    let low = days.map(\.low).min() ?? 0
                    let high = max(days.map(\.high).max() ?? 1, low + 1)
                    if let problem = store.problem { Label(problem, systemImage: "wifi.slash").panel() }
                    VStack(spacing: 0) {
                        ForEach(days) { day in
                            row(day, forecast, low, high)
                            if day.id != days.last?.id { Divider().overlay(Palette.panel) }
                        }
                    }
                    .padding(.horizontal, 16).padding(.vertical, 4)
                    .background(Palette.deep, in: RoundedRectangle(cornerRadius: 20, style: .continuous))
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

    private func row(_ day: Forecast.Day, _ forecast: Forecast, _ low: Double, _ high: Double) -> some View {
        var calendar = Calendar.current
        calendar.timeZone = forecast.timeZone
        let name = calendar.isDateInToday(day.date) ? "Today" : forecast.weekday(day.date)
        return HStack(spacing: 10) {
            Text(name).font(.system(.headline, design: .rounded)).frame(width: 54, alignment: .leading)
            WeatherSymbol(code: day.code).font(.title3).frame(width: 30)
            Text(day.probability.map { "\($0)%" } ?? "–").font(.subheadline).foregroundStyle(Palette.mint)
                .frame(width: 44, alignment: .leading)
            Text(day.low.degrees).foregroundStyle(Palette.muted).frame(width: 36, alignment: .trailing)
            GeometryReader { box in
                let unit = box.size.width / (high - low)
                Capsule().fill(Palette.panel)
                Capsule().fill(day.high <= 3 ? Palette.foam : Palette.mint)
                    .frame(width: max((day.high - day.low) * unit, 8))
                    .offset(x: (day.low - low) * unit)
            }
            .frame(height: 8).accessibilityHidden(true)
            Text(day.high.degrees).fontWeight(.bold).frame(width: 36, alignment: .trailing)
        }
        .lineLimit(1).minimumScaleFactor(0.6)
        .frame(minHeight: 50)
        .accessibilityElement(children: .ignore)
        .accessibilityLabel("\(name), \(Conditions.text(day.code)), low \(day.low.degrees), high \(day.high.degrees)" + (day.probability.map { ", \($0) percent chance of rain or snow" } ?? ""))
    }
}
