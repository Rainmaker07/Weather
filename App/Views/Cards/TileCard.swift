import SwiftUI

/// A small square card: a title, one big value, a small picture and a line under it.
/// Two of them share a row on the Today screen.
struct TileCard: View {
    @Environment(WeatherStore.self) private var store
    @Environment(RecordStore.self) private var records
    @Environment(\.cardColor) private var cardColor
    var card: CardSettings
    var forecast: Forecast
    var edit: (() -> Void)?

    var body: some View {
        VStack(alignment: .leading, spacing: 8) {
            HStack(spacing: 6) {
                Label(title, systemImage: card.kind.icon)
                    .font(.footnote.weight(.semibold)).foregroundStyle(Palette.muted)
                    .lineLimit(1).minimumScaleFactor(0.7)
                Spacer(minLength: 0)
                if let edit {
                    Button(action: edit) {
                        Image(systemName: "slider.horizontal.3").font(.footnote).foregroundStyle(Palette.muted)
                            .frame(width: 28, height: 24, alignment: .trailing)
                    }
                    .accessibilityLabel("Settings for \(card.kind.title)")
                }
            }
            content
        }
        .padding(14)
        // Fills the row, so two tiles side by side are the same height.
        .frame(maxWidth: .infinity, maxHeight: .infinity, alignment: .topLeading)
        .background(cardColor, in: RoundedRectangle(cornerRadius: 20, style: .continuous))
    }

    private var title: String {
        switch card.kind {
        case .sun: forecast.sunTile(at: store.place)?.name ?? card.kind.title
        case .uv: "UV"
        default: card.kind.title
        }
    }

    @ViewBuilder
    private var content: some View {
        let c = forecast.current
        switch card.kind {
        case .temperature:
            let feels = card.temperature == .feelsLike
            let shown = feels ? c.feelsLike : c.temperature
            let today = forecast.upcomingDays().first
            big(shown.degrees)
            picture { Scale(colors: [-5, 5, 15, 25, 32].map { Palette.warmth($0) }, position: (shown + 5) / 37) }
            if card.temperature == .both {
                note("Feels like \(c.feelsLike.degrees)")
            } else if let today {
                note("High \(today.high.degrees), low \(today.low.degrees)")
            }
        case .precipitation:
            big(Readings.millimetres(forecast.rainNextDay()))
            picture {
                Image(systemName: forecast.rainNextDay() >= 0.1 ? "drop.fill" : "drop")
                    .font(.system(size: 32)).foregroundStyle(.cyan)
            }
            note("Next 24 h. Last hour: \(forecast.rainLastHour().map(Readings.millimetres) ?? "–")")
        case .wind:
            big("\(Int(c.windSpeed.rounded()))", unit: "km/h")
            picture {
                Image(systemName: "location.north.fill").font(.system(size: 32)).foregroundStyle(Palette.mint)
                    .rotationEffect(.degrees(c.windDirection + 180))
            }
            note("From \(Conditions.compass(c.windDirection)), gusts \(Int(c.windGusts.rounded()))")
        case .uv:
            if let uv = c.uv {
                big("\(Int(uv.rounded()))")
                word(Conditions.uv(uv), Palette.uv(uv))
                picture { Scale(colors: [0, 3, 6, 8, 11].map { Palette.uv($0) }, position: uv / 11) }
                note(forecast.sunProtectionEnds().map { "Protect until \(forecast.clock($0))" } ?? "No protection needed")
            } else {
                NoValue()
            }
        case .humidity:
            big("\(Int(c.humidity.rounded()))%")
            picture { Scale(colors: [Palette.sand, Palette.mint, .blue], position: c.humidity / 100) }
            note(Readings.comfort(dewPoint: forecast.dewPoint, humidity: c.humidity))
        case .pressure:
            if let pressure = c.pressure {
                big("\(Int(pressure.rounded()))", unit: "hPa")
                picture { Scale(colors: [Palette.panel, Palette.mint], position: (pressure - 970) / 80) }
                note(forecast.pressureDifference().map(Readings.pressureChange) ?? "–")
            } else {
                NoValue()
            }
        case .cloudCover:
            if let cover = c.cloudCover {
                big("\(Int(cover.rounded()))%")
                picture { Image(systemName: "cloud.fill").font(.system(size: 32)).foregroundStyle(Palette.muted) }
                note(Readings.sky(cloudCover: cover))
            } else {
                NoValue()
            }
        case .visibility:
            if let metres = c.visibility {
                big(Readings.kilometres(metres))
                picture { Image(systemName: "eye.fill").font(.system(size: 32)).foregroundStyle(Palette.mint) }
                note(Readings.view(metres: metres))
            } else {
                NoValue()
            }
        case .airQuality:
            if let index = forecast.airQualityIndex {
                big("\(index)")
                word(Conditions.airQuality(index), AirQualityCard.colors[min(index / 20, 5)])
                picture { Scale(colors: AirQualityCard.colors, position: Double(index) / 120) }
                note(Conditions.airAdvice(index), lines: 4)
            } else {
                NoValue()
            }
        case .pollen:
            pollen
        case .sun:
            if let place = store.place, let sun = forecast.sunTile(at: place) {
                SunArc(fraction: sun.fraction).frame(height: 56)
                big(sun.time)
                note(sun.other)
            }
        case .moon:
            if let place = store.place {
                let now = Date.now
                let angle = Sky.phaseAngle(now)
                let times = Sky.moonTimes(after: now, lat: place.latitude, lon: place.longitude)
                MoonDisc(angle: angle, southern: place.latitude < 0).frame(width: 64, height: 64)
                    .frame(maxWidth: .infinity)
                Text(Sky.phaseName(angle)).font(.system(.headline, design: .rounded, weight: .heavy))
                    .lineLimit(1).minimumScaleFactor(0.7)
                // Whichever comes first.
                if let set = times.set, set < (times.rise ?? .distantFuture) {
                    note("Moonset: \(forecast.when(set))")
                } else {
                    note("Moonrise: \(forecast.when(times.rise))")
                }
            }
        case .tides:
            FetchedContent(state: records.tides, nothing: "Only near the coast.") { tides in
                if let level = tides.now() {
                    VStack(alignment: .leading, spacing: 8) {
                        big(level.height.formatted(.number.precision(.fractionLength(1))), unit: "m")
                        picture {
                            Image(systemName: level.rising ? "arrow.up.circle.fill" : "arrow.down.circle.fill")
                                .font(.system(size: 32)).foregroundStyle(.cyan)
                        }
                        let next = tides.turns.first { $0.date > .now }
                        note((level.rising ? "Rising" : "Falling")
                             + (next.map { ". \($0.isHigh ? "High" : "Low") at \(forecast.clock($0.date))" } ?? ""))
                    }
                }
            }
        case .stargazing:
            if let place = store.place {
                if let tonight = StargazingCard(forecast: forecast, place: place, compact: true).tonight() {
                    big(ActivityRules.rating(tonight.score))
                    picture {
                        Image(systemName: "moon.stars.fill").foregroundStyle(.white)
                            .frame(width: 40, height: 40).background(.purple, in: Circle())
                    }
                    note("Best time \(forecast.clock(tonight.time))")
                } else {
                    note("It doesn’t get dark enough tonight.", lines: 3)
                }
            }
        case .alerts, .rain, .hourly, .daily, .monthly, .history, .activities, .photography, .dataGrid:
            EmptyView()  // These have no small form.
        }
    }

    @ViewBuilder
    private var pollen: some View {
        let rows: [(kind: PollenKind, level: PollenLevel)] = PollenKind.allCases.compactMap { kind in
            forecast.pollen?.amount(kind).map { (kind, PollenLevel(grains: $0, kind: kind)) }
        }
        if let highest = rows.map(\.level).max() {
            big(highest.name)
            VStack(spacing: 6) {
                ForEach(rows, id: \.kind) { row in
                    HStack(spacing: 3) {
                        Text(row.kind.name).font(.footnote)
                        Spacer(minLength: 4)
                        ForEach(1...5, id: \.self) { dot in
                            Circle()
                                .fill(dot <= row.level.rawValue ? AirQualityCard.colors[min(row.level.rawValue, 5)]
                                                                : Palette.track)
                                .frame(width: 10, height: 10)
                        }
                    }
                    .accessibilityElement(children: .ignore)
                    .accessibilityLabel("\(row.kind.name) pollen, \(row.level.name)")
                }
            }
        } else {
            note("No pollen data for this place.", lines: 3)
        }
    }

    private func big(_ value: String, unit: String? = nil) -> some View {
        HStack(alignment: .firstTextBaseline, spacing: 4) {
            Text(value).font(.system(size: 34, weight: .heavy, design: .rounded))
            if let unit { Text(unit).font(.subheadline.weight(.semibold)) }
        }
        .lineLimit(1).minimumScaleFactor(0.5)
    }

    private func word(_ text: String, _ color: Color) -> some View {
        Text(text).font(.system(.headline, design: .rounded)).foregroundStyle(color)
    }

    private func picture<Content: View>(@ViewBuilder _ content: () -> Content) -> some View {
        content().frame(maxWidth: .infinity, minHeight: 42).accessibilityHidden(true)
    }

    private func note(_ text: String, lines: Int = 2) -> some View {
        Text(text).font(.footnote).lineLimit(lines).fixedSize(horizontal: false, vertical: true)
    }
}
