import SwiftUI

/// Saved places, and the search that adds to them.
struct PlaceSearchView: View {
    @Environment(WeatherStore.self) private var store
    @Environment(\.dismiss) private var dismiss
    @State private var text = ""
    @State private var results: [Place] = []
    @State private var message: String?

    var body: some View {
        NavigationStack {
            List {
                Group {
                    if text.trimmingCharacters(in: .whitespaces).count < 2 {
                        Button("Use my location", systemImage: "location") {
                            dismiss()
                            Task { await store.useCurrentLocation() }
                        }
                        if !store.places.isEmpty {
                            Section {
                                ForEach(store.places, id: \.self) { row($0) }
                                    .onDelete { store.removePlaces(at: $0) }
                                    .onMove { store.movePlaces(from: $0, to: $1) }
                            } header: {
                                Text("Saved places")
                            } footer: {
                                Text("Swipe sideways at the top of Today to go from one to the next. Swipe a place here to remove it.")
                            }
                        }
                    } else {
                        ForEach(results, id: \.self) { row($0) }
                        if let message { Text(message).foregroundStyle(Palette.muted) }
                    }
                }
                .listRowBackground(Palette.deep)
            }
            .scrollContentBackground(.hidden)
            .background(Palette.ink.ignoresSafeArea())
            .searchable(text: $text, placement: .navigationBarDrawer(displayMode: .always), prompt: "Town or postcode")
            .navigationTitle("Places").navigationBarTitleDisplayMode(.inline)
            .toolbar {
                ToolbarItem(placement: .cancellationAction) { Button("Close") { dismiss() } }
                ToolbarItem(placement: .primaryAction) { EditButton() }
            }
            .task(id: text) { await search() }
        }
        .foregroundStyle(Palette.foam)
    }

    private func row(_ place: Place) -> some View {
        Button {
            dismiss()
            // Only the first is kept unasked; the others have a Save button on the Today screen.
            if store.pages.isEmpty { store.save(place) }
            Task { await store.select(place) }
        } label: {
            VStack(alignment: .leading) {
                Text(place.name).font(.headline)
                Text(place.detail).font(.subheadline).foregroundStyle(Palette.muted)
            }
        }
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
