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
        if LaunchArgument.isSet("--sample") {
            _store = State(initialValue: WeatherStore(sample: .hamburg()))
            _records = State(initialValue: RecordStore(sample: .hamburg()))
            _tab = State(initialValue: LaunchArgument.value("--tab").flatMap(RootView.Tab.init(rawValue:)) ?? .today)
            _layout = State(initialValue: CardStore(sample: LaunchArgument.cards ?? CardStore.standard))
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
