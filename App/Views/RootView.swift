import SwiftUI

struct RootView: View {
    enum Tab: String { case today, days, warnings, settings }

    @Environment(WeatherStore.self) private var store
    @Environment(\.scenePhase) private var phase
    @Binding var tab: Tab
    @State private var isSearching = false

    var body: some View {
        Group {
            if store.place == nil {
                WelcomeView(isSearching: $isSearching)
            } else {
                TabView(selection: $tab) {
                    TodayView(isSearching: $isSearching) { tab = .warnings }
                        .tabItem { Label("Today", systemImage: "house") }.tag(Tab.today)
                    DaysView()
                        .tabItem { Label("Ten days", systemImage: "calendar") }.tag(Tab.days)
                    WarningsView()
                        .tabItem { Label("Warnings", systemImage: "exclamationmark.triangle") }.tag(Tab.warnings)
                        .badge(warningCount)
                    SettingsView()
                        .tabItem { Label("Settings", systemImage: "gearshape") }.tag(Tab.settings)
                }
            }
        }
        .foregroundStyle(Palette.foam)
        .sheet(isPresented: $isSearching) { PlaceSearchView() }
        // On coming to the front, then every few minutes while the app stays open.
        .task(id: phase) {
            while phase == .active, !Task.isCancelled {
                // In a task of its own, so that a glance at the notifications doesn't cancel it.
                await Task { await store.refreshIfOld() }.value
                try? await Task.sleep(for: .seconds(300))
            }
        }
    }

    private var warningCount: Int {
        guard case .loaded(let list) = store.warnings else { return 0 }
        return list.filter { $0.isActive(at: .now) }.count
    }
}

struct WelcomeView: View {
    @Environment(WeatherStore.self) private var store
    @Binding var isSearching: Bool

    var body: some View {
        VStack(spacing: 16) {
            Spacer()
            Image(systemName: "cloud.sun.fill").symbolRenderingMode(.multicolor)
                .font(.system(size: 130)).accessibilityHidden(true)
            Text("Where should I look?").font(.system(.largeTitle, design: .rounded, weight: .heavy))
                .multilineTextAlignment(.center)
            if let problem = store.problem { Text(problem).multilineTextAlignment(.center) }
            Spacer()
            Button { Task { await store.useCurrentLocation() } } label: {
                Group { if store.isLoading { ProgressView() } else { Text("Use my location") } }
                    .frame(maxWidth: .infinity, minHeight: 36)
            }
            .buttonStyle(.borderedProminent).foregroundStyle(Palette.ink).disabled(store.isLoading)
            Button { isSearching = true } label: { Text("Search for a place").frame(maxWidth: .infinity, minHeight: 36) }
                .buttonStyle(.bordered)
        }
        .padding(24)
        .frame(maxWidth: .infinity, maxHeight: .infinity)
        .background(Palette.ink.ignoresSafeArea())
    }
}

/// Shown while there is no forecast at all.
struct NoForecastView: View {
    @Environment(WeatherStore.self) private var store
    var body: some View {
        VStack(spacing: 16) {
            if let problem = store.problem {
                Text(problem).multilineTextAlignment(.center)
                Button("Try again") { Task { await store.refresh() } }.buttonStyle(.bordered)
            } else {
                ProgressView("Loading forecast")
            }
        }
        .frame(maxWidth: .infinity).padding(.vertical, 120)
    }
}

struct PlaceSearchView: View {
    @Environment(WeatherStore.self) private var store
    @Environment(\.dismiss) private var dismiss
    @State private var text = ""
    @State private var results: [Place] = []
    @State private var message: String?

    var body: some View {
        NavigationStack {
            List {
                Button("Use my location", systemImage: "location") {
                    dismiss()
                    Task { await store.useCurrentLocation() }
                }
                ForEach(results, id: \.self) { place in
                    Button {
                        dismiss()
                        Task { await store.select(place) }
                    } label: {
                        VStack(alignment: .leading) {
                            Text(place.name).font(.headline)
                            Text(place.detail).font(.subheadline).foregroundStyle(.secondary)
                        }
                    }
                }
                if let message { Text(message).foregroundStyle(.secondary) }
            }
            .searchable(text: $text, placement: .navigationBarDrawer(displayMode: .always), prompt: "Town or postcode")
            .navigationTitle("Places").navigationBarTitleDisplayMode(.inline)
            .toolbar { ToolbarItem(placement: .cancellationAction) { Button("Close") { dismiss() } } }
            .task(id: text) { await search() }
        }
        .foregroundStyle(.primary)
    }

    private func search() async {
        let query = text.trimmingCharacters(in: .whitespaces)
        message = nil
        guard query.count >= 2 else { results = []; return }
        try? await Task.sleep(for: .milliseconds(300))
        guard !Task.isCancelled else { return }
        do {
            let found = try await OpenMeteo.search(query)
            guard !Task.isCancelled else { return }
            results = found
            message = found.isEmpty ? "No places found." : nil
        } catch {
            guard !Task.isCancelled else { return }
            results = []
            message = "Couldn’t search. Check your connection."
        }
    }
}
