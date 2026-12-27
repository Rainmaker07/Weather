import SwiftUI

/// The coming hours, in one of four looks.
struct HourlyCard: View {
    var forecast: Forecast
    var card: CardSettings
    /// Saves the value chosen on the card. Nil in places where it can't be changed.
    var pick: ((HourValue) -> Void)?

    /// An hour, or the sunrise or sunset that falls within one.
    private struct Entry: Identifiable {
        var time: Date
        var label: String
        var code: Int
        var isDay: Bool
        var temperature: Double
        var symbol: String?
        var hour: Forecast.Hour?
        var id: String { "\(time.timeIntervalSince1970)\(symbol ?? "")" }
        var condition: String {
            switch symbol {
            case "sunrise.fill": "Sunrise"
            case "sunset.fill": "Sunset"
            default: Conditions.text(code)
            }
        }
    }

    private var entries: [Entry] {
        let now = Date.now
        let current = forecast.current
        var result: [Entry] = []
        for hour in forecast.upcomingHours(from: now, count: card.hourCount) {
            // "Now" shows the current reading, so it always agrees with the top of the screen.
            let isNow = hour.start <= now
            result.append(Entry(time: hour.start, label: isNow ? "Now" : forecast.clock(hour.start),
                                code: isNow ? current.code : hour.code, isDay: isNow ? current.isDay : hour.isDay,
                                temperature: isNow ? current.temperature : hour.temperature, hour: hour))
            guard card.showSun else { continue }
            let end = hour.start.addingTimeInterval(3600)
            for day in forecast.days {
                for (time, symbol) in [(day.sunrise, "sunrise.fill"), (day.sunset, "sunset.fill")] {
                    guard let time, time >= max(hour.start, now), time < end else { continue }
                    result.append(Entry(time: time, label: forecast.clock(time), code: hour.code, isDay: hour.isDay,
                                        temperature: hour.temperature, symbol: symbol))
                }
            }
        }
        return result
    }

    private var values: [HourValue] {
        card.showValuePicker ? [card.picked] : card.hourValues
    }

    var body: some View {
        let entries = entries
        VStack(alignment: .leading, spacing: 8) {
            if card.showValuePicker {
                ScrollView(.horizontal, showsIndicators: false) {
                    HStack {
                        ForEach(HourValue.allCases) { value in
                            Button(value.title) { pick?(value) }
                                .font(.footnote.weight(.semibold))
                                .padding(.horizontal, 10).padding(.vertical, 6)
                                .background(value == card.picked ? Palette.track : .clear, in: Capsule())
                                .buttonStyle(.plain)
                        }
                    }
                }
            }
            switch card.style {
            case .horizontalChart: horizontalChart(entries)
            case .verticalChart: verticalChart(entries)
            case .verticalStack: verticalStack(entries)
            default: horizontalStack(entries)
            }
        }
    }

    // MARK: Looks

    private func horizontalStack(_ entries: [Entry]) -> some View {
        ScrollView(.horizontal, showsIndicators: false) {
            HStack(alignment: .top, spacing: card.compact ? 12 : 18) {
                ForEach(entries) { entry in
                    VStack(spacing: card.compact ? 3 : 6) {
                        Text(entry.label).font(.subheadline)
                        symbol(entry).font(card.compact ? .body : .title2).frame(height: card.compact ? 22 : 30)
                        Text(entry.temperature.degrees).font(.system(.headline, design: .rounded))
                        extras(entry)
                    }
                    .accessibilityElement(children: .combine)
                }
            }
        }
    }

    private func horizontalChart(_ entries: [Entry]) -> some View {
        let column: CGFloat = card.compact ? 52 : 62
        let height: CGFloat = card.compact ? 70 : 110
        let temperatures = entries.map(\.temperature)
        let low = temperatures.min() ?? 0, span = max((temperatures.max() ?? 1) - low, 4)
        let points = temperatures.enumerated().map { i, value in
            CGPoint(x: (CGFloat(i) + 0.5) * column, y: 24 + (height - 44) * (1 - (value - low) / span))
        }
        return ScrollView(.horizontal, showsIndicators: false) {
            VStack(spacing: 6) {
                HStack(spacing: 0) {
                    ForEach(entries) { entry in
                        VStack(spacing: 4) {
                            Text(entry.label).font(.footnote)
                            if !card.lineOnIcon { symbol(entry).font(.title3).frame(height: 26) }
                        }
                        .frame(width: column)
                    }
                }
                ZStack(alignment: .topLeading) {
                    if card.showLine {
                        Path { $0.addLines(points) }
                            .stroke(lineStyle(low: low, high: low + span), style: StrokeStyle(lineWidth: 3, lineJoin: .round))
                    }
                    ForEach(Array(zip(entries, points)), id: \.0.id) { entry, point in
                        if card.lineOnIcon {
                            symbol(entry).font(.title3).padding(3).background(Palette.deep, in: Circle())
                                .position(point)
                            Text(entry.temperature.degrees).font(.system(.subheadline, design: .rounded, weight: .bold))
                                .position(x: point.x, y: point.y + 24)
                        } else {
                            Circle().fill(Palette.foam).frame(width: 6, height: 6).position(point)
                            Text(entry.temperature.degrees).font(.system(.subheadline, design: .rounded, weight: .bold))
                                .position(x: point.x, y: point.y - 14)
                        }
                    }
                }
                .frame(width: column * CGFloat(entries.count), height: height + (card.lineOnIcon ? 12 : 0))
                HStack(alignment: .top, spacing: 0) {
                    ForEach(entries) { entry in
                        VStack(spacing: 2) { extras(entry) }.frame(width: column)
                    }
                }
            }
        }
    }

    private func verticalChart(_ entries: [Entry]) -> some View {
        let temperatures = entries.map(\.temperature)
        let low = temperatures.min() ?? 0, span = max((temperatures.max() ?? 1) - low, 4)
        let positions = temperatures.map { ($0 - low) / span }
        let row: CGFloat = card.compact ? 30 : 42
        return VStack(spacing: 0) {
            ForEach(Array(entries.enumerated()), id: \.element.id) { i, entry in
                HStack(spacing: 8) {
                    Capsule().fill(Palette.track).frame(width: 4)
                    Text(entry.label).font(.footnote).frame(width: 62, alignment: .leading)
                    symbol(entry).frame(width: 26)
                    if card.showConditionText, !card.compact {
                        Text(entry.condition).font(.caption).foregroundStyle(Palette.muted)
                            .frame(width: 72, alignment: .leading).lineLimit(2)
                    }
                    GeometryReader { area in
                        let x: (Double) -> CGFloat = { 22 + (area.size.width - 44) * $0 }
                        if card.showLine {
                            Path { path in
                                let middle = CGPoint(x: x(positions[i]), y: row / 2)
                                if i > 0 {
                                    path.move(to: CGPoint(x: x((positions[i - 1] + positions[i]) / 2), y: 0))
                                    path.addLine(to: middle)
                                } else { path.move(to: middle) }
                                if i < positions.count - 1 {
                                    path.addLine(to: CGPoint(x: x((positions[i + 1] + positions[i]) / 2), y: row))
                                }
                            }
                            .stroke(lineStyle(low: low, high: low + span), lineWidth: 2)
                        }
                        Text(entry.temperature.degrees)
                            .font(.system(.subheadline, design: .rounded, weight: .bold)).foregroundStyle(Palette.ink)
                            .frame(width: 44, height: 24)
                            .background(Palette.warmth(entry.temperature), in: Capsule())
                            .position(x: x(positions[i]), y: row / 2)
                    }
                    if !card.compact { VStack(alignment: .trailing) { extras(entry) }.frame(width: 70, alignment: .trailing) }
                }
                .frame(height: row)
                .accessibilityElement(children: .combine)
            }
        }
    }

    private func verticalStack(_ entries: [Entry]) -> some View {
        VStack(spacing: 0) {
            ForEach(entries) { entry in
                HStack(spacing: 10) {
                    Text(entry.label).font(.subheadline).frame(width: 70, alignment: .leading)
                    symbol(entry).frame(width: 28)
                    if card.showConditionText { Text(entry.condition).font(.subheadline).lineLimit(1) }
                    Spacer(minLength: 4)
                    if !card.compact { HStack(spacing: 8) { extras(entry) } }
                    Text(entry.temperature.degrees).font(.system(.headline, design: .rounded))
                        .frame(width: 40, alignment: .trailing)
                }
                .frame(minHeight: card.compact ? 26 : 36)
                .accessibilityElement(children: .combine)
                if entry.id != entries.last?.id { Divider().overlay(Palette.track) }
            }
        }
    }

    // MARK: Building blocks

    @ViewBuilder
    private func symbol(_ entry: Entry) -> some View {
        if let symbol = entry.symbol {
            Image(systemName: symbol).symbolRenderingMode(.multicolor).accessibilityLabel(entry.condition)
        } else {
            WeatherSymbol(code: entry.code, isDay: entry.isDay)
        }
    }

    @ViewBuilder
    private func extras(_ entry: Entry) -> some View {
        if let hour = entry.hour, !card.compact {
            ForEach(values) { value in
                Text(value.text(hour)).font(.footnote).foregroundStyle(Palette.muted).lineLimit(1)
                    .minimumScaleFactor(0.7).accessibilityLabel("\(value.title) \(value.text(hour))")
            }
        }
    }

    private func lineStyle(low: Double, high: Double) -> LinearGradient {
        let colors: [Color] = switch card.lineColor {
        case .warmth: [Palette.warmth(low), Palette.warmth(high)]
        case .white: [Palette.foam, Palette.foam]
        case .mint: [Palette.mint, Palette.mint]
        case .orange: [.orange, .orange]
        case .purple: [.purple, .purple]
        }
        return LinearGradient(colors: colors, startPoint: .bottom, endPoint: .top)
    }
}
