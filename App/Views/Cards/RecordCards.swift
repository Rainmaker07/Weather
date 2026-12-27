import Charts
import SwiftUI

/// What to show while the data isn't there.
struct FetchedContent<Value: Equatable, Content: View>: View {
    var state: Fetched<Value>
    var nothing = "Nothing for this place."
    @ViewBuilder var content: (Value) -> Content

    var body: some View {
        switch state {
        case .loading: ProgressView().frame(maxWidth: .infinity)
        case .ready(let value): content(value)
        case .absent: Text(nothing).foregroundStyle(Palette.muted)
        case .failed: Text("Couldn’t load this. Pull down to try again.").foregroundStyle(Palette.muted)
        }
    }
}

private func metres(_ value: Double) -> String {
    "\(value.formatted(.number.precision(.fractionLength(1)))) m"
}

struct TidesCard: View {
    @Environment(RecordStore.self) private var records
    var forecast: Forecast
    var compact: Bool

    var body: some View {
        FetchedContent(state: records.tides, nothing: "Tides are only shown near the coast.") { tides in
            let now = Date.now
            let turns = tides.turns
            VStack(alignment: .leading, spacing: 8) {
                if let level = tides.now(now) {
                    Headline(value: "\(metres(level.height)) and \(level.rising ? "rising" : "falling")",
                             note: nextTurn(turns, now), compact: compact)
                }
                if !compact {
                    chart(tides, now: now)
                    ForEach(turns.filter { $0.date > now }.prefix(4), id: \.date) { turn in
                        ValueRow(label: "\(turn.isHigh ? "High" : "Low") water \(forecast.when(turn.date))",
                                 value: metres(turn.height))
                    }
                    Text("From a model, relative to mean sea level. Not for boating or walking on mudflats.")
                        .font(.caption).foregroundStyle(Palette.muted)
                }
            }
        }
    }

    private func nextTurn(_ turns: [Tides.Turn], _ now: Date) -> String {
        guard let next = turns.first(where: { $0.date > now }) else { return "" }
        return "\(next.isHigh ? "High" : "Low") at \(forecast.clock(next.date))"
    }

    private func chart(_ tides: Tides, now: Date) -> some View {
        let range = now.addingTimeInterval(-6 * 3600)...now.addingTimeInterval(24 * 3600)
        return Chart {
            ForEach(tides.levels.filter { range.contains($0.date) }, id: \.date) { level in
                LineMark(x: .value("Time", level.date), y: .value("Metres", level.height))
                    .interpolationMethod(.catmullRom)
                    .foregroundStyle(.cyan)
            }
            RuleMark(x: .value("Now", now)).foregroundStyle(Palette.foam.opacity(0.6))
        }
        .chartXAxis {
            AxisMarks(values: .stride(by: .hour, count: 6)) { value in
                AxisGridLine()
                if let date = value.as(Date.self) { AxisValueLabel { Text(forecast.clock(date)) } }
            }
        }
        .frame(height: 120)
        .placeTime(forecast)
    }
}

struct HistoryCard: View {
    @Environment(RecordStore.self) private var records
    var compact: Bool

    var body: some View {
        FetchedContent(state: records.history) { days in
            if let today = days.last, days.count > 1 {
                let past = days.dropLast()
                let average = past.map(\.high).reduce(0, +) / Double(past.count)
                VStack(alignment: .leading, spacing: 8) {
                    Headline(value: "\(today.high.degrees) today, \(average.degrees) average",
                             note: "Daily highs, compared with the last \(past.count) days.", compact: compact)
                    if !compact {
                        chart(days)
                        HStack {
                            Text("\(past.count) days ago")
                            Spacer()
                            Text("Today")
                        }
                        .font(.caption).foregroundStyle(Palette.muted)
                    }
                }
            }
        }
    }

    private func chart(_ days: [DayRecord]) -> some View {
        let low = days.map(\.low).min() ?? 0
        let high = days.map(\.high).max() ?? 1
        // Warm colours at the top, cool at the bottom, matching the temperatures on the axis.
        let colors = (0...4).map { Palette.warmth(low + (high - low) * Double($0) / 4) }
        return Chart(days) { day in
            AreaMark(x: .value("Day", day.date), yStart: .value("Low", day.low), yEnd: .value("High", day.high))
                .interpolationMethod(.catmullRom)
                .foregroundStyle(LinearGradient(colors: colors, startPoint: .bottom, endPoint: .top))
        }
        .chartXAxis(.hidden)
        .chartYScale(domain: (low - 1)...(high + 1))
        .chartYAxis {
            AxisMarks { value in
                AxisGridLine()
                if let degrees = value.as(Double.self) { AxisValueLabel { Text(degrees.degrees) } }
            }
        }
        .frame(height: 140)
    }
}

struct MonthlyCard: View {
    @Environment(RecordStore.self) private var records
    var forecast: Forecast
    var card: CardSettings

    private static let names: [String] = {
        var calendar = Calendar(identifier: .gregorian)
        calendar.locale = Locale(identifier: "en_GB")
        return calendar.shortMonthSymbols
    }()

    var body: some View {
        FetchedContent(state: records.climate) { climate in
            let current = forecast.calendar.component(.month, from: .now) - 1
            VStack(alignment: .leading, spacing: 8) {
                if card.compact {
                    compact(climate.months[current])
                } else {
                    if card.style == .horizontalChart {
                        horizontal(climate.months, current: current)
                    } else {
                        vertical(climate.months, current: current)
                    }
                    Text("Averages for \(String(climate.firstYear))–\(String(climate.lastYear)).")
                        .font(.caption).foregroundStyle(Palette.muted)
                }
            }
        }
    }

    @ViewBuilder
    private func compact(_ month: Climate.Month) -> some View {
        if let today = forecast.upcomingDays().first {
            let difference = Int(today.high.rounded()) - Int(month.high.rounded())
            Headline(value: "\(difference > 0 ? "+" : "")\(difference)°", note: "from average daily high", compact: true)
            Text("Today H: \(today.high.degrees) vs Average H: \(month.high.degrees)")
                .font(.footnote).foregroundStyle(Palette.muted)
        }
    }

    private func horizontal(_ months: [Climate.Month], current: Int) -> some View {
        let low = months.map(\.low).min() ?? 0
        let span = max((months.map(\.high).max() ?? 1) - low, 1)
        let wettest = max(months.map(\.rain).max() ?? 1, 1)
        return HStack(alignment: .bottom, spacing: 3) {
            ForEach(months.indices, id: \.self) { i in
                let month = months[i]
                VStack(spacing: 3) {
                    Text(month.high.degrees).font(.caption2.bold())
                    VStack(spacing: 0) {
                        Spacer(minLength: 0).frame(height: 90 * (1 - (month.high - low) / span))
                        Capsule()
                            .fill(LinearGradient(colors: [Palette.warmth(month.high), Palette.warmth(month.low)],
                                                 startPoint: .top, endPoint: .bottom))
                            .frame(width: 10, height: max(90 * (month.high - month.low) / span, 6))
                        Spacer(minLength: 0)
                    }
                    .frame(height: 96)
                    Text(month.low.degrees).font(.caption2).foregroundStyle(Palette.muted)
                    VStack {
                        Spacer(minLength: 0)
                        RoundedRectangle(cornerRadius: 2).fill(.cyan).frame(width: 10, height: 36 * month.rain / wettest)
                    }
                    .frame(height: 36)
                    Text(Self.names[i].prefix(1)).font(.caption2.weight(i == current ? .heavy : .regular))
                        .foregroundStyle(i == current ? Palette.mint : Palette.muted)
                }
                .frame(maxWidth: .infinity)
                .accessibilityElement(children: .ignore)
                .accessibilityLabel(spoken(month, i))
            }
        }
    }

    private func vertical(_ months: [Climate.Month], current: Int) -> some View {
        let low = months.map(\.low).min() ?? 0
        let span = max((months.map(\.high).max() ?? 1) - low, 1)
        return VStack(spacing: 8) {
            ForEach(0..<12, id: \.self) { offset in
                let i = (current + offset) % 12
                let month = months[i]
                HStack(spacing: 8) {
                    Text(Self.names[i]).frame(width: 36, alignment: .leading)
                        .fontWeight(offset == 0 ? .heavy : .regular)
                    Label("\(Int(month.rain.rounded())) mm", systemImage: "umbrella.fill")
                        .font(.caption).foregroundStyle(.cyan).frame(width: 72, alignment: .leading)
                    Text(month.low.degrees).font(.footnote).foregroundStyle(Palette.muted)
                        .frame(width: 32, alignment: .trailing)
                    GeometryReader { area in
                        Capsule().fill(Palette.track)
                        Capsule()
                            .fill(LinearGradient(colors: [Palette.warmth(month.low), Palette.warmth(month.high)],
                                                 startPoint: .leading, endPoint: .trailing))
                            .frame(width: max(area.size.width * (month.high - month.low) / span, 8))
                            .offset(x: area.size.width * (month.low - low) / span)
                    }
                    .frame(height: 7)
                    Text(month.high.degrees).font(.footnote.bold()).frame(width: 32, alignment: .trailing)
                }
                .accessibilityElement(children: .ignore)
                .accessibilityLabel(spoken(month, i))
            }
        }
    }

    private func spoken(_ month: Climate.Month, _ i: Int) -> String {
        "\(Self.names[i]): high \(month.high.degrees), low \(month.low.degrees), \(Int(month.rain.rounded())) mm of rain"
    }
}
