import SwiftUI

struct TodayView: View {
    @Environment(WeatherStore.self) private var store
    @Binding var isSearching: Bool

    var body: some View {
        ScrollView {
            VStack(spacing: 12) {
                HStack {
                    Label(store.place?.name ?? "", systemImage: store.place?.isCurrentLocation == true ? "location.fill" : "mappin")
                        .font(.system(.title3, design: .rounded, weight: .bold))
                    Spacer()
                    Button { isSearching = true } label: {
                        Image(systemName: "magnifyingglass").fontWeight(.bold).frame(width: 44, height: 44)
                            .background(Palette.ink, in: Circle())
                    }
                    .accessibilityLabel("Search places")
                }
                if let forecast = store.forecast {
                    content(forecast)
                } else {
                    NoForecastView()
                }
            }
            .padding(.horizontal, 16).padding(.bottom, 24)
        }
        .refreshable { await Task { await store.refresh() }.value }
        .background(LinearGradient(colors: Palette.sky(store.forecast?.current), startPoint: .top, endPoint: .bottom).ignoresSafeArea())
    }

    @ViewBuilder
    private func content(_ forecast: Forecast) -> some View {
        let now = Date.now
        let current = forecast.current
        let today = forecast.upcomingDays(from: now).first

        HStack(alignment: .center, spacing: 14) {
            Text(current.temperature.degrees).font(.system(size: 104, weight: .heavy, design: .rounded))
                .lineLimit(1).minimumScaleFactor(0.5)
            VStack(alignment: .leading, spacing: 2) {
                Text(Conditions.text(current.code)).font(.system(.title3, design: .rounded, weight: .bold))
                Text("Feels like \(current.feelsLike.degrees)")
                if let today { Text("High \(today.high.degrees), low \(today.low.degrees)") }
            }
            Spacer(minLength: 0)
        }
        .accessibilityElement(children: .combine)

        VStack(spacing: 6) {
            // Hidden from VoiceOver: the header above already names the condition.
            WeatherSymbol(code: current.code, isDay: current.isDay)
                .font(.system(size: 150)).frame(height: 200)
                .accessibilityHidden(true)
            Text("\(Conditions.compass(current.windDirection)) \(Int(current.windSpeed.rounded())) km/h, gusts \(Int(current.windGusts.rounded()))")
                .font(.system(.headline, design: .rounded))
        }

        Text(RainSummary.text(hours: forecast.hours, now: now, clock: forecast.clock))
            .font(.system(.title3, design: .rounded, weight: .bold)).foregroundStyle(Palette.ink)
            .panel(Palette.foam)

        if let problem = store.problem { Label(problem, systemImage: "wifi.slash").panel() }
        ForEach(forecast.notes ?? [], id: \.self) { Label($0, systemImage: "info.circle").font(.footnote).panel() }

        ScrollView(.horizontal, showsIndicators: false) {
            HStack(spacing: 20) {
                ForEach(forecast.upcomingHours(from: now)) { hour in
                    // "Now" shows the current reading, so it always agrees with the top of the screen.
                    let isNow = hour.start <= now
                    VStack(spacing: 6) {
                        Text(isNow ? "Now" : forecast.clock(hour.start)).font(.subheadline)
                        WeatherSymbol(code: isNow ? current.code : hour.code, isDay: isNow ? current.isDay : hour.isDay).font(.title2).frame(height: 30)
                        Text((isNow ? current.temperature : hour.temperature).degrees).font(.system(.headline, design: .rounded))
                        Text("\(hour.probability)%").font(.footnote).foregroundStyle(Palette.mint)
                            .accessibilityLabel("\(hour.probability) percent chance of rain or snow")
                    }
                    .accessibilityElement(children: .combine)
                }
            }
            .padding(16)
        }
        .background(Palette.deep, in: RoundedRectangle(cornerRadius: 20, style: .continuous))

        LazyVGrid(columns: [GridItem(.flexible(), spacing: 12), GridItem(.flexible())], spacing: 12) {
            tile("Humidity", "\(Int(current.humidity.rounded()))%", nil)
            if let air = forecast.airQualityIndex { tile("Air quality", "\(air)", Conditions.airQuality(air)) }
            if let uv = today?.uvIndex { tile("UV today", "\(Int(uv.rounded()))", Conditions.uv(uv)) }
            if let sunrise = today?.sunrise, let sunset = today?.sunset {
                tile("Sunset", forecast.clock(sunset), "Sunrise \(forecast.clock(sunrise))")
            }
        }

        VStack(spacing: 4) {
            if forecast.usesAppleWeather == true { AppleWeatherCredit() }
            Text("Updated \(forecast.fetchedAt.formatted(date: .abbreviated, time: .shortened))")
            Link("Forecast and air quality: Open-Meteo (CC BY 4.0)", destination: URL(string: "https://open-meteo.com/")!)
                .underline()
            if forecast.usesDWDStations == true {
                Link("Station data: Deutscher Wetterdienst, via Bright Sky", destination: URL(string: "https://brightsky.dev/")!)
                    .underline()
            }
        }
        .font(.footnote).padding(.top, 4)
    }

    private func tile(_ title: String, _ value: String, _ note: String?) -> some View {
        VStack(alignment: .leading, spacing: 2) {
            Text(title).font(.subheadline)
            Text(value).font(.system(.title2, design: .rounded, weight: .heavy))
            Text(note ?? " ").font(.subheadline).foregroundStyle(Palette.muted)
        }
        .panel().accessibilityElement(children: .combine)
    }
}
