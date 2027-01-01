import SwiftUI

struct ActivitiesCard: View {
    var forecast: Forecast
    var place: Place
    var card: CardSettings

    var body: some View {
        let hours = forecast.upcomingHours(count: 24)
        let calendar = forecast.calendar
        let clocks = hours.map { calendar.component(.hour, from: $0.start) }
        if card.activities.isEmpty {
            Text("Choose activities in this card’s settings.").foregroundStyle(Palette.muted)
        }
        VStack(spacing: card.compact ? 6 : 14) {
            ForEach(card.activities) { choice in
                row(choice, hours, clocks)
            }
        }
    }

    /// `clocks` holds the clock hour of each hour.
    private func row(_ choice: ActivityChoice, _ hours: [Forecast.Hour], _ clocks: [Int]) -> some View {
        let key = "activity \(forecast.fetchedAt.timeIntervalSince1970) \(hours.first?.start.timeIntervalSince1970 ?? 0) "
            + "\(forecast.airQualityIndex ?? -1) \(place.latitude) \(place.longitude) \(choice)"
        let scores = Memo.value(key) {
            zip(hours, clocks).map { hour, clock in
                ActivityRules.score(choice, hour: hour, localHour: clock,
                                    airQuality: forecast.airQualityIndex, lat: place.latitude, lon: place.longitude)
            }
        }
        let best = ActivityRules.best(scores).map { range -> String in
            // To the end of the last good hour, so that a single hour reads "13–14".
            "\(clocks[range.lowerBound])–\((clocks[range.upperBound] + 1) % 24)"
        } ?? "–"
        return VStack(spacing: 6) {
            HStack(spacing: 8) {
                Image(systemName: choice.activity.icon).frame(width: 24)
                Text(choice.activity.title)
                Spacer(minLength: 8)
                if !card.compact { Text("BEST").font(.caption2.bold()).foregroundStyle(Palette.muted) }
                Text(best).font(.system(.headline, design: .rounded, weight: .heavy))
            }
            if !card.compact {
                HStack(spacing: 2) {
                    ForEach(Array(scores.enumerated()), id: \.offset) { i, score in
                        VStack(spacing: 2) {
                            RoundedRectangle(cornerRadius: 2).fill(color(score)).frame(height: 16)
                            Text(label(i, clocks[i])).font(.system(size: 9)).foregroundStyle(Palette.muted)
                                .fixedSize().frame(width: 0)
                        }
                    }
                }
            }
        }
        .accessibilityElement(children: .ignore)
        .accessibilityLabel("\(choice.activity.title), best time \(best)")
    }

    private func label(_ i: Int, _ clock: Int) -> String {
        if i == 0 { return "NOW" }
        return i % 4 == 0 ? "\(clock)" : " "
    }

    private func color(_ score: Double) -> Color {
        switch Suitability(score: score) {
        case .good: Palette.mint
        case .fair: Palette.sand
        case .poor: Palette.track
        }
    }
}

/// How fussy to be about one activity.
struct ActivitySettingsView: View {
    @Binding var choice: ActivityChoice

    var body: some View {
        Form {
            Group {
                // Stargazing and photography follow the sun by their nature.
                if choice.activity != .stargazing && choice.activity != .photography {
                    Picker("After dark", selection: $choice.afterDark) {
                        ForEach(AfterDark.allCases) { Text($0.name).tag($0) }
                    }
                    tolerance("Heat", $choice.heat)
                    tolerance("Cold", $choice.cold)
                    tolerance("Wind", $choice.wind)
                    tolerance("Air quality", $choice.air, names: ["Less sensitive", "Standard", "More sensitive"],
                              reversed: true)
                }
                if choice.activity != .stargazing { tolerance("Precipitation", $choice.rain) }
                if choice.activity == .stargazing {
                    Text("Stargazing looks for darkness, a clear sky and little moonlight. It doesn’t know about light pollution.")
                }
            }
            .listRowBackground(Palette.deep)
        }
        .scrollContentBackground(.hidden)
        .background(Palette.ink.ignoresSafeArea())
        .navigationTitle(choice.activity.title)
    }

    /// For air quality, "less sensitive" is the tolerant end.
    private func tolerance(_ title: String, _ value: Binding<Tolerance>,
                           names: [String] = ["Less tolerant", "Standard", "More tolerant"],
                           reversed: Bool = false) -> some View {
        let order: [Tolerance] = reversed ? [.more, .standard, .less] : [.less, .standard, .more]
        return Picker(title, selection: value) {
            ForEach(Array(zip(order, names)), id: \.0) { Text($0.1).tag($0.0) }
        }
    }
}
