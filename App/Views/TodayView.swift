import SwiftUI

struct TodayView: View {
    @Environment(WeatherStore.self) private var store
    @Environment(CardStore.self) private var layout
    @Environment(RecordStore.self) private var records
    @Environment(\.scenePhase) private var scenePhase
    @Environment(\.accessibilityReduceMotion) private var reduceMotion
    /// The side the next place comes in from.
    @State private var slide = Edge.trailing
    @Binding var isSearching: Bool
    var openWarnings: () -> Void = {}
    @AppStorage(BackdropStyle.key) private var background = BackdropStyle.sky
    @AppStorage("hoursOnTop") private var hoursOnTop = true
    @State private var editing: CardKind?
    @State private var isArranging = false
    @State private var detail = LaunchArgument.detail

    var body: some View {
        ScrollView {
            // Cards below the screen are only built when they are scrolled to.
            LazyVStack(spacing: 12) {
                if let forecast = store.forecast {
                    content(forecast)
                } else {
                    header
                    NoForecastView()
                }
            }
            .id(store.page ?? -1)
            .transition(reduceMotion ? .opacity : .asymmetric(
                insertion: .move(edge: slide), removal: .move(edge: slide == .trailing ? .leading : .trailing)))
            .padding(.horizontal, 16).padding(.bottom, 24)
            .environment(\.cardColor, background == .plain || store.forecast == nil ? Palette.deep : Palette.glass)
            .environment(\.openDay, { detail = .day($0) })
        }
        .animation(.snappy(duration: 0.3), value: store.page)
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
                                fetchedAt: store.forecast?.fetchedAt)) {
            // Then every few minutes: the rain radar ages faster than the forecast. Only what is old is fetched.
            while !Task.isCancelled {
                await loadRecords()
                try? await Task.sleep(for: .seconds(300))
            }
        }
        .background(Backdrop(style: background, current: store.forecast?.current).ignoresSafeArea())
        .sheet(isPresented: $isArranging) { CardListView() }
        .sheet(item: $editing) { kind in
            NavigationStack {
                CardSettingsView(kind: kind)
                    .toolbar { Button("Done") { editing = nil } }
            }
        }
        .sheet(item: $detail) { DetailSheet(route: $0) }
    }

    private var header: some View {
        VStack(spacing: 4) {
            HStack {
                Button { isSearching = true } label: {
                    Label(store.place?.name ?? "", systemImage: store.place?.isCurrentLocation == true ? "location.fill" : "mappin")
                        .font(.system(.title3, design: .rounded, weight: .bold))
                }
                .buttonStyle(.plain)
                .accessibilityHint("Opens your places")
                Spacer()
                if store.isUnsaved, let place = store.place {
                    Button { store.save(place) } label: {
                        Label("Save", systemImage: "bookmark").font(.subheadline.weight(.semibold))
                            .padding(.horizontal, 12).frame(height: 44).background(Palette.ink, in: Capsule())
                    }
                    .accessibilityHint("Keeps this place to swipe to")
                }
                Button { isSearching = true } label: {
                    Image(systemName: "magnifyingglass").fontWeight(.bold).frame(width: 44, height: 44)
                        .background(Palette.ink, in: Circle())
                }
                .accessibilityLabel("Search places")
            }
            if store.pages.count > 1, let page = store.page {
                HStack(spacing: 6) {
                    ForEach(store.pages.indices, id: \.self) { i in
                        Circle().fill(i == page ? Palette.foam : Palette.foam.opacity(0.35)).frame(width: 6, height: 6)
                    }
                }
                .accessibilityElement()
                .accessibilityLabel("Place \(page + 1) of \(store.pages.count)")
                .accessibilityAdjustableAction { direction in
                    go(direction == .increment ? 1 : -1)
                }
            }
        }
    }

    /// Sideways on the top of the screen changes the place.
    private var swipe: some Gesture {
        DragGesture(minimumDistance: 30).onEnded { drag in
            let width = drag.translation.width
            guard abs(width) > 60, abs(width) > 2 * abs(drag.translation.height) else { return }
            go(width < 0 ? 1 : -1)
        }
    }

    private func go(_ by: Int) {
        slide = by > 0 ? .trailing : .leading
        Task { await store.step(by) }
    }

    private func cardView(_ card: CardSettings, _ forecast: Forecast) -> some View {
        let shape = RoundedRectangle(cornerRadius: 20, style: .continuous)
        return CardView(card: card, forecast: forecast) { value in
            if let i = layout.cards.firstIndex(where: { $0.kind == card.kind }) { layout.cards[i].picked = value }
        }
        .contentShape(shape)
        .onTapGesture { detail = DetailRoute(card.kind) ?? detail }
        .contentShape(.contextMenuPreview, shape)
        .contextMenu { menu(card) }
    }

    @ViewBuilder
    private func menu(_ card: CardSettings) -> some View {
        Button("Change", systemImage: "slider.horizontal.3") { editing = card.kind }
        let shown = layout.cards.filter(isShown).map(\.kind)
        Button("Move up", systemImage: "arrow.up") { layout.move(card.kind, by: -1, among: shown) }
        Button("Move down", systemImage: "arrow.down") { layout.move(card.kind, by: 1, among: shown) }
        Button("Remove", systemImage: "trash", role: .destructive) { layout.remove(card.kind) }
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
        (store.warningsFailed ? ["Couldn’t check for weather warnings."] : []) + (forecast.notes ?? [])
    }

    private var activeWarnings: [WeatherWarning] { store.warnings.active(at: .now) }

    private var cardsOnly: Bool { LaunchArgument.cards != nil }

    @ViewBuilder
    private func content(_ forecast: Forecast) -> some View {
        let shown = layout.cards.filter(isShown)
        // Warnings that lead the cards belong where they can't be missed.
        let pinned = !cardsOnly && shown.first?.kind == .alerts ? shown.first : nil
        VStack(spacing: 12) {
            header
            if !cardsOnly { current(forecast, roomy: pinned == nil) }
        }
        .frame(maxWidth: .infinity)
        .contentShape(Rectangle())
        .simultaneousGesture(swipe)  // Scrolling up and down must still work from here.

        if let pinned { alerts(pinned) }
        if !cardsOnly { hero(forecast) }

        if let problem = store.problem { Label(problem, systemImage: "exclamationmark.circle").panel() }
        ForEach(CardSettings.rows(pinned == nil ? shown : Array(shown.dropFirst())), id: \.first?.kind) { row in
            if row[0].kind == .alerts {
                alerts(row[0])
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

        if background == .plain {
            footer(forecast)
        } else {
            footer(forecast).panel()  // Small print is hard to read on a picture.
        }
    }

    private func alerts(_ card: CardSettings) -> some View {
        AlertsCard(card: card, warnings: activeWarnings, zone: store.forecast?.timeZone ?? .current, open: openWarnings)
            .contextMenu { menu(card) }
    }

    private func footer(_ forecast: Forecast) -> some View {
        VStack(spacing: 12) {
            Button { isArranging = true } label: {
                Label("Edit cards", systemImage: "square.stack").frame(maxWidth: .infinity, minHeight: 32)
            }
            .buttonStyle(.bordered)

            VStack(spacing: 4) {
                Text("Hold a card to change, move or remove it.").foregroundStyle(Palette.muted)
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
            .font(.footnote).multilineTextAlignment(.center).padding(.top, 4)
        }
        .frame(maxWidth: .infinity)
    }

    @ViewBuilder
    private func current(_ forecast: Forecast, roomy: Bool) -> some View {
        let current = forecast.current
        CurrentWeather(current: current, day: forecast.upcomingDays().first, size: roomy ? 104 : 84)
        // A warning needs this room, or the hours below it would not fit on the first screen.
        if !roomy {
            EmptyView()
        } else if background == .plain {
            // Hidden from VoiceOver: the header above already names the condition.
            WeatherSymbol(code: current.code, isDay: current.isDay)
                .font(.system(size: 100)).frame(height: 120)
                .accessibilityHidden(true)
        } else {
            Color.clear.frame(height: hoursOnTop ? 30 : 70)  // Room to see the weather itself.
        }
    }

    @ViewBuilder
    private func hero(_ forecast: Forecast) -> some View {
        let isPlain = background == .plain
        let sentence = Text(RainSummary.text(hours: forecast.hours, now: .now, clock: forecast.clock))
        if hoursOnTop {
            // One panel, so that the sentence and the hours both fit on the first screen.
            VStack(alignment: .leading, spacing: 10) {
                sentence.font(.system(.subheadline, design: .rounded, weight: .bold))
                HourlyCard(forecast: forecast, card: CardSettings(.hourly))
            }
            .panel()
            .contentShape(Rectangle())
            .onTapGesture { detail = .chart(.temperature) }
        } else {
            sentence.font(.system(.headline, design: .rounded)).foregroundStyle(isPlain ? Palette.ink : Palette.foam)
                .panel(isPlain ? Palette.foam : nil)
        }
    }
}
