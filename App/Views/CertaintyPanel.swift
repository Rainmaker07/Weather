import SwiftUI

/// How much to believe each of the coming days.
struct CertaintyPanel: View {
    @Environment(RecordStore.self) private var records
    var forecast: Forecast

    var body: some View {
        VStack(alignment: .leading, spacing: 8) {
            Label("How sure is this?", systemImage: "questionmark.circle")
                .font(.subheadline.weight(.semibold)).foregroundStyle(Palette.muted)
            FetchedContent(state: records.certainty) { days in
                ForEach(days.filter { $0.date >= forecast.calendar.startOfDay(for: .now) }) { day in
                    HStack {
                        Text(forecast.weekday(day.date)).frame(width: 44, alignment: .leading)
                        Text(DayCertainty.text(day.high)).font(.system(.body, design: .rounded, weight: .bold))
                        Spacer()
                        Text(day.verdict).foregroundStyle(Palette.muted)
                    }
                    .accessibilityElement(children: .combine)
                }
                Text("The highs that most runs of the DWD ICON model agree on. The wider the range, the less sure. These runs only reach about a week ahead.")
                    .font(.caption).foregroundStyle(Palette.muted)
            }
        }
        .panel()
    }
}
