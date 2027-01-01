import Charts
import SwiftUI

/// The sources side by side, for the next two days.
struct CompareView: View {
    @Environment(WeatherStore.self) private var store
    @State private var shown = Shown.temperature
    @State private var lines: [Line] = []
    @State private var isLoading = true

    enum Shown: String, CaseIterable, Identifiable {
        case temperature, rain, wind, cloud
        var id: String { rawValue }
        var title: String { self == .cloud ? "Cloud" : (self == .temperature ? "Temp" : rawValue.capitalized) }
        /// What the table's figures are.
        var figure: String {
            switch self {
            case .temperature: "Highest"
            case .rain: "Total"
            case .wind: "Top km/h"
            case .cloud: "Average"
            }
        }
    }

    struct Line: Identifiable {
        var source: WeatherSource
        var hours: [(time: Date, values: SourceData.Values)]
        var id: WeatherSource { source }

        func value(_ values: SourceData.Values, _ shown: Shown) -> Double? {
            switch shown {
            case .temperature: values.temperature
            case .rain: values.precipitation
            case .wind: values.windSpeed
            case .cloud: values.cloudCover
            }
        }
    }

    var body: some View {
        ScrollView {
            VStack(alignment: .leading, spacing: 12) {
                Picker("Show", selection: $shown) {
                    ForEach(Shown.allCases) { Text($0.title).tag($0) }
                }
                .pickerStyle(.segmented)
                if isLoading {
                    ProgressView("Asking every source").frame(maxWidth: .infinity).padding(.vertical, 80)
                } else if lines.isEmpty {
                    Text("Couldn’t load the sources. Check your connection.").panel()
                } else if let forecast = store.forecast {
                    chart(forecast).panel()
                    table(forecast).panel()
                }
            }
            .padding(16)
        }
        .background(Palette.ink.ignoresSafeArea())
        .foregroundStyle(Palette.foam)
        .navigationTitle("Compare sources")
        .navigationBarTitleDisplayMode(.inline)
        .task(id: store.place) { await load() }
    }

    private func chart(_ forecast: Forecast) -> some View {
        // Every twelve hours from the place's midnight; the chart's own steps don't start there.
        let start = forecast.calendar.startOfDay(for: .now)
        let marks = (0..<4).map { start.addingTimeInterval(Double($0) * 12 * 3600) }
        return Chart {
            ForEach(lines) { line in
                ForEach(line.hours, id: \.time) { hour in
                    if let value = line.value(hour.values, shown) {
                        LineMark(x: .value("Time", hour.time), y: .value(shown.title, value))
                            .foregroundStyle(by: .value("Source", line.source.name))
                    }
                }
            }
        }
        .chartXAxis {
            AxisMarks(values: marks) { value in
                AxisGridLine()
                if let date = value.as(Date.self) {
                    // Midnight is labelled with the day, so that today and tomorrow can be told apart.
                    let isMidnight = forecast.calendar.component(.hour, from: date) == 0
                    AxisValueLabel { Text(isMidnight ? forecast.weekday(date) : forecast.clock(date)) }
                }
            }
        }
        .chartYScale(domain: .automatic(includesZero: shown != .temperature))
        .chartLegend(position: .bottom, alignment: .leading)
        .frame(height: 280)
        .placeTime(forecast)
    }

    /// What each source says about today and tomorrow.
    private func table(_ forecast: Forecast) -> some View {
        let calendar = forecast.calendar
        let today = calendar.startOfDay(for: .now)
        let days = [today, calendar.date(byAdding: .day, value: 1, to: today)!]
        return Grid(alignment: .leading, horizontalSpacing: 8, verticalSpacing: 6) {
            GridRow {
                Text(shown.figure).font(.caption).foregroundStyle(Palette.muted)
                Text("Today").font(.caption).foregroundStyle(Palette.muted)
                Text("Tomorrow").font(.caption).foregroundStyle(Palette.muted)
            }
            ForEach(lines) { line in
                GridRow {
                    Text(line.source.name)
                    ForEach(days, id: \.self) { day in
                        Text(summary(line, day, calendar)).font(.system(.body, design: .rounded, weight: .bold))
                    }
                }
            }
        }
        .frame(maxWidth: .infinity, alignment: .leading)
    }

    private func summary(_ line: Line, _ day: Date, _ calendar: Calendar) -> String {
        let values = line.hours.filter { calendar.isDate($0.time, inSameDayAs: day) }.compactMap { line.value($0.values, shown) }
        guard !values.isEmpty else { return "–" }
        return switch shown {
        case .temperature: values.max()!.degrees
        case .rain: Readings.millimetres(values.reduce(0, +))
        case .wind: "\(Int(values.max()!.rounded()))"
        case .cloud: "\(Int((values.reduce(0, +) / Double(values.count)).rounded()))%"
        }
    }

    private func load() async {
        guard let place = store.place, let zone = store.forecast?.timeZone else { isLoading = false; return }
        isLoading = true
        let calendar = Calendars.inZone(zone.identifier)
        let start = calendar.startOfDay(for: .now), end = start.addingTimeInterval(48 * 3600)
        var found: [WeatherSource: [Date: SourceData.Values]] = [:]
        if LaunchArgument.isSet("--sample"), let forecast = store.forecast {
            // Made-up differences, so that the screenshot shows the lines apart.
            for (i, source) in [WeatherSource.automatic, .icon, .ecmwf, .gfs].enumerated() {
                found[source] = Dictionary(uniqueKeysWithValues: forecast.hours.map {
                    ($0.start, SourceData.Values(temperature: $0.temperature + Double(i) * 0.8, windSpeed: $0.windSpeed,
                                                 precipitation: $0.precipitation, cloudCover: $0.cloudCover))
                })
            }
        } else {
            async let automatic = try? OpenMeteo.forecast(for: place)
            let others = await Sources.fetch(Set(WeatherSource.allCases).subtracting([.automatic]), for: place, timeZone: zone)
            for (source, data) in others { found[source] = data.hours }
            if let base = await automatic {
                found[.automatic] = Dictionary(base.hours.map {
                    ($0.start, SourceData.Values(temperature: $0.temperature, windSpeed: $0.windSpeed,
                                                 precipitation: $0.precipitation, cloudCover: $0.cloudCover))
                }) { first, _ in first }
            }
        }
        guard !Task.isCancelled else { return }
        lines = WeatherSource.allCases.compactMap { source in
            found[source].map { hours in
                Line(source: source, hours: hours.filter { $0.key >= start && $0.key < end }
                    .sorted { $0.key < $1.key }.map { (time: $0.key, values: $0.value) })
            }
        }
        .filter { !$0.hours.isEmpty }
        isLoading = false
    }
}
