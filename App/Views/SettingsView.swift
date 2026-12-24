import SwiftUI

struct SettingsView: View {
    @Environment(WeatherStore.self) private var store
    @AppStorage(BackdropStyle.key) private var background = BackdropStyle.sky
    @State private var showsIcons = Self.isAsked("--app-icons")
    @State private var showsBackgrounds = Self.isAsked("--backgrounds")

    /// Opened straight away for the build's screenshots.
    private static func isAsked(_ argument: String) -> Bool {
        #if DEBUG
        ProcessInfo.processInfo.arguments.contains(argument)
        #else
        false
        #endif
    }

    var body: some View {
        @Bindable var store = store
        NavigationStack {
            Form {
                Group {
                Section {
                    Button { showsBackgrounds = true } label: {
                        HStack {
                            Text("Background")
                            Spacer()
                            Text(background.name).foregroundStyle(Palette.muted)
                            Image(systemName: "chevron.right").foregroundStyle(Palette.muted)
                        }
                    }
                    Button { showsIcons = true } label: {
                        HStack {
                            Text("App icon")
                            Spacer()
                            Image(systemName: "chevron.right").foregroundStyle(Palette.muted)
                        }
                    }
                }
                Section {
                    Picker("Use for everything", selection: $store.choices.everything) {
                        if store.choices.everything == nil { Text("Mixed").tag(WeatherSource?.none) }
                        ForEach(WeatherSource.allCases) { Text($0.name).tag(WeatherSource?.some($0)) }
                    }
                }
                Section {
                    ForEach(SourceChoices.groups, id: \.title) { group in
                        picker(group.title, $store.choices[dynamicMember: group.path])
                    }
                } header: {
                    Text("Mix and match")
                } footer: {
                    Text("DWD stations only cover Germany and nearby. Where a source has no value, Automatic fills the gap and the Today screen says so.")
                }
                Section("Only one source") {
                    LabeledContent("Air quality", value: "Open-Meteo")
                    LabeledContent("UV, sunrise, sunset", value: "Open-Meteo")
                    LabeledContent("Warnings", value: "DWD")
                }
                }
                .listRowBackground(Palette.deep)
            }
            .pickerStyle(.menu)  // A pushed list would not have the app's background.
            .scrollContentBackground(.hidden)
            .background(Palette.ink.ignoresSafeArea())
            .navigationTitle("Settings")
            .navigationDestination(isPresented: $showsIcons) { AppIconView() }
            .navigationDestination(isPresented: $showsBackgrounds) { BackgroundView() }
        }
        .foregroundStyle(.primary)
    }

    private func picker(_ title: String, _ selection: Binding<WeatherSource>) -> some View {
        Picker(title, selection: selection) {
            ForEach(WeatherSource.allCases) { Text($0.name).tag($0) }
        }
    }
}
