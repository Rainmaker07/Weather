import SwiftUI

@main
struct WeathervaneApp: App {
    @UIApplicationDelegateAdaptor private var appDelegate: AppDelegate
    @Environment(\.scenePhase) private var phase
    @State private var store: WeatherStore
    @State private var tab: RootView.Tab
    @State private var layout: CardStore
    @State private var records: RecordStore

    init() {
        #if DEBUG
        // Used by the build to take screenshots: --sample --tab warnings --cards chart:wind,uv
        let arguments = ProcessInfo.processInfo.arguments
        if arguments.contains("--sample") {
            _store = State(initialValue: WeatherStore(sample: .hamburg()))
            _records = State(initialValue: RecordStore(sample: .hamburg()))
            let name = arguments.firstIndex(of: "--tab").map { arguments[$0 + 1] } ?? "today"
            _tab = State(initialValue: RootView.Tab(rawValue: name) ?? .today)
            var cards = CardStore.standard
            if let i = arguments.firstIndex(of: "--cards") {
                let parts = arguments[i + 1].split(separator: ":")
                cards = parts[1].split(separator: ",").compactMap { CardKind(rawValue: String($0)) }.map {
                    var card = CardSettings($0)
                    card.style = CardStyle(rawValue: String(parts[0])) ?? .details
                    card.compact = parts[0] == "compact"
                    card.tile = parts[0] == "tile"
                    card.temperature = .both
                    card.alwaysShow = true
                    return card
                }
            }
            _layout = State(initialValue: CardStore(sample: cards))
            return
        }
        #endif
        _store = State(initialValue: WeatherStore())
        _tab = State(initialValue: .today)
        _layout = State(initialValue: CardStore())
        _records = State(initialValue: RecordStore())
    }

    var body: some Scene {
        WindowGroup {
            RootView(tab: $tab)
                .environment(store)
                .environment(layout)
                .environment(records)
                .preferredColorScheme(.dark)
        }
        .onChange(of: phase) { _, phase in
            if phase == .background { Notifier.shared.schedule() }
            // The push address can change, and the permission can have been taken away.
            if phase == .active, Notifier.shared.settings.isOn { Task { await Notifier.shared.apply() } }
        }
        .backgroundTask(.appRefresh(Notifier.task)) { await Notifier.shared.check() }
    }
}
