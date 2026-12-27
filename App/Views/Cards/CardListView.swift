import SwiftUI

/// Add, remove and reorder the cards.
struct CardListView: View {
    @Environment(CardStore.self) private var layout
    @Environment(\.dismiss) private var dismiss
    @State private var editMode = EditMode.inactive
    @State private var chosen: CardLayout?

    var body: some View {
        NavigationStack {
            List {
                Group {
                    Section {
                        ForEach(layout.cards) { card in
                            NavigationLink(value: card.kind) { Label(card.kind.title, systemImage: card.kind.icon) }
                        }
                        .onMove { layout.cards.move(fromOffsets: $0, toOffset: $1) }
                        .onDelete { layout.cards.remove(atOffsets: $0) }
                    } header: {
                        Text("On the Today screen")
                    } footer: {
                        Text("Tap a card to set how it looks. Swipe to remove it, or use Edit to reorder.")
                    }
                    if !layout.hidden.isEmpty {
                        Section("Add a card") {
                            ForEach(layout.hidden) { kind in
                                Button { layout.cards.append(CardSettings(kind)) } label: {
                                    Label(kind.title, systemImage: "plus.circle.fill")
                                }
                            }
                        }
                    }
                    Section("Ready-made layouts") {
                        ForEach(CardLayout.allCases) { item in
                            Button { chosen = item } label: {
                                VStack(alignment: .leading) {
                                    Text(item.name).font(.headline)
                                    Text(item.about).font(.footnote).foregroundStyle(Palette.muted)
                                }
                            }
                        }
                    }
                }
                .listRowBackground(Palette.deep)
            }
            .scrollContentBackground(.hidden)
            .background(Palette.ink.ignoresSafeArea())
            .navigationTitle("Cards")
            .navigationBarTitleDisplayMode(.inline)
            .navigationDestination(for: CardKind.self) { CardSettingsView(kind: $0) }
            .toolbar {
                ToolbarItem(placement: .topBarLeading) { EditButton() }
                ToolbarItem(placement: .topBarTrailing) { Button("Done") { dismiss() } }
            }
            .environment(\.editMode, $editMode)
            .alert("Replace your cards?", isPresented: Binding(get: { chosen != nil }, set: { if !$0 { chosen = nil } }),
                   presenting: chosen) { item in
                Button("Use \(item.name)") { layout.cards = item.cards }
                Button("Cancel", role: .cancel) {}
            } message: { item in
                Text("The cards and their settings become those of the \(item.name) layout.")
            }
        }
    }
}
