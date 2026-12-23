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
    var forecast: Forecast
    var compact: Bool

    private var rows: [(kind: PollenKind, level: PollenLevel)] {
        guard let pollen = forecast.pollen else { return [] }
        return PollenKind.allCases.compactMap { kind in
            pollen.amount(kind).map { (kind, PollenLevel(grains: $0, kind: kind)) }
        }
    }

    var body: some View {
        let rows = rows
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
                                    Circle().fill(dot <= row.level.rawValue ? color(row.level) : Palette.panel)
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
        } else {
            Text("No pollen data for this place.").foregroundStyle(Palette.muted)
        }
    }

    private func color(_ level: PollenLevel) -> Color {
        AirQualityCard.colors[min(level.rawValue, 5)]
    }
}
