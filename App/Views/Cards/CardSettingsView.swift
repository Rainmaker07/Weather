import SwiftUI

/// One card's settings, with the card itself at the top as a preview.
struct CardSettingsView: View {
    @Environment(WeatherStore.self) private var store
    @Environment(CardStore.self) private var layout
    var kind: CardKind
    /// Its own, or the Edit button would also switch the list of cards behind this screen.
    @State private var editMode = EditMode.inactive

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
        .environment(\.editMode, $editMode)
    }

    @ViewBuilder
    private func settings(_ card: Binding<CardSettings>, _ value: CardSettings) -> some View {
        if let forecast = store.forecast {
            Section("Preview") {
                Group {
                    if kind == .alerts {
                        AlertsCard(card: value, warnings: previewWarnings) {}
                    } else {
                        HStack(spacing: 12) {
                            CardView(card: value, forecast: forecast, pick: { card.wrappedValue.picked = $0 })
                            if value.isTile { Color.clear.frame(maxWidth: .infinity, maxHeight: 0) }
                        }
                    }
                }
                .listRowInsets(EdgeInsets()).listRowBackground(Color.clear)
            }
        }
        Group {
            Section {
                if kind.canBeTile { Toggle("Small tile", isOn: card.tile) }
                // A small tile has one look.
                if value.isTile {
                    EmptyView()
                } else if kind.styles.count > 3 {
                    Picker("Style", selection: card.style) {
                        ForEach(kind.styles) { Text($0.name).tag($0) }
                    }
                    .pickerStyle(.menu)
                } else if !kind.styles.isEmpty {
                    Picker("Style", selection: card.style) {
                        ForEach(kind.styles) { Text($0.name).tag($0) }
                    }
                    .pickerStyle(.segmented)
                }
                if !value.isTile { Toggle("Compact", isOn: card.compact) }
            } header: {
                Text("Appearance")
            } footer: {
                if value.isTile { Text("Two small tiles that follow each other in your card order share a row.") }
            }
            if !value.isTile || kind == .temperature { options(card, value) }
            if kind == .activities {
                Section {
                    ForEach(value.activities) { choice in
                        NavigationLink {
                            ActivitySettingsView(choice: activity(card, choice))
                        } label: {
                            Label(choice.activity.title, systemImage: choice.activity.icon)
                        }
                    }
                    .onMove { card.wrappedValue.activities.move(fromOffsets: $0, toOffset: $1) }
                    .onDelete { card.wrappedValue.activities.remove(atOffsets: $0) }
                } header: {
                    editable("Activities")
                } footer: {
                    Text("Tap one to set how fussy to be. The times are a rough guide.")
                }
                Section("Add") {
                    ForEach(Activity.allCases.filter { item in !value.activities.contains { $0.activity == item } }) { item in
                        Button { card.wrappedValue.activities.append(ActivityChoice(activity: item)) } label: {
                            Label(item.title, systemImage: "plus.circle.fill")
                        }
                    }
                }
            }
            if kind == .dataGrid {
                Section {
                    ForEach(value.points) { Text($0.title) }
                        .onMove { card.wrappedValue.points.move(fromOffsets: $0, toOffset: $1) }
                        .onDelete { card.wrappedValue.points.remove(atOffsets: $0) }
                } header: {
                    editable("Shown")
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
        case (.hourly, _):
            if value.style == .horizontalChart || value.style == .verticalChart {
                Section("Line") {
                    Toggle("Show data line", isOn: card.showLine)
                    Picker("Line colour", selection: card.lineColor) {
                        ForEach(LineColor.allCases) { Text($0.name).tag($0) }
                    }
                    if value.style == .horizontalChart { Toggle("Centre line on icon", isOn: card.lineOnIcon) }
                }
            }
            Section("Data") {
                Stepper("\(value.hourCount) hours", value: card.hourCount, in: 6...48, step: 6)
                Toggle("Sunrise and sunset", isOn: card.showSun)
                if value.style == .verticalChart || value.style == .verticalStack {
                    Toggle("Conditions as text", isOn: card.showConditionText)
                }
                Toggle("Value picker on the card", isOn: card.showValuePicker)
            }
            if !value.showValuePicker {
                Section("Data points") {
                    ForEach(HourValue.allCases) { item in
                        Toggle(item.title, isOn: contains(card.hourValues, item))
                    }
                }
            }
        case (.daily, _):
            Section("Data") {
                Picker("Temperature", selection: card.dayFeels) {
                    Text("Actual").tag(false)
                    Text("Feels like").tag(true)
                }
                Stepper("\(value.dayCount) days", value: card.dayCount, in: 3...10)
                Toggle("Show dates", isOn: card.showDates)
                Toggle("Show data line", isOn: card.showLine)
            }
            Section {
                ForEach(DayValue.allCases) { item in Toggle(item.title, isOn: contains(card.dayValues, item)) }
            } header: {
                Text("Data points")
            } footer: {
                Text("The Ten days tab uses the same style and data points.")
            }
        case (.rain, _):
            Section {
                Toggle("Chart and map switch", isOn: card.showMapToggle)
                Toggle("Always show", isOn: card.alwaysShow)
                if value.style == .line { Toggle("Smooth line", isOn: card.smoothLine) }
            } footer: {
                Text("With “Always show” off, the card appears only when rain is expected within the hour.")
            }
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

    private func editable(_ title: String) -> some View {
        HStack {
            Text(title)
            Spacer()
            EditButton()
        }
    }

    /// Looked up by name, so it stays right when the list is reordered.
    private func activity(_ card: Binding<CardSettings>, _ choice: ActivityChoice) -> Binding<ActivityChoice> {
        Binding(get: { card.wrappedValue.activities.first { $0.activity == choice.activity } ?? choice },
                set: { new in
            if let i = card.wrappedValue.activities.firstIndex(where: { $0.activity == choice.activity }) {
                card.wrappedValue.activities[i] = new
            }
        })
    }

    /// A switch that adds an item to a list or takes it out.
    private func contains<T: Equatable>(_ list: Binding<[T]>, _ item: T) -> Binding<Bool> {
        Binding(get: { list.wrappedValue.contains(item) }, set: { on in
            list.wrappedValue.removeAll { $0 == item }
            if on { list.wrappedValue.append(item) }
        })
    }

    /// Today's warnings, or a made-up one so the styles can still be seen.
    private var previewWarnings: [WeatherWarning] {
        let active = store.warnings.active(at: .now)
        if !active.isEmpty { return active }
        return [WeatherWarning(id: "preview", title: "Example warning", text: "", onset: .now,
                               expires: .now.addingTimeInterval(1740)),
                WeatherWarning(id: "preview2", title: "Wind", text: "", onset: .now)]
    }
}
