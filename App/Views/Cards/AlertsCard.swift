import SwiftUI

/// Active DWD warnings on the Today screen. A tap opens the Warnings tab.
struct AlertsCard: View {
    @Environment(\.cardColor) private var cardColor
    var card: CardSettings
    var warnings: [WeatherWarning]
    /// Times are those of the place, as on the Warnings tab.
    var zone = TimeZone.current
    var open: () -> Void

    private static let red = Color(red: 0.83, green: 0.16, blue: 0.16)

    var body: some View {
        // The time left has to count down while the app is open.
        TimelineView(.everyMinute) { _ in
            let active = warnings.filter { $0.isActive(at: .now) }
            // The most severe comes first.
            if let first = active.first {
                Button(action: open) { look(first, others: active.dropFirst().map(\.title)) }
                    .buttonStyle(.plain)
                    .accessibilityHint("Opens the Warnings tab")
            }
        }
    }

    @ViewBuilder
    private func look(_ first: WeatherWarning, others: [String]) -> some View {
        let padding: CGFloat = card.compact ? 10 : 16
        let count = others.isEmpty ? "" : "+\(others.count)"
        let tint = Palette.warning(first.level)
        let shape = RoundedRectangle(cornerRadius: 20, style: .continuous)
        Group {
            switch card.style {
            case .redCard:
                HStack {
                    VStack(alignment: .leading, spacing: 2) {
                        Text(first.title).font(.system(.headline, design: .rounded, weight: .heavy))
                        if !card.compact, !others.isEmpty {
                            Text("+\(others.count) other alert\(others.count == 1 ? "" : "s")").font(.subheadline)
                        }
                    }
                    Spacer()
                    Image(systemName: "chevron.right").fontWeight(.bold)
                }
                .foregroundStyle(.white).padding(padding)
                .background(Self.red, in: shape)
            case .justified:
                HStack {
                    Label(first.title, systemImage: "exclamationmark.triangle.fill")
                    Spacer()
                    Text("\(count) ›")
                }
                .font(.system(.headline, design: .rounded)).foregroundStyle(tint).padding(padding)
                .background(cardColor, in: shape)
            case .centred:
                Text(others.isEmpty ? first.title : "\(first.title)  |  \(count)")
                    .font(.system(.headline, design: .rounded)).foregroundStyle(tint)
                    .frame(maxWidth: .infinity).padding(padding)
                    .background(cardColor, in: shape)
            default:
                VStack(alignment: .leading, spacing: 4) {
                    Label(first.title, systemImage: "exclamationmark.triangle.fill")
                        .font(.system(.headline, design: .rounded, weight: .heavy)).foregroundStyle(tint)
                    let note = [timing(first), others.isEmpty ? nil : "Also: \(others.joined(separator: ", "))."]
                        .compactMap { $0 }.joined(separator: " ")
                    if !card.compact, !note.isEmpty { Text(note).font(.subheadline).foregroundStyle(Palette.foam) }
                }
                .frame(maxWidth: .infinity, alignment: .leading).padding(padding)
                .background(cardColor, in: shape)
                .overlay { shape.strokeBorder(tint, lineWidth: 2) }
            }
        }
        .multilineTextAlignment(.leading)
    }

    /// When a warning starts, or, once it is in force, when it ends.
    private func timing(_ warning: WeatherWarning) -> String? {
        if warning.onset > .now { return moment("Starts", warning.onset, "in ") }
        return warning.expires.map { moment("Expires", $0, "") }
    }

    private func moment(_ verb: String, _ date: Date, _ lead: String) -> String {
        var style = Date.FormatStyle(date: .omitted, time: .shortened)
        style.timeZone = zone
        let time = date.formatted(style)
        let minutes = Int(date.timeIntervalSinceNow / 60)
        let left = minutes < 60 ? "\(minutes) min" : "\(minutes / 60) h \(minutes % 60) min"
        var weekday = Date.FormatStyle.dateTime.weekday(.wide)
        weekday.timeZone = zone
        let day = Calendars.inZone(zone.identifier).isDateInToday(date) ? "today" : date.formatted(weekday)
        return "\(verb) at \(time) \(day) (\(lead)\(left))."
    }
}
