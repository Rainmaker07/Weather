import SwiftUI
import WeatherKit

/// Apple requires its mark and a link to the other data sources wherever its weather is shown.
struct AppleWeatherCredit: View {
    @State private var attribution: WeatherAttribution?

    var body: some View {
        Link(destination: attribution?.legalPageURL ?? URL(string: "https://weatherkit.apple.com/legal-attribution.html")!) {
            VStack(spacing: 4) {
                AsyncImage(url: attribution?.combinedMarkDarkURL) { image in
                    image.resizable().scaledToFit()
                } placeholder: {
                    Text("\u{F8FF} Weather")
                }
                .frame(height: 16)
                Text("Other data sources").underline()
            }
        }
        .accessibilityLabel("Apple Weather, and its other data sources")
        .task { attribution = try? await WeatherService.shared.attribution }
    }
}
