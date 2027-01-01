import SwiftUI

struct WarningsView: View {
    @Environment(WeatherStore.self) private var store

    var body: some View {
        ScrollView {
            VStack(alignment: .leading, spacing: 12) {
                Text("Warnings").font(.system(.largeTitle, design: .rounded, weight: .heavy))
                switch store.warnings {
                case .loading:
                    ProgressView("Checking for warnings").frame(maxWidth: .infinity).padding(.vertical, 80)
                case .failed:
                    VStack(alignment: .leading, spacing: 12) {
                        Text("Couldn’t check for warnings").font(.system(.title3, design: .rounded, weight: .bold))
                        Text("There may be active warnings. Try again, or check dwd.de.")
                        Button("Try again") { Task { await store.refresh() } }.buttonStyle(.bordered)
                    }
                    .panel()
                case .outsideGermany:
                    Text("Official warnings cover Germany only. For \(store.place?.name ?? "this place"), check the local weather service.")
                        .panel()
                case .loaded:
                    let active = store.warnings.active(at: .now)
                    if store.warningsFailed {
                        Label("Couldn’t check for newer warnings. These may be out of date.", systemImage: "wifi.slash").panel()
                    }
                    if active.isEmpty {
                        Label("No DWD warnings for \(store.place?.name ?? "this place").", systemImage: "checkmark.circle").panel()
                    }
                    ForEach(active) { card($0) }
                }
                Link("Source: Deutscher Wetterdienst, via Bright Sky", destination: URL(string: "https://www.dwd.de/warnungen")!)
                    .font(.footnote).underline()
            }
            .padding(16)
        }
        .refreshable { await Task { await store.refresh() }.value }
        .screenBackground()
    }

    private func card(_ warning: WeatherWarning) -> some View {
        let tint = Palette.warning(warning.level)
        return VStack(alignment: .leading, spacing: 8) {
            Text(warning.title).font(.system(.title2, design: .rounded, weight: .heavy)).foregroundStyle(tint)
            if let level = warning.level { Text("Level \(level) of 4").fontWeight(.semibold) }
            Text(times(warning)).fontWeight(.semibold)
            Text(warning.text)
            if let instruction = warning.instruction, !instruction.isEmpty { Text(instruction) }
        }
        // The same look as the alert on the Today screen.
        .panel()
        .overlay { RoundedRectangle(cornerRadius: 20, style: .continuous).strokeBorder(tint, lineWidth: 2) }
        .accessibilityElement(children: .combine)
    }

    private func times(_ warning: WeatherWarning) -> String {
        var style = Date.FormatStyle.dateTime.weekday(.abbreviated).hour().minute()
        style.timeZone = store.forecast?.timeZone ?? TimeZone(identifier: "Europe/Berlin")!
        let start = warning.onset.formatted(style)
        return warning.expires.map { "\(start) to \($0.formatted(style))" } ?? "From \(start)"
    }
}
