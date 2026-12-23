import SwiftUI

@main
struct WeathervaneApp: App {
    @State private var store: WeatherStore
    @State private var tab: RootView.Tab
    @State private var layout: CardStore

    init() {
        #if DEBUG
        // Used by the build to take screenshots: --sample --tab warnings --cards chart:wind,uv
        let arguments = ProcessInfo.processInfo.arguments
        if arguments.contains("--sample") {
            _store = State(initialValue: WeatherStore(sample: .hamburg()))
            let name = arguments.firstIndex(of: "--tab").map { arguments[$0 + 1] } ?? "today"
            _tab = State(initialValue: RootView.Tab(rawValue: name) ?? .today)
            var cards = CardStore.standard
            if let i = arguments.firstIndex(of: "--cards") {
                let parts = arguments[i + 1].split(separator: ":")
                cards = parts[1].split(separator: ",").compactMap { CardKind(rawValue: String($0)) }.map {
                    var card = CardSettings($0)
                    card.style = CardStyle(rawValue: String(parts[0])) ?? .details
                    card.compact = parts[0] == "compact"
                    card.temperature = .both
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
    }

    var body: some Scene {
        WindowGroup {
            RootView(tab: $tab)
                .environment(store)
                .environment(layout)
                .preferredColorScheme(.dark)
        }
    }
}
