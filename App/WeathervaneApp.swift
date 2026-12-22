import SwiftUI

@main
struct WeathervaneApp: App {
    @State private var store: WeatherStore
    @State private var tab: RootView.Tab

    init() {
        #if DEBUG
        // Used by the build to take screenshots: --sample --tab warnings
        let arguments = ProcessInfo.processInfo.arguments
        if arguments.contains("--sample") {
            _store = State(initialValue: WeatherStore(sample: .hamburg()))
            let name = arguments.firstIndex(of: "--tab").map { arguments[$0 + 1] } ?? "today"
            _tab = State(initialValue: RootView.Tab(rawValue: name) ?? .today)
            return
        }
        #endif
        _store = State(initialValue: WeatherStore())
        _tab = State(initialValue: .today)
    }

    var body: some Scene {
        WindowGroup {
            RootView(tab: $tab)
                .environment(store)
                .preferredColorScheme(.dark)
        }
    }
}
