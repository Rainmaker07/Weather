import SwiftUI
import UIKit

/// The home screen icons to choose from. Each has an app icon set and a small "Preview" picture in the assets.
enum AppIconChoice: String, CaseIterable, Identifiable {
    case drop = "AppIcon"  // The default.
    case earth = "IconEarth", ripples = "IconRipples", isobars = "IconIsobars", sprout = "IconSprout"
    case letter = "IconLetter", vane = "IconVane", whale = "IconWhale", plane = "IconPlane"
    case compass = "IconCompass", rooster = "IconRooster", sunCloud = "IconSunCloud"

    var id: String { rawValue }

    /// What iOS calls it: nil is the default icon.
    var alternateName: String? { self == .drop ? nil : rawValue }

    var name: String {
        switch self {
        case .drop: "World in a drop"
        case .earth: "Rain on earth"
        case .ripples: "Ripples"
        case .isobars: "Isobars"
        case .sprout: "Sprout"
        case .letter: "Letter P"
        case .vane: "Weathervane"
        case .whale: "Whale"
        case .plane: "Paper plane"
        case .compass: "Compass"
        case .rooster: "Rooster"
        case .sunCloud: "Sun and cloud"
        }
    }
}

struct AppIconView: View {
    @State private var current = UIApplication.shared.alternateIconName
    @State private var failed = false

    var body: some View {
        ScrollView {
            LazyVGrid(columns: Array(repeating: GridItem(.flexible(), alignment: .top), count: 3), spacing: 20) {
                ForEach(AppIconChoice.allCases) { icon in button(icon) }
            }
            .padding()
        }
        .background(Palette.ink.ignoresSafeArea())
        .navigationTitle("App icon")
        .alert("Couldn’t change the icon", isPresented: $failed) {}
    }

    private func button(_ icon: AppIconChoice) -> some View {
        let isChosen = icon.alternateName == current
        return Button { Task { await choose(icon) } } label: {
            VStack(spacing: 6) {
                Image("Preview" + icon.rawValue)
                    .resizable().aspectRatio(1, contentMode: .fit)
                    .clipShape(RoundedRectangle(cornerRadius: 18, style: .continuous))
                    .overlay {
                        if isChosen {
                            RoundedRectangle(cornerRadius: 18, style: .continuous).stroke(Palette.sand, lineWidth: 4)
                        }
                    }
                Text(icon.name).font(.footnote.weight(isChosen ? .bold : .regular))
                    .multilineTextAlignment(.center)
            }
        }
        .buttonStyle(.plain)
        .accessibilityAddTraits(isChosen ? .isSelected : [])
    }

    private func choose(_ icon: AppIconChoice) async {
        guard icon.alternateName != current else { return }
        do {
            try await UIApplication.shared.setAlternateIconName(icon.alternateName)
            current = icon.alternateName
        } catch {
            failed = true
        }
    }
}
