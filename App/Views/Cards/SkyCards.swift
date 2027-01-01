import SwiftUI

extension Forecast {
    func dayMonth(_ date: Date) -> String {
        var style = Date.FormatStyle.dateTime.day().month(.abbreviated)
        style.timeZone = timeZone
        return date.formatted(style)
    }

    /// "06:12", or "Thu 06:12" when it isn't today.
    func when(_ date: Date?, now: Date = .now) -> String {
        guard let date else { return "–" }
        return calendar.isDate(date, inSameDayAs: now) ? clock(date) : "\(weekday(date)) \(clock(date))"
    }

    func span(_ interval: DateInterval?) -> String {
        interval.map { "\(clock($0.start)) – \(clock($0.end))" } ?? "–"
    }
}

/// A label on the left and a value on the right.
struct ValueRow: View {
    var label: String
    var value: String

    var body: some View {
        HStack {
            Text(label).foregroundStyle(Palette.muted)
            Spacer(minLength: 8)
            Text(value).font(.system(.body, design: .rounded, weight: .bold))
        }
        .accessibilityElement(children: .combine)
    }
}

struct SunCard: View {
    var forecast: Forecast
    var place: Place
    var compact: Bool

    var body: some View {
        let now = Date.now
        let day = forecast.sunDay(at: place, now: now)
        let next = forecast.nextSunEvent(at: place, today: day, now: now)
        if compact {
            HStack(spacing: 16) {
                SunArc(fraction: day.fraction(at: now)).frame(width: 80, height: 40)
                Headline(value: next.date.map(forecast.clock) ?? "–", note: next.name, compact: true)
            }
        } else {
            VStack(spacing: 8) {
                SunArc(fraction: day.fraction(at: now)).frame(height: 100).padding(.horizontal, 24)
                ValueRow(label: "Sunrise", value: day.sunrise.map(forecast.clock) ?? "–")
                ValueRow(label: "Sunset", value: day.sunset.map(forecast.clock) ?? "–")
                ValueRow(label: "Solar noon", value: day.noon.map(forecast.clock) ?? "–")
                ValueRow(label: "Daylight", value: day.daylight.map { "\(Int($0) / 3600) h \(Int($0) / 60 % 60) min" } ?? "–")
                ValueRow(label: "First light", value: day.firstLight.map(forecast.clock) ?? "–")
                ValueRow(label: "Last light", value: day.lastLight.map(forecast.clock) ?? "–")
            }
        }
    }
}

extension Forecast {
    /// `offset` 1 is tomorrow.
    func sunDay(at place: Place, now: Date, offset: Int = 0) -> Sky.SunDay {
        let day = calendar.date(byAdding: .day, value: offset, to: now) ?? now
        var result = Sky.sunDay(from: calendar.startOfDay(for: day), lat: place.latitude, lon: place.longitude)
        // The forecast's own times where it has them, so that every card says the same.
        if let listed = days.first(where: { calendar.isDate($0.date, inSameDayAs: day) }) {
            result.sunrise = listed.sunrise ?? result.sunrise
            result.sunset = listed.sunset ?? result.sunset
        }
        return result
    }

    func nextSunEvent(at place: Place, today: Sky.SunDay, now: Date) -> (name: String, date: Date?) {
        if let rise = today.sunrise, rise > now { return ("Sunrise", rise) }
        if let set = today.sunset, set > now { return ("Sunset", set) }
        return ("Sunrise tomorrow", sunDay(at: place, now: now, offset: 1).sunrise)
    }

    /// What the small sun tile shows: the next sunrise or sunset, and the other one.
    func sunTile(at place: Place?, now: Date = .now) -> (name: String, time: String, fraction: Double?, other: String)? {
        guard let place else { return nil }
        let day = sunDay(at: place, now: now)
        let next = nextSunEvent(at: place, today: day, now: now)
        let isSunset = next.name == "Sunset"
        // After sunset, both belong to tomorrow.
        let shownDay = next.name == "Sunrise tomorrow" ? sunDay(at: place, now: now, offset: 1) : day
        let other = isSunset ? shownDay.sunrise : shownDay.sunset
        return (isSunset ? "Sunset" : "Sunrise", next.date.map(clock) ?? "–", day.fraction(at: now),
                "\(isSunset ? "Sunrise" : "Sunset"): \(other.map(clock) ?? "–")")
    }
}

struct SunArc: View {
    var fraction: Double?

    var body: some View {
        GeometryReader { area in
            let width = area.size.width, height = area.size.height - 8
            ZStack {
                Path { path in
                    for i in 0...60 {
                        let point = position(Double(i) / 60, width: width, height: height)
                        if i == 0 { path.move(to: point) } else { path.addLine(to: point) }
                    }
                }
                .stroke(Palette.sand.opacity(0.7), style: StrokeStyle(lineWidth: 3, dash: [6, 5]))
                Path { path in
                    path.move(to: CGPoint(x: 0, y: height))
                    path.addLine(to: CGPoint(x: width, y: height))
                }
                .stroke(Palette.track, lineWidth: 2)
                if let fraction {
                    Image(systemName: "sun.max.fill").foregroundStyle(.yellow).font(.title2)
                        .position(position(fraction, width: width, height: height))
                }
            }
        }
        .accessibilityHidden(true)
    }

    private func position(_ t: Double, width: CGFloat, height: CGFloat) -> CGPoint {
        CGPoint(x: width * (1 - cos(t * .pi)) / 2, y: height - (height - 8) * sin(t * .pi))
    }
}

struct MoonCard: View {
    var forecast: Forecast
    var place: Place
    var compact: Bool

    var body: some View {
        let now = Date.now
        let angle = Sky.phaseAngle(now)
        let lit = Int((Sky.illumination(now) * 100).rounded())
        let times = Sky.moonTimes(after: now, lat: place.latitude, lon: place.longitude)
        if compact {
            HStack(spacing: 14) {
                MoonDisc(angle: angle, southern: place.latitude < 0).frame(width: 44, height: 44)
                VStack(alignment: .leading) {
                    Text(Sky.phaseName(angle)).font(.system(.headline, design: .rounded))
                    Text("Rises \(forecast.when(times.rise)) · sets \(forecast.when(times.set))").font(.footnote)
                }
            }
        } else {
            VStack(spacing: 8) {
                HStack(spacing: 18) {
                    MoonDisc(angle: angle, southern: place.latitude < 0).frame(width: 90, height: 90)
                    VStack(alignment: .leading, spacing: 4) {
                        Text(Sky.phaseName(angle)).font(.system(.title2, design: .rounded, weight: .heavy))
                        Text("\(lit)% illuminated").foregroundStyle(Palette.muted)
                    }
                    Spacer(minLength: 0)
                }
                ValueRow(label: "Moonrise", value: forecast.when(times.rise))
                ValueRow(label: "Moonset", value: forecast.when(times.set))
                ForEach(phases(after: now), id: \.name) { phase in
                    ValueRow(label: "Next \(phase.name)", value: forecast.dayMonth(phase.date))
                }
            }
        }
    }

    private func phases(after now: Date) -> [(name: String, date: Date)] {
        [(180.0, "Full Moon"), (270, "Last Quarter"), (0, "New Moon"), (90, "First Quarter")]
            .map { (name: $0.1, date: Sky.nextPhase($0.0, after: now)) }
            .sorted { $0.date < $1.date }
    }
}

/// The moon as it looks now: waxing is lit on the right seen from the northern half of the world.
struct MoonDisc: View {
    var angle: Double
    var southern: Bool

    var body: some View {
        ZStack {
            Circle().fill(Palette.panel)
            MoonLight(angle: angle).fill(Palette.foam)
        }
        .scaleEffect(x: southern ? -1 : 1)
        .accessibilityHidden(true)
    }
}

private struct MoonLight: Shape {
    var angle: Double

    func path(in rect: CGRect) -> Path {
        let radius = min(rect.width, rect.height) / 2
        let waxing = angle < 180
        // The edge between light and dark is half an ellipse.
        let edge = cos(angle * .pi / 180)
        var path = Path()
        let steps = 40
        for i in 0...steps {
            let y = -1 + 2 * Double(i) / Double(steps)
            let x = (1 - y * y).squareRoot() * (waxing ? 1 : -1)
            let point = CGPoint(x: rect.midX + radius * x, y: rect.midY + radius * y)
            if i == 0 { path.move(to: point) } else { path.addLine(to: point) }
        }
        for i in (0...steps).reversed() {
            let y = -1 + 2 * Double(i) / Double(steps)
            let x = (1 - y * y).squareRoot() * edge * (waxing ? 1 : -1)
            path.addLine(to: CGPoint(x: rect.midX + radius * x, y: rect.midY + radius * y))
        }
        path.closeSubpath()
        return path
    }
}

struct PhotographyCard: View {
    var forecast: Forecast
    var place: Place
    var compact: Bool

    private struct Window {
        var name: String
        var part: String
        var golden: Bool
        var time: DateInterval?
    }

    var body: some View {
        let now = Date.now
        let today = windows(forecast.sunDay(at: place, now: now))
        if compact {
            let tomorrow = windows(forecast.sunDay(at: place, now: now, offset: 1))
            if let next = (today + tomorrow).first(where: { ($0.time?.end ?? .distantPast) > now }) {
                row(next, "\(next.part) \(next.name)")
            } else {
                Text("No golden or blue hour today.").foregroundStyle(Palette.muted)
            }
        } else {
            VStack(alignment: .leading, spacing: 8) {
                ForEach(["Morning", "Evening"], id: \.self) { part in
                    Text(part).font(.footnote.weight(.semibold)).foregroundStyle(Palette.muted)
                    ForEach(today.filter { $0.part == part }, id: \.name) { row($0, $0.name) }
                }
            }
        }
    }

    /// In the order they happen.
    private func windows(_ day: Sky.SunDay) -> [Window] {
        [Window(name: "Blue Hour", part: "Morning", golden: false, time: day.morningBlue),
         Window(name: "Golden Hour", part: "Morning", golden: true, time: day.morningGolden),
         Window(name: "Golden Hour", part: "Evening", golden: true, time: day.eveningGolden),
         Window(name: "Blue Hour", part: "Evening", golden: false, time: day.eveningBlue)]
    }

    private func row(_ window: Window, _ name: String) -> some View {
        HStack(spacing: 10) {
            Image(systemName: "camera.fill").foregroundStyle(window.golden ? .orange : .blue).frame(width: 24)
            Text(name).lineLimit(1).minimumScaleFactor(0.8)
            Spacer(minLength: 8)
            Text(forecast.span(window.time)).font(.system(.body, design: .rounded, weight: .bold))
                .lineLimit(1).minimumScaleFactor(0.7)
        }
        .accessibilityElement(children: .combine)
    }
}

struct StargazingCard: View {
    var forecast: Forecast
    var place: Place
    var compact: Bool

    var body: some View {
        let tonight = forecast.tonight(at: place)
        HStack(spacing: 14) {
            Image(systemName: "moon.stars.fill").font(compact ? .body : .title2).foregroundStyle(.white)
                .frame(width: compact ? 36 : 56, height: compact ? 36 : 56)
                .background(Palette.panel, in: Circle())
                .accessibilityHidden(true)
            if let tonight {
                VStack(alignment: .leading, spacing: 2) {
                    if !compact { Text("Tonight").font(.footnote).foregroundStyle(Palette.muted) }
                    Text("\(ActivityRules.rating(tonight.score)) conditions")
                        .font(.system(compact ? .headline : .title3, design: .rounded, weight: .bold))
                    if !compact { Text("Best time \(forecast.clock(tonight.time))") }
                }
                .accessibilityElement(children: .combine)
            } else {
                Text("It doesn’t get dark enough tonight.").foregroundStyle(Palette.muted)
            }
        }
    }
}

extension Forecast {
    /// The best hour of the coming night (from noon today to noon tomorrow, or what is left of it).
    func tonight(at place: Place, now: Date = .now) -> (score: Double, time: Date)? {
        let key = "night \(fetchedAt.timeIntervalSince1970) \(Int(now.timeIntervalSince1970 / 600)) \(place.latitude) \(place.longitude)"
        let best = Memo.value(key) { bestOfNight(at: place, now: now).map { [$0.score, $0.time.timeIntervalSince1970] } }
        return best.map { ($0[0], Date(timeIntervalSince1970: $0[1])) }
    }

    private func bestOfNight(at place: Place, now: Date) -> (score: Double, time: Date)? {
        let midnight = calendar.startOfDay(for: now)
        // Before 5 in the morning, "tonight" is still the night that is under way.
        let early = calendar.component(.hour, from: now) < 5
        let noon = midnight.addingTimeInterval(early ? -12 * 3600 : 12 * 3600)
        let night = upcomingHours(from: now, count: 48)
            .filter { $0.start >= noon && $0.start < noon.addingTimeInterval(86400) }
            .filter {
                Sky.sunAltitude($0.start.addingTimeInterval(1800), lat: place.latitude, lon: place.longitude) < Sky.dark
            }
        let scored = night.map { (score: ActivityRules.stargazing($0, lat: place.latitude, lon: place.longitude),
                                  time: $0.start) }
        return scored.max { $0.score < $1.score }
    }
}
