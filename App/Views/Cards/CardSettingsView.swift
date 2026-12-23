import SwiftUI

/// One card's settings, with the card itself at the top as a preview.
struct CardSettingsView: View {
    @Environment(WeatherStore.self) private var store
    @Environment(CardStore.self) private var layout
    var kind: CardKind

    var body: some View {
        Form {
            if let index = layout.cards.firstIndex(where: { $0.kind == kind }) {
                settings(Bindable(layout).cards[index], layout.cards[index])
            }
        }
        .scrollContentBackground(.hidden)
        .background(Palette.ink.ignoresSafeArea())
        .navigationTitle(kind.title)
        .navigationBarTitleDisplayMode(.inline)
    }

    @ViewBuilder
    private func settings(_ card: Binding<CardSettings>, _ value: CardSettings) -> some View {
        if let forecast = store.forecast {
            Section("Preview") {
                CardView(card: value, forecast: forecast)
                    .listRowInsets(EdgeInsets()).listRowBackground(Color.clear)
            }
        }
        Group {
            Section("Appearance") {
                if !kind.styles.isEmpty {
                    Picker("Style", selection: card.style) {
                        ForEach(kind.styles) { Text($0.name).tag($0) }
                    }
                    .pickerStyle(.segmented)
                }
                Toggle("Compact", isOn: card.compact)
            }
            options(card, value)
            if kind == .dataGrid {
                Section("Shown") {
                    ForEach(value.points) { Text($0.title) }
                        .onMove { card.wrappedValue.points.move(fromOffsets: $0, toOffset: $1) }
                        .onDelete { card.wrappedValue.points.remove(atOffsets: $0) }
                }
                Section("Add") {
                    ForEach(DataPoint.allCases.filter { !value.points.contains($0) }) { point in
                        Button { card.wrappedValue.points.append(point) } label: {
                            Label(point.title, systemImage: "plus.circle.fill")
                        }
                    }
                }
            }
        }
        .listRowBackground(Palette.deep)
    }

    @ViewBuilder
    private func options(_ card: Binding<CardSettings>, _ value: CardSettings) -> some View {
        switch (kind, value.style) {
        case (.temperature, _):
            Section("Show") {
                Picker("Show", selection: card.temperature) {
                    ForEach(TemperatureShown.allCases) { Text($0.name).tag($0) }
                }
                .pickerStyle(.segmented)
            }
        case (.precipitation, .chart), (.precipitation, .icons):
            Section { Toggle("Show probability", isOn: card.showProbability) }
        case (.wind, .chart), (.wind, .icons):
            Section { Toggle("Show gusts", isOn: card.showGusts) }
        case (.humidity, .chart):
            Section { Toggle("Show dew point", isOn: card.showDewPoint) }
        default:
            EmptyView()
        }
    }
}
