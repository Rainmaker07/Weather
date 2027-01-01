import SwiftUI

/// The rain radar on a screen of its own.
struct RadarView: View {
    @Environment(WeatherStore.self) private var store
    @Environment(RecordStore.self) private var records
    @Environment(\.scenePhase) private var phase

    var body: some View {
        VStack(alignment: .leading, spacing: 8) {
            Text("Radar").font(.system(.largeTitle, design: .rounded, weight: .heavy))
            if let place = store.place, let forecast = store.forecast {
                switch records.radar {
                case .ready(let radar):
                    TimelineView(.everyMinute) { _ in
                        let isSnow = forecast.upcomingHours(count: 2).contains { Conditions.isSnow($0.code) }
                        Text("\(place.name): \(Radar.summary(radar.nextHour(), kind: isSnow ? "Snow" : "Rain"))")
                    }
                    RadarMapView(radar: radar, place: place, forecast: forecast, interactive: true)
                    Text("Radar: Deutscher Wetterdienst, via Bright Sky").font(.caption).foregroundStyle(Palette.muted)
                case .loading:
                    ProgressView().frame(maxWidth: .infinity, maxHeight: .infinity)
                case .absent:
                    Text("The radar only covers Germany and just beyond.").panel()
                    Spacer()
                case .failed:
                    Text("Couldn’t load the radar. It is tried again in a few minutes.").panel()
                    Spacer()
                }
            } else {
                NoForecastView()
                Spacer()
            }
        }
        .padding(16)
        .background(Palette.ink.ignoresSafeArea())
        .task(id: RadarNeeded(place: store.place, isActive: phase == .active)) {
            while phase == .active, !Task.isCancelled {
                if let place = store.place { await records.load(for: place, kinds: [.rain]) }
                try? await Task.sleep(for: .seconds(300))
            }
        }
    }

    private struct RadarNeeded: Equatable {
        var place: Place?
        var isActive: Bool
    }
}
