import SwiftUI

/// The coming days, in one of four looks. Used on Today and on the Ten days tab.
struct DailyCard: View {
    @Environment(\.openDay) private var openDay
    var forecast: Forecast
    var card: CardSettings
    var count: Int

    private struct Entry: Identifiable {
        var day: Forecast.Day
        var name: String
        var fullName: String
        var date: String
        var low: Double
        var high: Double
        var id: Date { day.date }
    }

    private var entries: [Entry] {
        let calendar = forecast.calendar
        var wide = Date.FormatStyle.dateTime.weekday(.wide)
        var short = Date.FormatStyle.dateTime.day().month(.defaultDigits)
        wide.timeZone = forecast.timeZone
        short.timeZone = forecast.timeZone
        return forecast.upcomingDays().prefix(count).map { day in
            let today = calendar.isDateInToday(day.date)
            let feels = card.dayFeels ? forecast.feelsRange(on: day.date) : nil
            return Entry(day: day, name: today ? "Today" : forecast.weekday(day.date),
                         fullName: today ? "Today" : day.date.formatted(wide), date: day.date.formatted(short),
                         low: feels?.lowerBound ?? day.low, high: feels?.upperBound ?? day.high)
        }
    }

    var body: some View {
        let entries = entries
        let low = entries.map(\.low).min() ?? 0
        let high = max(entries.map(\.high).max() ?? 1, low + 1)
        VStack(alignment: .leading, spacing: 4) {
            if card.dayFeels { Text("Feels like").font(.footnote).foregroundStyle(Palette.muted) }
            switch card.style {
            case .horizontalChart: horizontalChart(entries, low, high)
            case .horizontalStack: horizontalStack(entries)
            case .verticalStack: rows(entries) { verticalStackRow($0, low, high) }
            default: rows(entries) { rangeRow($0, low, high) }
            }
        }
    }

    // MARK: Looks

    private func rows<Row: View>(_ entries: [Entry], @ViewBuilder row: @escaping (Entry) -> Row) -> some View {
        VStack(spacing: 0) {
            ForEach(entries) { entry in
                row(entry)
                    .contentShape(Rectangle())
                    .onTapGesture { openDay?(entry.day.date) }
                    .accessibilityElement(children: .ignore)
                    .accessibilityLabel(spoken(entry))
                    .accessibilityAddTraits(openDay == nil ? [] : .isButton)
                    .accessibilityAction { openDay?(entry.day.date) }
                if entry.id != entries.last?.id { Divider().overlay(Palette.track) }
            }
        }
    }

    private func rangeRow(_ entry: Entry, _ low: Double, _ high: Double) -> some View {
        VStack(spacing: 2) {
            HStack(spacing: 8) {
                VStack(alignment: .leading) {
                    Text(entry.name).font(.system(.headline, design: .rounded))
                    if card.showDates { Text(entry.date).font(.caption2).foregroundStyle(Palette.muted) }
                }
                .frame(width: 54, alignment: .leading)
                WeatherSymbol(code: entry.day.code).font(.title3).frame(width: 30)
                Text(entry.low.degrees).foregroundStyle(Palette.muted).frame(width: 36, alignment: .trailing)
                GeometryReader { box in
                    let unit = box.size.width / (high - low)
                    Capsule().fill(Palette.track)
                    if card.showLine {
                        Capsule().fill(LinearGradient(colors: [Palette.warmth(entry.low), Palette.warmth(entry.high)],
                                                      startPoint: .leading, endPoint: .trailing))
                            .frame(width: max((entry.high - entry.low) * unit, 8))
                            .offset(x: (entry.low - low) * unit)
                    }
                }
                .frame(height: 8)
                Text(entry.high.degrees).fontWeight(.bold).frame(width: 36, alignment: .trailing)
            }
            .lineLimit(1).minimumScaleFactor(0.6)
            values(entry)
        }
        .padding(.vertical, card.compact ? 4 : 9)
    }

    private func verticalStackRow(_ entry: Entry, _ low: Double, _ high: Double) -> some View {
        HStack(spacing: 10) {
            VStack(alignment: .leading, spacing: 3) {
                Text(entry.fullName).font(.system(.headline, design: .rounded))
                if card.showDates { Text(entry.date).font(.caption2).foregroundStyle(Palette.muted) }
                if card.showLine {
                    Capsule().fill(Palette.warmth(entry.high))
                        .frame(width: 24 + 70 * (entry.high - low) / (high - low), height: 3)
                }
                values(entry)
            }
            Spacer(minLength: 4)
            WeatherSymbol(code: entry.day.code).font(.title3).frame(width: 30)
            Text(entry.high.degrees).fontWeight(.bold).frame(width: 36, alignment: .trailing)
            Text(entry.low.degrees).foregroundStyle(Palette.muted).frame(width: 36, alignment: .trailing)
        }
        .padding(.vertical, card.compact ? 3 : 8)
    }

    private func horizontalStack(_ entries: [Entry]) -> some View {
        ScrollView(.horizontal, showsIndicators: false) {
            HStack(alignment: .top, spacing: card.compact ? 14 : 20) {
                ForEach(entries) { entry in
                    VStack(spacing: card.compact ? 3 : 6) {
                        heading(entry)
                        WeatherSymbol(code: entry.day.code).font(.title3).frame(height: 28)
                        Text(entry.high.degrees).font(.system(.headline, design: .rounded))
                        Text(entry.low.degrees).foregroundStyle(Palette.muted)
                        stacked(entry)
                    }
                    .contentShape(Rectangle())
                    .onTapGesture { openDay?(entry.day.date) }
                    .accessibilityElement(children: .ignore)
                    .accessibilityLabel(spoken(entry))
                }
            }
        }
    }

    private func horizontalChart(_ entries: [Entry], _ low: Double, _ high: Double) -> some View {
        let column: CGFloat = card.compact ? 46 : 58
        let height: CGFloat = card.compact ? 90 : 140
        func points(_ value: (Entry) -> Double) -> [CGPoint] {
            entries.enumerated().map { i, entry in
                CGPoint(x: (CGFloat(i) + 0.5) * column, y: 20 + (height - 40) * (1 - (value(entry) - low) / (high - low)))
            }
        }
        let highs = points(\.high), lows = points(\.low)
        let gradient = LinearGradient(colors: [Palette.warmth(low), Palette.warmth(high)], startPoint: .bottom, endPoint: .top)
        return ScrollView(.horizontal, showsIndicators: false) {
            VStack(spacing: 6) {
                HStack(spacing: 0) {
                    ForEach(entries) { entry in
                        VStack(spacing: 4) {
                            heading(entry)
                            WeatherSymbol(code: entry.day.code).font(.title3).frame(height: 26)
                        }
                        .frame(width: column)
                        .contentShape(Rectangle())
                        .onTapGesture { openDay?(entry.day.date) }
                    }
                }
                ZStack(alignment: .topLeading) {
                    if card.showLine {
                        Path { $0.addLines(highs) }.stroke(gradient, style: StrokeStyle(lineWidth: 3, lineJoin: .round))
                        Path { $0.addLines(lows) }.stroke(gradient, style: StrokeStyle(lineWidth: 3, lineJoin: .round))
                    }
                    ForEach(Array(entries.enumerated()), id: \.element.id) { i, entry in
                        Circle().fill(Palette.foam).frame(width: 6, height: 6).position(highs[i])
                        Circle().fill(Palette.foam).frame(width: 6, height: 6).position(lows[i])
                        Text(entry.high.degrees).font(.system(.subheadline, design: .rounded, weight: .bold))
                            .position(x: highs[i].x, y: highs[i].y - 13)
                        Text(entry.low.degrees).font(.subheadline).foregroundStyle(Palette.muted)
                            .position(x: lows[i].x, y: lows[i].y + 13)
                    }
                }
                .frame(width: column * CGFloat(entries.count), height: height)
                HStack(alignment: .top, spacing: 0) {
                    ForEach(entries) { entry in VStack(spacing: 2) { stacked(entry) }.frame(width: column) }
                }
            }
        }
    }

    // MARK: Building blocks

    private func heading(_ entry: Entry) -> some View {
        VStack(spacing: 1) {
            Text(entry.name).font(.subheadline)
            if card.showDates { Text(entry.date).font(.caption2).foregroundStyle(Palette.muted) }
        }
    }

    @ViewBuilder
    private func values(_ entry: Entry) -> some View {
        if !card.compact, !card.dayValues.isEmpty {
            Text(card.dayValues.map { "\($0.short) \($0.text(entry.day, forecast))" }.joined(separator: "  ·  "))
                .font(.caption).foregroundStyle(Palette.muted).frame(maxWidth: .infinity, alignment: .leading)
        }
    }

    @ViewBuilder
    private func stacked(_ entry: Entry) -> some View {
        if !card.compact {
            ForEach(card.dayValues) { value in
                Text(value.text(entry.day, forecast)).font(.caption).foregroundStyle(Palette.muted)
                    .lineLimit(1).minimumScaleFactor(0.6)
            }
        }
    }

    private func spoken(_ entry: Entry) -> String {
        var parts = [entry.fullName, Conditions.text(entry.day.code), "low \(entry.low.degrees)", "high \(entry.high.degrees)"]
        parts += card.dayValues.map { "\($0.title) \($0.text(entry.day, forecast))" }
        return parts.joined(separator: ", ")
    }
}
