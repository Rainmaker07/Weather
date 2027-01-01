import SwiftUI
import UIKit

struct SettingsView: View {
    enum Page: String, Hashable { case background, icons, sources, compare, notifications, widgets }

    @Environment(WeatherStore.self) private var store
    @AppStorage(BackdropStyle.key) private var background = BackdropStyle.sky
    @AppStorage("hoursOnTop") private var hoursOnTop = true
    @State private var path = SettingsView.startingPath
    @State private var showsPlaces = LaunchArgument.value("--page") == "places"
    @State private var showsCards = LaunchArgument.value("--page") == "cards"

    /// Opened straight away for the build's screenshots.
    private static var startingPath: [Page] {
        if LaunchArgument.isSet("--app-icons") { return [.icons] }
        if LaunchArgument.isSet("--backgrounds") { return [.background] }
        return LaunchArgument.value("--page").flatMap(Page.init(rawValue:)).map { [$0] } ?? []
    }

    var body: some View {
        NavigationStack(path: $path) {
            Form {
                Group {
                    Section("Look") {
                        row("Background", background.name) { path = [.background] }
                        row("App icon") { path = [.icons] }
                        row("Cards and layouts") { showsCards = true }
                        Toggle("Hours at the top of Today", isOn: $hoursOnTop)
                    }
                    Section("Weather") {
                        row("Places", "\(store.places.count)") { showsPlaces = true }
                        row("Sources", store.choices.everything?.name ?? "Mixed") { path = [.sources] }
                        row("Compare sources") { path = [.compare] }
                    }
                    Section {
                        row("Notifications", Notifier.shared.settings.isOn ? "On" : "Off") { path = [.notifications] }
                    } footer: {
                        Text("To add a widget, hold your Home Screen or Lock Screen and look for Petrichor.")
                    }
                }
                .listRowBackground(Palette.glass)
            }
            .scrollContentBackground(.hidden)
            .screenBackground()
            .navigationTitle("Settings")
            .navigationDestination(for: Page.self) { page in
                switch page {
                case .background: BackgroundView()
                case .icons: AppIconView()
                case .sources: SourcesView()
                case .compare: CompareView()
                case .notifications: NotificationsView()
                case .widgets:
                    #if DEBUG
                    WidgetGallery()
                    #else
                    EmptyView()
                    #endif
                }
            }
        }
        .foregroundStyle(.primary)
        .sheet(isPresented: $showsPlaces) { PlaceSearchView() }
        .sheet(isPresented: $showsCards) { CardListView() }
    }

    private func row(_ title: String, _ value: String = "", open: @escaping () -> Void) -> some View {
        Button(action: open) {
            HStack {
                Text(title)
                Spacer()
                Text(value).foregroundStyle(Palette.muted)
                Image(systemName: "chevron.right").foregroundStyle(Palette.muted)
            }
        }
    }
}

struct SourcesView: View {
    @Environment(WeatherStore.self) private var store

    var body: some View {
        @Bindable var store = store
        Form {
            Group {
                Section {
                    Picker("Use for everything", selection: $store.choices.everything) {
                        if store.choices.everything == nil { Text("Mixed").tag(WeatherSource?.none) }
                        ForEach(WeatherSource.allCases) { Text($0.name).tag(WeatherSource?.some($0)) }
                    }
                } footer: {
                    Text("Automatic is Open-Meteo’s best model for the place.")
                }
                Section {
                    ForEach(SourceChoices.groups, id: \.title) { group in
                        Picker(group.title, selection: $store.choices[dynamicMember: group.path]) {
                            ForEach(WeatherSource.allCases) { Text($0.name).tag($0) }
                        }
                    }
                } header: {
                    Text("Mix and match")
                } footer: {
                    Text("DWD stations only cover Germany and nearby. Where a source has no value, Automatic fills the gap and the Today screen says so.")
                }
                Section("Only one source") {
                    LabeledContent("Air quality", value: "Open-Meteo")
                    LabeledContent("UV, sunrise, sunset", value: "Open-Meteo")
                    LabeledContent("Warnings and radar", value: "DWD")
                }
            }
            .listRowBackground(Palette.deep)
        }
        .pickerStyle(.menu)  // A pushed list would not have the app's background.
        .scrollContentBackground(.hidden)
        .background(Palette.ink.ignoresSafeArea())
        .navigationTitle("Sources")
    }
}

struct NotificationsView: View {
    @Environment(WeatherStore.self) private var store
    @Bindable private var notifier = Notifier.shared
    @State private var server = Notifier.shared.settings.server
    @State private var key = Notifier.shared.settings.key

    var body: some View {
        Form {
            Group {
                Section {
                    Toggle("Rain about to start", isOn: $notifier.settings.rain)
                    Toggle("Weather warnings", isOn: $notifier.settings.warnings)
                    if notifier.settings.warnings {
                        Picker("Which warnings", selection: $notifier.settings.level) {
                            Text("All").tag(1)
                            Text("Level 2 and up").tag(2)
                            Text("Severe (3 and 4)").tag(3)
                        }
                    }
                    Picker("For", selection: $notifier.settings.place) {
                        Text(store.here != nil ? "My location" : store.places.first?.name ?? "The place on screen")
                            .tag(Place?.none)
                        ForEach(store.places, id: \.self) { Text($0.name).tag(Place?.some($0)) }
                    }
                    if notifier.isDenied {
                        Link("Allow notifications in iPhone Settings", destination: URL(string: UIApplication.openSettingsURLString)!)
                    }
                } footer: {
                    Text("Looking at other places doesn’t change this. Without a push server the phone checks only when iOS lets it, which can be hours apart.")
                }
                Section {
                    TextField("https://…", text: $server)
                        .textInputAutocapitalization(.never).autocorrectionDisabled().keyboardType(.URL)
                    SecureField("Key", text: $key)
                    Button("Connect") { Task { await notifier.connect(server: server, key: key) } }
                    status
                } header: {
                    Text("Push server (optional)")
                } footer: {
                    Text("Your own server, which checks every few minutes and sends on time. It is told the place, rounded to about 1 km.")
                }
            }
            .listRowBackground(Palette.deep)
        }
        .scrollContentBackground(.hidden)
        .background(Palette.ink.ignoresSafeArea())
        .navigationTitle("Notifications")
        .onChange(of: notifier.settings.rain) { Task { await notifier.apply() } }
        .onChange(of: notifier.settings.warnings) { Task { await notifier.apply() } }
        .onChange(of: notifier.settings.level) { Task { await notifier.register() } }
        .onChange(of: notifier.settings.place) { Task { await notifier.register() } }
    }

    @ViewBuilder
    private var status: some View {
        switch notifier.server {
        case .none: EmptyView()
        case .connecting: Text("Connecting…")
        case .connected: Label("Connected", systemImage: "checkmark.circle")
        case .ready: Label("Connected. Turn a notification on to use it.", systemImage: "checkmark.circle")
        case .failed(let why): Label(why, systemImage: "exclamationmark.circle")
        }
    }
}
