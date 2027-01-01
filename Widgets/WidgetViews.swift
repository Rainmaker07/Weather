import SwiftUI

/// What a widget shows at one moment. The same views serve the app's screenshot gallery.
struct WidgetContent {
    var place: String
    var forecast: Forecast?
    var date: Date

    /// False until the app has been opened once.
    var isSetUp = true

    var day: Forecast.Day? { forecast?.upcomingDays(from: date).first }

    /// Said when the figures are over an hour old.
    var age: String? {
        guard let forecast, date.timeIntervalSince(forecast.fetchedAt) > 3600 else { return nil }
        return "Updated \(forecast.clock(forecast.fetchedAt))"
    }
}

/// Shown until the app has been opened once, or without a connection.
struct WidgetPlaceholder: View {
    var content: WidgetContent
    var body: some View {
        Text(content.isSetUp ? "No connection for \(content.place)." : "Open Petrichor once.")
            .font(.footnote).multilineTextAlignment(.center)
    }
}

struct SmallWidgetView: View {
    var content: WidgetContent

    var body: some View {
        if let forecast = content.forecast {
            let current = forecast.current
            VStack(alignment: .leading, spacing: 2) {
                Text(content.place).font(.caption.weight(.semibold)).lineLimit(1)
                Text(current.temperature.degrees).font(.system(size: 44, weight: .bold, design: .rounded))
                Spacer(minLength: 0)
                WeatherSymbol(code: current.code, isDay: current.isDay).font(.title3)
                Text(Conditions.text(current.code)).font(.caption).lineLimit(1).minimumScaleFactor(0.7)
                if let day = content.day {
                    Text("H \(day.high.degrees)  L \(day.low.degrees)").font(.caption.weight(.semibold))
                }
                if let age = content.age { Text(age).font(.caption2).opacity(0.7) }
            }
            .frame(maxWidth: .infinity, maxHeight: .infinity, alignment: .leading)
        } else {
            WidgetPlaceholder(content: content)
        }
    }
}

struct MediumWidgetView: View {
    var content: WidgetContent

    var body: some View {
        if let forecast = content.forecast {
            let hours = forecast.upcomingHours(from: content.date, count: 6).dropFirst()
            VStack(alignment: .leading, spacing: 6) {
                HStack(alignment: .firstTextBaseline) {
                    Text(forecast.current.temperature.degrees).font(.system(size: 34, weight: .bold, design: .rounded))
                    WeatherSymbol(code: forecast.current.code, isDay: forecast.current.isDay)
                    Spacer()
                    VStack(alignment: .trailing) {
                        Text(content.place).font(.caption.weight(.semibold)).lineLimit(1)
                        if let day = content.day { Text("H \(day.high.degrees)  L \(day.low.degrees)").font(.caption) }
                        if let age = content.age { Text(age).font(.caption2).opacity(0.7) }
                    }
                }
                Text(RainSummary.text(hours: forecast.hours, now: content.date, clock: forecast.clock))
                    .font(.caption).lineLimit(1).minimumScaleFactor(0.7)
                HStack {
                    ForEach(Array(hours)) { hour in
                        VStack(spacing: 3) {
                            Text(forecast.clock(hour.start)).font(.caption2).lineLimit(1).minimumScaleFactor(0.6)
                            WeatherSymbol(code: hour.code, isDay: hour.isDay).frame(height: 18)
                            Text(hour.temperature.degrees).font(.caption.weight(.bold))
                        }
                        .frame(maxWidth: .infinity)
                    }
                }
            }
        } else {
            WidgetPlaceholder(content: content)
        }
    }
}

/// Lock Screen, wide.
struct RectangularWidgetView: View {
    var content: WidgetContent

    var body: some View {
        if let forecast = content.forecast {
            VStack(alignment: .leading, spacing: 1) {
                HStack(spacing: 4) {
                    Image(systemName: Conditions.symbol(forecast.current.code, isDay: forecast.current.isDay))
                    Text("\(forecast.current.temperature.degrees) \(content.place)").lineLimit(1)
                }
                .font(.headline)
                Text(RainSummary.text(hours: forecast.hours, now: content.date, clock: forecast.clock))
                    .font(.caption).lineLimit(2)
            }
            .frame(maxWidth: .infinity, alignment: .leading)
        } else {
            WidgetPlaceholder(content: content)
        }
    }
}

/// Lock Screen, round: where the temperature stands between the day's low and high.
struct CircularWidgetView: View {
    var content: WidgetContent

    var body: some View {
        if let forecast = content.forecast, let day = content.day {
            let low = min(day.low, forecast.current.temperature)
            let high = max(day.high, forecast.current.temperature, low + 1)
            Gauge(value: forecast.current.temperature, in: low...high) {
                Image(systemName: Conditions.symbol(forecast.current.code, isDay: forecast.current.isDay))
            } currentValueLabel: {
                Text(forecast.current.temperature.degrees)
            } minimumValueLabel: {
                Text("\(Int(day.low.rounded()))")
            } maximumValueLabel: {
                Text("\(Int(day.high.rounded()))")
            }
            .gaugeStyle(.accessoryCircular)
        } else {
            Image(systemName: "cloud.sun")
        }
    }
}

/// The line above the Lock Screen's clock.
struct InlineWidgetView: View {
    var content: WidgetContent

    var body: some View {
        if let forecast = content.forecast {
            Label("\(forecast.current.temperature.degrees) \(Conditions.text(forecast.current.code))",
                  systemImage: Conditions.symbol(forecast.current.code, isDay: forecast.current.isDay))
        } else {
            Text("Petrichor")
        }
    }
}
