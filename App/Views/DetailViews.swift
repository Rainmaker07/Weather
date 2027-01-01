import Charts
import SwiftUI

/// What a chart can be drawn of.
enum Metric: String, CaseIterable, Identifiable {
    case temperature, rain, wind, uv, humidity, pressure, cloud, visibility

    var id: String { rawValue }

    init?(_ kind: CardKind) {
        switch kind {
        case .temperature: self = .temperature
        case .precipitation: self = .rain
        case .wind: self = .wind
        case .uv: self = .uv
        case .humidity: self = .humidity
        case .pressure: self = .pressure
        case .cloudCover: self = .cloud
        case .visibility: self = .visibility
        default: return nil
        }
    }

    var title: String {
        switch self {
        case .temperature: "Temperature"
        case .rain: "Rain"
        case .wind: "Wind"
        case .uv: "UV index"
        case .humidity: "Humidity"
        case .pressure: "Pressure"
        case .cloud: "Cloud cover"
        case .visibility: "Visibility"
        }
    }

    func value(_ hour: Forecast.Hour) -> Double? {
        switch self {
        case .temperature: hour.temperature
        case .rain: hour.precipitation
        case .wind: hour.windSpeed
        case .uv: hour.uv
        case .humidity: hour.humidity
        case .pressure: hour.pressure
        case .cloud: hour.cloudCover
        case .visibility: hour.visibility.map { $0 / 1000 }
        }
    }

    func text(_ value: Double) -> String {
        switch self {
        case .temperature: value.degrees
        case .rain: Readings.millimetres(value)
        case .wind: "\(Int(value.rounded())) km/h"
        case .uv: "\(Int(value.rounded()))"
        case .humidity, .cloud: "\(Int(value.rounded()))%"
        case .pressure: "\(Int(value.rounded())) hPa"
        case .visibility: Readings.kilometres(value * 1000)
        }
    }

    var usesBars: Bool { self == .rain }
}

enum DetailRoute: Identifiable, Equatable {
    case chart(Metric)
    case day(Date)
    /// A card in full.
    case card(CardKind)

    /// What a tap on a card opens, if anything.
    init?(_ kind: CardKind) {
        if let metric = Metric(kind) { self = .chart(metric); return }
        switch kind {
        case .hourly: self = .chart(.temperature)
        case .airQuality, .pollen, .sun, .moon, .tides, .stargazing: self = .card(kind)
        default: return nil
        }
    }

    var id: String {
        switch self {
        case .chart(let metric): metric.id
        case .day(let date): "\(date.timeIntervalSince1970)"
        case .card(let kind): "card \(kind.rawValue)"
        }
    }
}

private struct OpenDayKey: EnvironmentKey { static let defaultValue: ((Date) -> Void)? = nil }

extension EnvironmentValues {
    /// Opens one day's hours, where the screen can.
    var openDay: ((Date) -> Void)? {
        get { self[OpenDayKey.self] }
        set { self[OpenDayKey.self] = newValue }
    }
}

extension View {
    /// Chart axes step through the hours of the place, not of the phone.
    func placeTime(_ forecast: Forecast) -> some View {
        environment(\.timeZone, forecast.timeZone).environment(\.calendar, forecast.calendar)
    }
}

struct DetailSheet: View {
    @Environment(WeatherStore.self) private var store
    @Environment(\.dismiss) private var dismiss
    var route: DetailRoute

    var body: some View {
        NavigationStack {
            ScrollView {
                if let forecast = store.forecast {
                    Group {
                        switch route {
                        case .chart(let metric): MetricDetail(forecast: forecast, metric: metric)
                        case .day(let date): DayDetail(forecast: forecast, date: date)
                        case .card(let kind): FullCard(forecast: forecast, kind: kind)
                        }
                    }
                    .padding(16)
                }
            }
            .background(Palette.ink.ignoresSafeArea())
            .toolbar { Button("Done") { dismiss() } }
            .navigationBarTitleDisplayMode(.inline)
        }
        .foregroundStyle(Palette.foam)
    }
}

/// A card with everything it has, whatever its size on the Today screen.
private struct FullCard: View {
    @Environment(CardStore.self) private var layout
    var forecast: Forecast
    var kind: CardKind

    var body: some View {
        var card = layout.cards.first { $0.kind == kind } ?? CardSettings(kind)
        card.compact = false
        card.tile = false
        return CardView(card: card, forecast: forecast).navigationTitle(kind.title)
    }
}

/// A chart to drag a finger along.
struct DragChart: View {
    var forecast: Forecast
    var hours: [Forecast.Hour]
    var metric: Metric
    @State private var picked: Date?

    private var points: [(time: Date, value: Double)] {
        hours.compactMap { hour in metric.value(hour).map { (hour.start, $0) } }
    }

    var body: some View {
        let points = points
        // Until a finger is on it: now, or the start of another day.
        let current = points.last { $0.time <= .now && $0.time > .now.addingTimeInterval(-3600) }
        let chosen = picked.flatMap { date in points.last { $0.time <= date } } ?? current ?? points.first
        VStack(alignment: .leading, spacing: 8) {
            if let chosen {
                Text(metric.text(chosen.value)).font(.system(size: 44, weight: .heavy, design: .rounded))
                Text(forecast.when(chosen.time)).foregroundStyle(Palette.muted)
                chart(points, chosen: chosen.time)
            } else {
                NoValue()
            }
        }
    }

    private func chart(_ points: [(time: Date, value: Double)], chosen: Date) -> some View {
        let values = points.map(\.value)
        let low = metric.usesBars || metric == .uv ? 0 : (values.min() ?? 0) - 2
        let high = max((values.max() ?? 1) + (metric.usesBars ? 0 : 2), low + 1)
        return Chart {
            ForEach(points, id: \.time) { point in
                if metric.usesBars {
                    BarMark(x: .value("Time", point.time, unit: .hour), y: .value(metric.title, point.value))
                        .foregroundStyle(.cyan)
                } else {
                    LineMark(x: .value("Time", point.time), y: .value(metric.title, point.value))
                        .foregroundStyle(Palette.mint).lineStyle(StrokeStyle(lineWidth: 3))
                }
            }
            RuleMark(x: .value("Chosen", chosen)).foregroundStyle(Palette.foam.opacity(0.7))
        }
        .chartXSelection(value: $picked)
        .chartYScale(domain: low...high)
        .chartXAxis {
            AxisMarks(values: .stride(by: .hour, count: hours.count > 30 ? 12 : 6)) { value in
                AxisGridLine().foregroundStyle(Palette.track)
                if let date = value.as(Date.self) {
                    AxisValueLabel { Text(forecast.clock(date)).foregroundStyle(Palette.muted) }
                }
            }
        }
        .chartYAxis {
            AxisMarks { _ in
                AxisGridLine().foregroundStyle(Palette.track)
                AxisValueLabel().foregroundStyle(Palette.muted)
            }
        }
        .frame(height: 240)
        .placeTime(forecast)
    }
}

/// Two days of one value.
struct MetricDetail: View {
    var forecast: Forecast
    @State var metric: Metric

    var body: some View {
        VStack(alignment: .leading, spacing: 12) {
            Picker("Show", selection: $metric) {
                ForEach(Metric.allCases) { Text($0.title).tag($0) }
            }
            .pickerStyle(.menu)
            DragChart(forecast: forecast, hours: forecast.upcomingHours(count: 48), metric: metric).panel()
            Text("Drag along the chart to read any hour.").font(.footnote).foregroundStyle(Palette.muted)
            NavigationLink("Compare sources") { CompareView() }.buttonStyle(.bordered)
        }
        .navigationTitle(metric.title)
    }
}

/// Everything about one day.
struct DayDetail: View {
    @Environment(RecordStore.self) private var records
    @Environment(WeatherStore.self) private var store
    var forecast: Forecast
    var date: Date
    @State private var metric = Metric.temperature

    var body: some View {
        let day = forecast.days.first { forecast.calendar.isDate($0.date, inSameDayAs: date) }
        let hours = forecast.hours(on: day?.date ?? date)
        VStack(alignment: .leading, spacing: 12) {
            if let day {
                HStack(spacing: 14) {
                    WeatherSymbol(code: day.code).font(.system(size: 44))
                    VStack(alignment: .leading) {
                        Text(Conditions.text(day.code)).font(.system(.title2, design: .rounded, weight: .heavy))
                        Text("High \(day.high.degrees), low \(day.low.degrees)")
                    }
                }
                certainty(day)
                Picker("Show", selection: $metric) {
                    ForEach([Metric.temperature, .rain, .wind]) { Text($0.title).tag($0) }
                }
                .pickerStyle(.segmented)
                DragChart(forecast: forecast, hours: hours, metric: metric).panel()
                VStack(spacing: 6) {
                    ValueRow(label: "Rain chance", value: day.probability.map { "\($0)%" } ?? "–")
                    ValueRow(label: "Rain amount", value: day.precipitation.map(Readings.millimetres) ?? "–")
                    ValueRow(label: "UV index", value: day.uvIndex.map { "\(Int($0.rounded()))" } ?? "–")
                    ValueRow(label: "Sunrise", value: day.sunrise.map(forecast.clock) ?? "–")
                    ValueRow(label: "Sunset", value: day.sunset.map(forecast.clock) ?? "–")
                }
                .panel()
                VStack(spacing: 8) {
                    ForEach(hours) { hour in
                        HStack(spacing: 10) {
                            Text(forecast.clock(hour.start)).frame(width: 76, alignment: .leading)
                            WeatherSymbol(code: hour.code, isDay: hour.isDay).frame(width: 28)
                            Text("\(hour.probability)%").font(.footnote).foregroundStyle(Palette.muted)
                            Spacer(minLength: 0)
                            Text(hour.windSpeed.map { "\(Int($0.rounded())) km/h" } ?? "").font(.footnote)
                                .foregroundStyle(Palette.muted)
                            Text(hour.temperature.degrees).font(.system(.headline, design: .rounded))
                                .frame(width: 44, alignment: .trailing)
                        }
                        .accessibilityElement(children: .combine)
                    }
                }
                .panel()
            } else {
                Text("No forecast for this day.")
            }
        }
        .navigationTitle(title)
        .task(id: store.place) {
            if let place = store.place { await records.loadCertainty(for: place) }
        }
    }

    private var title: String {
        var style = Date.FormatStyle.dateTime.weekday(.wide).day().month(.wide)
        style.timeZone = forecast.timeZone
        return date.formatted(style)
    }

    @ViewBuilder
    private func certainty(_ day: Forecast.Day) -> some View {
        if let found = records.certainty.value?.first(where: { forecast.calendar.isDate($0.date, inSameDayAs: day.date) }) {
            VStack(alignment: .leading, spacing: 4) {
                Text(found.verdict).font(.system(.headline, design: .rounded))
                Text("High \(DayCertainty.text(found.high)), low \(DayCertainty.text(found.low)). Rain in \(found.rainChance)% of model runs.")
                    .font(.subheadline)
            }
            .panel()
        }
    }
}
