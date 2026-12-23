import SwiftUI

/// A large value with a line or two under it.
struct Headline: View {
    var value: String
    var note: String
    var compact: Bool

    var body: some View {
        if compact {
            HStack(alignment: .firstTextBaseline, spacing: 10) {
                Text(value).font(.system(.title2, design: .rounded, weight: .heavy))
                Text(note).font(.subheadline)
                Spacer(minLength: 0)
            }
        } else {
            VStack(alignment: .leading, spacing: 4) {
                Text(value).font(.system(size: 44, weight: .heavy, design: .rounded))
                    .lineLimit(1).minimumScaleFactor(0.5)
                Text(note)
            }
            .frame(maxWidth: .infinity, alignment: .leading)
        }
    }
}

/// A colour scale with a dot at `position` (0 to 1).
struct Scale: View {
    var colors: [Color]
    var position: Double

    var body: some View {
        GeometryReader { area in
            ZStack(alignment: .leading) {
                Capsule().fill(LinearGradient(colors: colors, startPoint: .leading, endPoint: .trailing))
                Circle().fill(Palette.foam).overlay(Circle().stroke(Palette.ink, lineWidth: 3))
                    .frame(width: 18, height: 18)
                    .offset(x: (area.size.width - 18) * min(max(position, 0), 1))
            }
        }
        .frame(height: 10).padding(.vertical, 4)
        .accessibilityHidden(true)
    }
}

/// Label on the left, value on the right.
private struct Rows: View {
    var rows: [(String, String)]
    var body: some View {
        VStack(spacing: 6) {
            ForEach(rows, id: \.0) { row in
                HStack {
                    Text(row.0).foregroundStyle(Palette.muted)
                    Spacer(minLength: 8)
                    Text(row.1).font(.system(.body, design: .rounded, weight: .bold))
                }
                .accessibilityElement(children: .combine)
            }
        }
    }
}

struct TemperatureDetails: View {
    var forecast: Forecast
    var card: CardSettings

    var body: some View {
        let c = forecast.current
        let sentence = Readings.feeling(actual: c.temperature, feelsLike: c.feelsLike)
        switch card.temperature {
        case .actual: Headline(value: c.temperature.degrees, note: sentence, compact: card.compact)
        case .feelsLike: Headline(value: c.feelsLike.degrees, note: sentence, compact: card.compact)
        case .both:
            VStack(alignment: .leading, spacing: 6) {
                HStack(alignment: .firstTextBaseline, spacing: 24) {
                    number(c.temperature, "Actual")
                    number(c.feelsLike, "Feels like")
                }
                if !card.compact { Text(sentence) }
            }
        }
    }

    private func number(_ value: Double, _ label: String) -> some View {
        VStack(alignment: .leading) {
            Text(value.degrees).font(.system(size: card.compact ? 28 : 44, weight: .heavy, design: .rounded))
            Text(label).font(.footnote).foregroundStyle(Palette.muted)
        }
        .accessibilityElement(children: .combine)
    }
}

struct PrecipitationDetails: View {
    var forecast: Forecast
    var card: CardSettings

    var body: some View {
        let last = forecast.rainLastHour().map(Readings.millimetres) ?? "–"
        let next = Readings.millimetres(forecast.rainNextDay())
        Headline(value: "\(last) in last hr", note: "\(next) expected in next 24h.", compact: card.compact)
    }
}

struct WindDetails: View {
    var forecast: Forecast
    var card: CardSettings

    var body: some View {
        let c = forecast.current
        let speed = Int(c.windSpeed.rounded()), gusts = Int(c.windGusts.rounded())
        let direction = "\(Int(c.windDirection.rounded()))° \(Conditions.compass(c.windDirection))"
        if card.compact {
            Headline(value: "\(speed) km/h", note: "\(Conditions.compass(c.windDirection)), gusts \(gusts)", compact: true)
        } else {
            HStack(spacing: 16) {
                Rows(rows: [("Wind", "\(speed) km/h"), ("Gusts", "\(gusts) km/h"), ("Direction", direction)])
                Compass(direction: c.windDirection, speed: speed)
            }
        }
    }
}

/// The arrow points the way the wind is blowing.
private struct Compass: View {
    var direction: Double
    var speed: Int

    var body: some View {
        ZStack {
            Circle().stroke(Palette.panel, lineWidth: 6)
            ForEach(Array(["N", "E", "S", "W"].enumerated()), id: \.offset) { i, name in
                Text(name).font(.caption2.bold()).foregroundStyle(Palette.muted)
                    .offset(y: -42)
                    .rotationEffect(.degrees(Double(i) * 90))
            }
            Image(systemName: "arrowtriangle.up.fill").foregroundStyle(Palette.mint)
                .offset(y: -27)
                .rotationEffect(.degrees(direction + 180))
            VStack(spacing: 0) {
                Text("\(speed)").font(.system(.title2, design: .rounded, weight: .heavy))
                Text("km/h").font(.caption2)
            }
        }
        .frame(width: 112, height: 112)
        .accessibilityHidden(true)
    }
}

struct UVDetails: View {
    var forecast: Forecast
    var card: CardSettings

    var body: some View {
        if let uv = forecast.current.uv {
            let advice = forecast.sunProtectionEnds().map { "Use sun protection until \(forecast.clock($0))." }
                ?? "No sun protection needed for the rest of today."
            VStack(alignment: .leading, spacing: 6) {
                HStack(alignment: .firstTextBaseline, spacing: 10) {
                    Text("\(Int(uv.rounded()))")
                        .font(.system(size: card.compact ? 28 : 44, weight: .heavy, design: .rounded))
                    Text("\(Conditions.uv(uv)).").font(.system(.title3, design: .rounded, weight: .bold))
                        .foregroundStyle(Palette.uv(uv))
                }
                if !card.compact { Text(advice) }
                Scale(colors: [0, 3, 6, 8, 11].map { Palette.uv($0) }, position: uv / 11)
            }
        } else {
            NoValue()
        }
    }
}

struct HumidityDetails: View {
    var forecast: Forecast
    var card: CardSettings

    var body: some View {
        let humidity = forecast.current.humidity
        let dew = forecast.dewPoint
        VStack(alignment: .leading, spacing: 6) {
            Headline(value: "\(Int(humidity.rounded()))%", note: Readings.comfort(dewPoint: dew, humidity: humidity),
                     compact: card.compact)
            if !card.compact {
                Text("The dew point is \(dew.degrees) right now.").foregroundStyle(Palette.muted)
                Scale(colors: [Palette.sand, Palette.mint, Color.blue], position: humidity / 100)
            }
        }
    }
}

struct PressureDetails: View {
    var forecast: Forecast
    var card: CardSettings

    var body: some View {
        if let pressure = forecast.current.pressure {
            let change = forecast.pressureDifference().map(Readings.pressureChange) ?? "–"
            let low = forecast.upcomingHours().compactMap(\.pressure).min()
            if card.compact {
                Headline(value: "\(Int(pressure.rounded())) hPa", note: change, compact: true)
            } else {
                HStack(spacing: 16) {
                    Rows(rows: [("Pressure", "\(Int(pressure.rounded())) hPa"), ("Change", change),
                                ("Low (24h)", low.map { "\(Int($0.rounded())) hPa" } ?? "–")])
                    Dial(position: (pressure - 970) / 80)
                }
            }
        } else {
            NoValue()
        }
    }
}

/// Three quarters of a ring, from Low to High.
private struct Dial: View {
    var position: Double

    var body: some View {
        let filled = 0.75 * min(max(position, 0), 1)
        ZStack {
            Circle().trim(from: 0, to: 0.75)
                .stroke(Palette.panel, style: StrokeStyle(lineWidth: 8, lineCap: .round)).rotationEffect(.degrees(135))
            Circle().trim(from: max(filled - 0.02, 0), to: filled + 0.02)
                .stroke(Palette.mint, style: StrokeStyle(lineWidth: 10, lineCap: .round)).rotationEffect(.degrees(135))
            HStack(spacing: 24) { Text("Low"); Text("High") }.font(.caption2).offset(y: 42)
        }
        .frame(width: 96, height: 96).padding(.bottom, 6)
        .accessibilityHidden(true)
    }
}

struct CloudDetails: View {
    var forecast: Forecast
    var card: CardSettings

    var body: some View {
        if let cover = forecast.current.cloudCover {
            Headline(value: "\(Int(cover.rounded()))%", note: Readings.sky(cloudCover: cover), compact: card.compact)
        } else {
            NoValue()
        }
    }
}

struct VisibilityDetails: View {
    var forecast: Forecast
    var card: CardSettings

    var body: some View {
        if let metres = forecast.current.visibility {
            Headline(value: Readings.kilometres(metres), note: Readings.view(metres: metres), compact: card.compact)
        } else {
            NoValue()
        }
    }
}

struct NoValue: View {
    var body: some View { Text("Not available from this source.").foregroundStyle(Palette.muted) }
}

/// The "Icons" style: the next three parts of the day.
struct DayPartsCard: View {
    var forecast: Forecast
    var card: CardSettings

    var body: some View {
        HStack(alignment: .top) {
            ForEach(forecast.dayParts()) { part in
                VStack(spacing: card.compact ? 2 : 6) {
                    Text(part.name).font(.footnote).foregroundStyle(Palette.muted)
                    symbol(part)
                    ForEach(Array(lines(part).enumerated()), id: \.offset) { i, line in
                        Text(line).font(i == 0 ? .system(card.compact ? .headline : .title3, design: .rounded, weight: .bold)
                                       : .footnote)
                    }
                }
                .frame(maxWidth: .infinity)
                .accessibilityElement(children: .combine)
            }
        }
    }

    @ViewBuilder
    private func symbol(_ part: DayPart) -> some View {
        let font = Font.system(size: card.compact ? 22 : 34)
        Group {
            switch card.kind {
            case .precipitation:
                Image(systemName: part.precipitation >= 0.1 ? "drop.fill" : "drop").foregroundStyle(.cyan)
            case .wind:
                Image(systemName: "location.north.fill").foregroundStyle(Palette.mint)
                    .rotationEffect(.degrees((part.windDirection ?? 0) + 180))
                    .accessibilityLabel("From \(Conditions.compass(part.windDirection ?? 0))")
            case .uv:
                Image(systemName: "sun.max.fill").foregroundStyle(Palette.uv(part.highest(\.uv) ?? 0))
            default:
                WeatherSymbol(code: part.code, isDay: part.isDay)
            }
        }
        .font(font).frame(height: card.compact ? 26 : 40)
    }

    private func lines(_ part: DayPart) -> [String] {
        switch card.kind {
        case .precipitation:
            let amount = Readings.millimetres(part.precipitation)
            return card.showProbability ? [amount, "\(part.probability)%"] : [amount]
        case .wind:
            let speed = part.average(\.windSpeed).map { "\(Int($0.rounded())) km/h" } ?? "–"
            guard card.showGusts, let gust = part.highest(\.windGusts) else { return [speed] }
            return [speed, "\(Int(gust.rounded())) gust"]
        case .uv:
            guard let uv = part.highest(\.uv) else { return ["–"] }
            return ["\(Int(uv.rounded()))", Conditions.uv(uv)]
        default:
            let actual = part.average { $0.temperature }?.degrees ?? "–"
            let feels = part.average(\.feelsLike)?.degrees ?? "–"
            switch card.temperature {
            case .actual: return [actual]
            case .feelsLike: return [feels]
            case .both: return [actual, "Feels \(feels)"]
            }
        }
    }
}

struct DataGridCard: View {
    var forecast: Forecast
    var card: CardSettings

    var body: some View {
        if card.points.isEmpty {
            Text("Choose what to show in this card’s settings.").foregroundStyle(Palette.muted)
        }
        LazyVGrid(columns: Array(repeating: GridItem(.flexible(), alignment: .leading), count: card.compact ? 3 : 2),
                  alignment: .leading, spacing: card.compact ? 8 : 14) {
            ForEach(card.points) { point in
                VStack(alignment: .leading, spacing: 2) {
                    Text(point.title).font(card.compact ? .caption : .subheadline).foregroundStyle(Palette.muted)
                    Text(point.value(forecast))
                        .font(.system(card.compact ? .subheadline : .title3, design: .rounded, weight: .bold))
                        .lineLimit(1).minimumScaleFactor(0.6)
                }
                .accessibilityElement(children: .combine)
            }
        }
    }
}

struct HourlyCard: View {
    var forecast: Forecast
    var compact: Bool

    var body: some View {
        let now = Date.now
        let current = forecast.current
        ScrollView(.horizontal, showsIndicators: false) {
            HStack(spacing: compact ? 16 : 20) {
                ForEach(forecast.upcomingHours(from: now)) { hour in
                    // "Now" shows the current reading, so it always agrees with the top of the screen.
                    let isNow = hour.start <= now
                    VStack(spacing: compact ? 3 : 6) {
                        Text(isNow ? "Now" : forecast.clock(hour.start)).font(.subheadline)
                        WeatherSymbol(code: isNow ? current.code : hour.code, isDay: isNow ? current.isDay : hour.isDay)
                            .font(compact ? .body : .title2).frame(height: compact ? 22 : 30)
                        Text((isNow ? current.temperature : hour.temperature).degrees)
                            .font(.system(.headline, design: .rounded))
                        if !compact {
                            Text("\(hour.probability)%").font(.footnote).foregroundStyle(Palette.mint)
                                .accessibilityLabel("\(hour.probability) percent chance of rain or snow")
                        }
                    }
                    .accessibilityElement(children: .combine)
                }
            }
        }
    }
}
