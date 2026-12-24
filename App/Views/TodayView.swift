import SwiftUI

struct TodayView: View {
    @Environment(WeatherStore.self) private var store
    @Environment(CardStore.self) private var layout
    @Environment(RecordStore.self) private var records
    @Environment(\.scenePhase) private var scenePhase
    @Binding var isSearching: Bool
    var openWarnings: () -> Void = {}
    @State private var editing: CardKind?
    @State private var isArranging = false

    var body: some View {
        ScrollView {
            VStack(spacing: 12) {
                HStack {
                    Label(store.place?.name ?? "", systemImage: store.place?.isCurrentLocation == true ? "location.fill" : "mappin")
                        .font(.system(.title3, design: .rounded, weight: .bold))
                    Spacer()
                    Button { isSearching = true } label: {
                        Image(systemName: "magnifyingglass").fontWeight(.bold).frame(width: 44, height: 44)
                            .background(Palette.ink, in: Circle())
                    }
                    .accessibilityLabel("Search places")
                }
                if let forecast = store.forecast {
                    content(forecast)
                } else {
                    NoForecastView()
                }
            }
            .padding(.horizontal, 16).padding(.bottom, 24)
        }
        .refreshable {
            await Task {
                await store.refresh()
                await loadRecords()
            }.value
        }
        .onChange(of: scenePhase) { _, phase in
            if phase == .active { Task { await loadRecords() } }
        }
        // Again when the place or the set of cards changes, and after each new forecast.
        .task(id: RecordsNeeded(place: store.place, kinds: layout.cards.map(\.kind),
                                fetchedAt: store.forecast?.fetchedAt)) { await loadRecords() }
        .background(LinearGradient(colors: Palette.sky(store.forecast?.current), startPoint: .top, endPoint: .bottom).ignoresSafeArea())
        .sheet(isPresented: $isArranging) { CardListView() }
        .sheet(item: $editing) { kind in
            NavigationStack {
                CardSettingsView(kind: kind)
                    .toolbar { Button("Done") { editing = nil } }
            }
        }
    }

    private func cardView(_ card: CardSettings, _ forecast: Forecast) -> some View {
        CardView(card: card, forecast: forecast, edit: { editing = card.kind }) { value in
            if let i = layout.cards.firstIndex(where: { $0.kind == card.kind }) { layout.cards[i].picked = value }
        }
    }

    /// Alerts only when there are any; tides only near the coast; next-hour rain only where there is
    /// radar and, usually, rain.
    private func isShown(_ card: CardSettings) -> Bool {
        switch card.kind {
        case .alerts: !activeWarnings.isEmpty
        case .tides: records.tides != .absent
        case .rain: records.showsRain(card)
        default: true
        }
    }

    private struct RecordsNeeded: Equatable {
        var place: Place?
        var kinds: [CardKind]
        var fetchedAt: Date?
    }

    private func loadRecords() async {
        if let place = store.place { await records.load(for: place, kinds: layout.cards.map(\.kind)) }
    }

    /// Without the first, a failed check would look like "no warnings".
    private func notes(_ forecast: Forecast) -> [String] {
        (store.warnings == .failed ? ["Couldn’t check for weather warnings."] : []) + (forecast.notes ?? [])
    }

    private var activeWarnings: [WeatherWarning] {
        guard case .loaded(let all) = store.warnings else { return [] }
        return all.filter { $0.isActive(at: .now) }
    }

    private var cardsOnly: Bool {
        #if DEBUG
        ProcessInfo.processInfo.arguments.contains("--cards")
        #else
        false
        #endif
    }

    @ViewBuilder
    private func content(_ forecast: Forecast) -> some View {
        if !cardsOnly { hero(forecast) }

        if let problem = store.problem { Label(problem, systemImage: "wifi.slash").panel() }
        ForEach(CardSettings.rows(layout.cards.filter(isShown)), id: \.first?.kind) { row in
            if row[0].kind == .alerts {
                AlertsCard(card: row[0], warnings: activeWarnings, open: openWarnings)
            } else if row[0].isTile {
                HStack(alignment: .top, spacing: 12) {
                    ForEach(row) { cardView($0, forecast) }
                    // A tile on its own keeps to its half.
                    if row.count == 1 { Color.clear.frame(maxWidth: .infinity, maxHeight: 0) }
                }
                .fixedSize(horizontal: false, vertical: true)
            } else {
                cardView(row[0], forecast)
            }
        }

        Button { isArranging = true } label: {
            Label("Edit cards", systemImage: "square.stack").frame(maxWidth: .infinity, minHeight: 32)
        }
        .buttonStyle(.bordered)

        VStack(spacing: 4) {
            if forecast.usesAppleWeather == true { AppleWeatherCredit() }
            Text("Updated \(forecast.fetchedAt.formatted(date: .abbreviated, time: .shortened))")
            Link("Forecast and air quality: Open-Meteo (CC BY 4.0)", destination: URL(string: "https://open-meteo.com/")!)
                .underline()
            if forecast.usesDWDStations == true {
                Link("Station data: Deutscher Wetterdienst, via Bright Sky", destination: URL(string: "https://brightsky.dev/")!)
                    .underline()
            }
            ForEach(notes(forecast), id: \.self) { note in
                Text(note).font(.caption2).foregroundStyle(Palette.muted).multilineTextAlignment(.center)
            }
        }
        .font(.footnote).padding(.top, 4)
    }

    @ViewBuilder
    private func hero(_ forecast: Forecast) -> some View {
        let now = Date.now
        let current = forecast.current
        let today = forecast.upcomingDays(from: now).first

        HStack(alignment: .center, spacing: 14) {
            Text(current.temperature.degrees).font(.system(size: 104, weight: .heavy, design: .rounded))
                .lineLimit(1).minimumScaleFactor(0.5)
            VStack(alignment: .leading, spacing: 2) {
                Text(Conditions.text(current.code)).font(.system(.title3, design: .rounded, weight: .bold))
                Text("Feels like \(current.feelsLike.degrees)")
                if let today { Text("High \(today.high.degrees), low \(today.low.degrees)") }
            }
            Spacer(minLength: 0)
        }
        .accessibilityElement(children: .combine)

        VStack(spacing: 6) {
            // Hidden from VoiceOver: the header above already names the condition.
            WeatherSymbol(code: current.code, isDay: current.isDay)
                .font(.system(size: 150)).frame(height: 200)
                .accessibilityHidden(true)
            Text("\(Conditions.compass(current.windDirection)) \(Int(current.windSpeed.rounded())) km/h, gusts \(Int(current.windGusts.rounded()))")
                .font(.system(.headline, design: .rounded))
        }

        Text(RainSummary.text(hours: forecast.hours, now: now, clock: forecast.clock))
            .font(.system(.title3, design: .rounded, weight: .bold)).foregroundStyle(Palette.ink)
            .panel(Palette.foam)
    }
}
