import Charts
import SwiftUI

/// The "Chart" style: the next 24 hours.
struct CardChart: View {
    var forecast: Forecast
    var card: CardSettings

    private struct Point: Identifiable {
        var time: Date
        var value: Double
        var id: Date { time }
    }

    var body: some View {
        let hours = forecast.upcomingHours()
        VStack(alignment: .leading, spacing: 6) {
            switch card.kind {
            case .temperature: temperature(hours)
            case .precipitation: precipitation(hours)
            case .wind: wind(hours)
            case .uv:
                let values = points(hours, \.uv)
                if let max = values.map(\.value).max() {
                    summary("MAX \(Int(max.rounded())) (\(Conditions.uv(max)))")
                    bars(values, top: Swift.max(max, 11)) { Palette.uv($0) }
                } else { NoValue() }
            case .humidity: humidity(hours)
            case .pressure:
                let values = points(hours, \.pressure)
                if let low = values.map(\.value).min(), let high = values.map(\.value).max() {
                    summary("MIN \(Int(low.rounded()))  MAX \(Int(high.rounded())) hPa")
                    chart {
                        ForEach(values) { LineMark(x: .value("Time", $0.time), y: .value("hPa", $0.value)) }
                            .foregroundStyle(Palette.mint)
                    }
                    .chartYScale(domain: (low - 3)...(high + 3))
                } else { NoValue() }
            case .cloudCover:
                let values = points(hours, \.cloudCover)
                if !values.isEmpty {
                    summary("AVG \(average(values))%")
                    bars(values, top: 100) { _ in Palette.muted }
                } else { NoValue() }
            case .visibility:
                let values = points(hours) { $0.visibility.map { $0 / 1000 } }
                if let low = values.map(\.value).min() {
                    summary("MIN \(Readings.kilometres(low * 1000))")
                    bars(values, top: values.map(\.value).max() ?? 10) { _ in Palette.mint }
                } else { NoValue() }
            case .alerts, .rain, .hourly, .daily, .airQuality, .pollen, .dataGrid,
                 .sun, .moon, .tides, .monthly, .history, .activities, .photography, .stargazing:
                EmptyView()
            }
        }
    }

    // MARK: Per card

    @ViewBuilder
    private func temperature(_ hours: [Forecast.Hour]) -> some View {
        let actual = points(hours) { $0.temperature }
        let feels = points(hours, \.feelsLike)
        let main = card.temperature == .feelsLike ? feels : actual
        if let low = main.min(by: { $0.value < $1.value }), let high = main.max(by: { $0.value < $1.value }) {
            let all = (card.temperature == .both ? actual + feels : main).map(\.value)
            let bottom = all.min() ?? low.value, top = all.max() ?? high.value
            summary(card.temperature == .both ? "Solid: actual. Dashed: feels like."
                    : "MIN \(low.value.degrees)  MAX \(high.value.degrees)")
            chart {
                ForEach(main) {
                    LineMark(x: .value("Time", $0.time), y: .value("°C", $0.value), series: .value("Line", "main"))
                        .foregroundStyle(LinearGradient(colors: [Palette.warmth(low.value), Palette.warmth(high.value)],
                                                        startPoint: .bottom, endPoint: .top))
                        .lineStyle(StrokeStyle(lineWidth: 3))
                }
                if card.temperature == .both {
                    ForEach(feels) {
                        LineMark(x: .value("Time", $0.time), y: .value("°C", $0.value), series: .value("Line", "feels"))
                            .foregroundStyle(Palette.muted)
                            .lineStyle(StrokeStyle(lineWidth: 2, dash: [4, 4]))
                    }
                }
                mark(low, at: .bottom)
                mark(high, at: .top)
            }
            .chartYScale(domain: (bottom - 3)...(top + 3))
        } else { NoValue() }
    }

    private func mark(_ point: Point, at position: AnnotationPosition) -> some ChartContent {
        PointMark(x: .value("Time", point.time), y: .value("°C", point.value))
            .foregroundStyle(Palette.warmth(point.value))
            .annotation(position: position, overflowResolution: .init(x: .fit, y: .disabled)) {
                Text(point.value.degrees).font(.caption.bold())
            }
    }

    @ViewBuilder
    private func precipitation(_ hours: [Forecast.Hour]) -> some View {
        let amounts = points(hours) { $0.precipitation }
        summary("TOTAL \(Readings.millimetres(amounts.map(\.value).reduce(0, +)))")
        bars(amounts, top: max(amounts.map(\.value).max() ?? 0, 2)) { _ in .cyan }
        if card.showProbability && !card.compact {
            summary("Probability")
            chart(height: 60) {
                ForEach(points(hours) { Double($0.probability) }) {
                    LineMark(x: .value("Time", $0.time), y: .value("%", $0.value))
                }
                .foregroundStyle(Palette.mint)
            }
            .chartYScale(domain: 0...100)
        }
    }

    @ViewBuilder
    private func wind(_ hours: [Forecast.Hour]) -> some View {
        let speeds = points(hours, \.windSpeed)
        let gusts = card.showGusts ? points(hours, \.windGusts) : []
        if let low = speeds.map(\.value).min(), let high = speeds.map(\.value).max() {
            summary("MIN \(Int(low.rounded()))  MAX \(Int(high.rounded())) km/h")
            chart {
                ForEach(speeds) {
                    LineMark(x: .value("Time", $0.time), y: .value("km/h", $0.value), series: .value("Line", "wind"))
                        .foregroundStyle(Palette.mint).lineStyle(StrokeStyle(lineWidth: 3))
                }
                ForEach(gusts) {
                    LineMark(x: .value("Time", $0.time), y: .value("km/h", $0.value), series: .value("Line", "gusts"))
                        .foregroundStyle(Palette.muted).lineStyle(StrokeStyle(lineWidth: 2, dash: [4, 4]))
                }
                ForEach(hours.enumerated().filter { $0.offset % 3 == 1 }.map(\.element)) { hour in
                    if let speed = hour.windSpeed, let direction = hour.windDirection {
                        PointMark(x: .value("Time", hour.start), y: .value("km/h", speed))
                            .symbolSize(0)
                            .annotation(position: .overlay) {
                                Image(systemName: "location.north.fill").font(.caption)
                                    .rotationEffect(.degrees(direction + 180))
                            }
                    }
                }
            }
            .chartYScale(domain: 0...((gusts.map(\.value).max() ?? high) + 5))
            if card.showGusts { summary("Dashed: gusts.") }
        } else { NoValue() }
    }

    @ViewBuilder
    private func humidity(_ hours: [Forecast.Hour]) -> some View {
        let values = points(hours, \.humidity)
        if !values.isEmpty {
            summary("AVG \(average(values))%")
            bars(values, top: 100) { _ in Color.cyan }
            if card.showDewPoint {
                let dew = points(hours) { hour in
                    hour.humidity.map { Readings.dewPoint(temperature: hour.temperature, humidity: $0) }
                }
                summary("Dew point")
                chart(height: card.compact ? 40 : 60) {
                    ForEach(dew) { LineMark(x: .value("Time", $0.time), y: .value("°C", $0.value)) }
                        .foregroundStyle(Palette.mint)
                }
                .chartYScale(domain: ((dew.map(\.value).min() ?? 0) - 2)...((dew.map(\.value).max() ?? 10) + 2))
            }
        } else { NoValue() }
    }

    // MARK: Building blocks

    private func points(_ hours: [Forecast.Hour], _ value: (Forecast.Hour) -> Double?) -> [Point] {
        hours.compactMap { hour in value(hour).map { Point(time: hour.start, value: $0) } }
    }

    private func average(_ points: [Point]) -> Int {
        Int((points.map(\.value).reduce(0, +) / Double(max(points.count, 1))).rounded())
    }

    private func summary(_ text: String) -> some View {
        Text(text).font(.footnote.weight(.semibold)).foregroundStyle(Palette.muted)
    }

    private func bars(_ values: [Point], top: Double, color: @escaping (Double) -> Color) -> some View {
        chart {
            ForEach(values) { point in
                BarMark(x: .value("Time", point.time, unit: .hour), y: .value("Value", point.value))
                    .foregroundStyle(color(point.value))
            }
        }
        .chartYScale(domain: 0...max(top, 1))
    }

    private func chart<C: ChartContent>(height: CGFloat? = nil, @ChartContentBuilder _ content: @escaping () -> C) -> some View {
        Chart(content: content)
            .chartXAxis {
                AxisMarks(values: .stride(by: .hour, count: 6)) { value in
                    AxisGridLine().foregroundStyle(Palette.track)
                    if let date = value.as(Date.self) {
                        AxisValueLabel { Text(forecast.clock(date)).foregroundStyle(Palette.muted) }
                    }
                }
            }
            .chartYAxis {
                AxisMarks(values: .automatic(desiredCount: 3)) { _ in
                    AxisGridLine().foregroundStyle(Palette.track)
                    AxisValueLabel().foregroundStyle(Palette.muted)
                }
            }
            .frame(height: height ?? (card.compact ? 80 : 150))
            .placeTime(forecast)
    }
}
