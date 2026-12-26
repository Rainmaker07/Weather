import Charts
import SwiftUI

struct RainCard: View {
    @Environment(WeatherStore.self) private var store
    @Environment(RecordStore.self) private var records
    var forecast: Forecast
    var card: CardSettings
    @State private var showsMap = RainCard.startsWithMap
    @State private var isLarge = false

    private static var startsWithMap: Bool {
        #if DEBUG
        ProcessInfo.processInfo.arguments.contains("--radar-map")
        #else
        false
        #endif
    }

    var body: some View {
        FetchedContent(state: records.radar, nothing: "Radar only covers Germany and just beyond.") { radar in
            VStack(alignment: .leading, spacing: 8) {
                if card.showMapToggle {
                    Picker("Show", selection: $showsMap) {
                        Text("Chart").tag(false)
                        Text("Map").tag(true)
                    }
                    .pickerStyle(.segmented)
                }
                if showsMap, card.showMapToggle, let place = store.place {
                    RadarMapView(radar: radar, place: place, forecast: forecast, interactive: false)
                        .frame(height: card.compact ? 180 : 260)
                    Button("Full screen") { isLarge = true }.font(.footnote)
                        .sheet(isPresented: $isLarge) { large(radar, place) }
                        .onChange(of: isLarge) { _, isOpen in records.isRadarOpen = isOpen }
                } else {
                    // "In 10 min" has to count down while the app is open.
                    TimelineView(.everyMinute) { _ in
                        VStack(alignment: .leading, spacing: 8) { content(radar.nextHour()) }
                    }
                }
                Link("Radar: Deutscher Wetterdienst, via Bright Sky", destination: URL(string: "https://brightsky.dev/")!)
                    .font(.caption).foregroundStyle(Palette.muted)
            }
        }
    }

    private func large(_ radar: Radar, _ place: Place) -> some View {
        NavigationStack {
            RadarMapView(radar: radar, place: place, forecast: forecast, interactive: true)
                .padding(.bottom, 8)
                .background(Palette.ink.ignoresSafeArea())
                .navigationTitle("Rain radar")
                .navigationBarTitleDisplayMode(.inline)
                .toolbar { Button("Done") { isLarge = false } }
        }
    }

    @ViewBuilder
    private func content(_ points: [Radar.Point]) -> some View {
        let summary = Radar.summary(points, kind: isSnow ? "Snow" : "Rain")
        if card.style == .text {
            Label(summary, systemImage: points.contains { $0.rate > 0 } ? "drop.fill" : "drop")
                .font(.system(card.compact ? .headline : .title3, design: .rounded, weight: .bold))
        } else {
            Text(summary).font(.system(.headline, design: .rounded))
            chart(points).frame(height: height).accessibilityLabel(summary)
        }
    }

    private var isSnow: Bool { forecast.upcomingHours(count: 2).contains { Conditions.isSnow($0.code) } }

    private var height: CGFloat {
        switch card.style {
        case .shortBars: card.compact ? 36 : 56
        default: card.compact ? 70 : 130
        }
    }

    @ViewBuilder
    private func chart(_ points: [Radar.Point]) -> some View {
        // 7.6 mm/h is where rain is usually called heavy.
        let top = max(points.map(\.rate).max() ?? 0, card.style == .line ? 9 : 4)
        let base = Chart {
            ForEach(points, id: \.minutes) { point in
                if card.style == .line {
                    AreaMark(x: .value("Minutes", point.minutes), y: .value("mm/h", point.rate))
                        .interpolationMethod(card.smoothLine ? .monotone : .linear)
                        .foregroundStyle(Color.cyan.opacity(0.3))
                    LineMark(x: .value("Minutes", point.minutes), y: .value("mm/h", point.rate))
                        .interpolationMethod(card.smoothLine ? .monotone : .linear)
                        .foregroundStyle(.cyan)
                } else {
                    BarMark(x: .value("Minutes", point.minutes), y: .value("mm/h", point.rate), width: 14)
                        .foregroundStyle(.cyan)
                }
            }
            if card.style == .line {
                RuleMark(y: .value("Heavy", 7.6)).foregroundStyle(Palette.muted.opacity(0.6))
                    .lineStyle(StrokeStyle(dash: [4, 4]))
                    .annotation(position: .top, alignment: .leading) {
                        Text("Heavy").font(.caption2).foregroundStyle(Palette.muted)
                    }
            }
        }
        base
            .chartXScale(domain: -3.0...63.0)
            .chartYScale(domain: 0...top)
            .chartYAxis(.hidden)
            .chartXAxis {
                AxisMarks(values: [0.0, 15, 30, 45, 60]) { value in
                    AxisGridLine()
                    // The last one would not fit.
                    if let minutes = value.as(Double.self), minutes < 60 {
                        AxisValueLabel { Text(minutes == 0 ? "Now" : "\(Int(minutes))m") }
                    }
                }
            }
    }
}
