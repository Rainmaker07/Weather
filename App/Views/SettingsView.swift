import SwiftUI

struct SettingsView: View {
    @Environment(WeatherStore.self) private var store

    var body: some View {
        @Bindable var store = store
        NavigationStack {
            Form {
                Group {
                Section {
                    Picker("Use for everything", selection: $store.choices.everything) {
                        if store.choices.everything == nil { Text("Mixed").tag(WeatherSource?.none) }
                        ForEach(WeatherSource.allCases) { Text($0.name).tag(WeatherSource?.some($0)) }
                    }
                }
                Section {
                    picker("Temperature and feels like", $store.choices.temperature)
                    picker("Conditions", $store.choices.conditions)
                    picker("Rain and snow", $store.choices.rain)
                    picker("Wind", $store.choices.wind)
                    picker("Humidity", $store.choices.humidity)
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
        }
        .foregroundStyle(.primary)
    }

    private func picker(_ title: String, _ selection: Binding<WeatherSource>) -> some View {
        Picker(title, selection: selection) {
            ForEach(WeatherSource.allCases) { Text($0.name).tag($0) }
        }
    }
}
