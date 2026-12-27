import SwiftUI

struct AirQualityCard: View {
    var forecast: Forecast
    var compact: Bool

    static let colors: [Color] = [.cyan, .green, .yellow, .orange, .red, .purple]

    var body: some View {
        if let index = forecast.airQualityIndex {
            let level = Conditions.airQuality(index) + "."
            VStack(alignment: .leading, spacing: 6) {
                if compact {
                    Headline(value: "\(index)", note: level, compact: true)
                } else {
                    Headline(value: "\(index)", note: level, compact: false)
                    Text(Conditions.airAdvice(index)).foregroundStyle(Palette.muted)
                }
                Scale(colors: Self.colors, position: Double(index) / 120)
            }
        } else {
            NoValue()
        }
    }
}

struct PollenCard: View {
    @Environment(RecordStore.self) private var records
    var forecast: Forecast
    var compact: Bool

    var body: some View {
        let rows = forecast.pollenLevels
        if let highest = rows.map(\.level).max() {
            VStack(alignment: .leading, spacing: compact ? 6 : 10) {
                if compact { Text(highest.name).font(.system(.title2, design: .rounded, weight: .heavy)) }
                ForEach(rows, id: \.kind) { row in
                    HStack(spacing: 10) {
                        Image(systemName: row.kind.icon).foregroundStyle(color(row.level)).frame(width: 24)
                        Text(row.kind.name)
                        Spacer()
                        if compact {
                            HStack(spacing: 3) {
                                ForEach(1...5, id: \.self) { dot in
                                    Circle().fill(dot <= row.level.rawValue ? color(row.level) : Palette.track)
                                        .frame(width: 8, height: 8)
                                }
                            }
                        } else {
                            Text(row.level.name).font(.system(.body, design: .rounded, weight: .bold))
                        }
                    }
                    .accessibilityElement(children: .ignore)
                    .accessibilityLabel("\(row.kind.name) pollen, \(row.level.name)")
                }
            }
        } else if compact || records.pollenForecast.value == nil {
            Text("No pollen data for this place.").foregroundStyle(Palette.muted)
        }
        if !compact, let found = records.pollenForecast.value { threeDays(found) }
    }

    /// DWD's own forecast, plant by plant. Plants with nothing in the air are left out.
    private func threeDays(_ found: PollenForecast) -> some View {
        let flying = found.rows.filter { row in row.days.contains { ($0 ?? 0) > 0 } }
        return VStack(alignment: .leading, spacing: 6) {
            Divider().overlay(Palette.track)
            Text("DWD forecast for \(found.region)").font(.footnote.weight(.semibold)).foregroundStyle(Palette.muted)
            if flying.isEmpty {
                Text("No pollen expected in the next three days.").font(.subheadline)
            } else {
                Grid(alignment: .leading, horizontalSpacing: 8, verticalSpacing: 4) {
                    GridRow {
                        Text("")
                        ForEach(["Today", "Tomorrow", "After"], id: \.self) {
                            Text($0).font(.caption).foregroundStyle(Palette.muted)
                        }
                    }
                    ForEach(flying) { row in
                        GridRow {
                            Text(row.plant)
                            ForEach(row.days.indices, id: \.self) { i in
                                Text(PollenForecast.name(row.days[i])).font(.subheadline.weight(.semibold))
                            }
                        }
                    }
                }
            }
        }
    }

    private func color(_ level: PollenLevel) -> Color {
        AirQualityCard.colors[min(level.rawValue, 5)]
    }
}
