import Foundation

/// Where the sun and moon are, worked out on the phone. Good to a few minutes for rise and set
/// times, and to within an hour or so for the moon's phases.
enum Sky {
    /// Altitudes in degrees that mark the events.
    static let horizon = -0.833
    static let civil = -6.0
    static let blueEnd = -4.0
    static let goldenEnd = 6.0
    static let dark = -12.0

    // MARK: Positions

    private static let rad = Double.pi / 180
    private static let tilt = 23.4397 * Double.pi / 180

    /// Days since noon UTC on 1 January 2000.
    private static func days(_ date: Date) -> Double { date.timeIntervalSince1970 / 86400 - 10957.5 }

    /// Ecliptic longitude of the sun in degrees.
    static func sunLongitude(_ date: Date) -> Double {
        let d = days(date)
        let anomaly = (357.5291 + 0.98560028 * d) * rad
        let centre = 1.9148 * sin(anomaly) + 0.02 * sin(2 * anomaly) + 0.0003 * sin(3 * anomaly)
        return wrap(357.5291 + 0.98560028 * d + centre + 282.9372)
    }

    /// Ecliptic longitude and latitude in degrees, distance in kilometres.
    static func moon(_ date: Date) -> (longitude: Double, latitude: Double, distance: Double) {
        let d = days(date)
        let mean = 218.316 + 13.176396 * d
        let m = (134.963 + 13.064993 * d) * rad        // Moon's anomaly.
        let s = (357.5291 + 0.98560028 * d) * rad      // Sun's anomaly.
        let e = (297.850 + 12.190749 * d) * rad        // Mean distance from the sun.
        let f = (93.272 + 13.229350 * d) * rad
        var longitude = mean
        longitude += 6.289 * sin(m)
        longitude += 1.274 * sin(2 * e - m)
        longitude += 0.658 * sin(2 * e)
        longitude += 0.214 * sin(2 * m)
        longitude -= 0.186 * sin(s)
        longitude -= 0.114 * sin(2 * f)
        longitude += 0.059 * sin(2 * e - 2 * m)
        longitude += 0.057 * sin(2 * e - s - m)
        longitude += 0.053 * sin(2 * e + m)
        longitude += 0.046 * sin(2 * e - s)
        longitude += 0.041 * sin(m - s)
        longitude -= 0.035 * sin(e)
        longitude -= 0.031 * sin(s + m)
        let latitude = 5.128 * sin(f) + 0.280 * sin(m + f) + 0.277 * sin(m - f) + 0.173 * sin(2 * e - f)
        let distance = 385_001 - 20_905 * cos(m) - 3_699 * cos(2 * e - m) - 2_956 * cos(2 * e)
        return (wrap(longitude), latitude, distance)
    }

    /// Height above the horizon in degrees of a point given in ecliptic coordinates.
    private static func altitude(longitude: Double, latitude: Double, date: Date,
                                 lat: Double, lon: Double) -> Double {
        let l = longitude * rad, b = latitude * rad
        let ascension = atan2(sin(l) * cos(tilt) - tan(b) * sin(tilt), cos(l))
        let declination = asin(sin(b) * cos(tilt) + cos(b) * sin(tilt) * sin(l))
        let sidereal = (280.16 + 360.9856235 * days(date) + lon) * rad
        let angle = sidereal - ascension
        let phi = lat * rad
        return asin(sin(phi) * sin(declination) + cos(phi) * cos(declination) * cos(angle)) / rad
    }

    static func sunAltitude(_ date: Date, lat: Double, lon: Double) -> Double {
        altitude(longitude: sunLongitude(date), latitude: 0, date: date, lat: lat, lon: lon)
    }

    /// As seen from the ground, which is noticeably lower than from the Earth's centre.
    static func moonAltitude(_ date: Date, lat: Double, lon: Double) -> Double {
        let position = moon(date)
        let height = altitude(longitude: position.longitude, latitude: position.latitude,
                              date: date, lat: lat, lon: lon)
        return height - asin(6378.14 / position.distance) / rad * cos(height * rad)
    }

    // MARK: Events

    struct Crossing: Equatable {
        var date: Date
        var rising: Bool
    }

    /// When `height` passes `level` between `start` and `end`, to the nearest few seconds.
    static func crossings(of level: Double, from start: Date, to end: Date,
                          height: (Date) -> Double) -> [Crossing] {
        var found: [Crossing] = []
        var before = start
        var below = height(before) < level
        while before < end {
            let after = min(before.addingTimeInterval(600), end)
            let nowBelow = height(after) < level
            if nowBelow != below {
                var low = before, high = after
                for _ in 0..<8 {
                    let middle = low.addingTimeInterval(high.timeIntervalSince(low) / 2)
                    if (height(middle) < level) == below { low = middle } else { high = middle }
                }
                found.append(Crossing(date: high, rising: below))
            }
            before = after
            below = nowBelow
        }
        return found
    }

    /// One day's sun. Times are nil when the sun doesn't get there (far north or south).
    struct SunDay: Equatable {
        var firstLight, sunrise, noon, sunset, lastLight: Date?
        var morningBlue, morningGolden, eveningGolden, eveningBlue: DateInterval?

        var daylight: TimeInterval? {
            guard let sunrise, let sunset, sunset > sunrise else { return nil }
            return sunset.timeIntervalSince(sunrise)
        }
    }

    /// The day that starts at `midnight`.
    static func sunDay(from midnight: Date, lat: Double, lon: Double) -> SunDay {
        let end = midnight.addingTimeInterval(86400)
        func height(_ date: Date) -> Double { sunAltitude(date, lat: lat, lon: lon) }
        func at(_ level: Double, rising: Bool) -> Date? {
            crossings(of: level, from: midnight, to: end, height: height).first { $0.rising == rising }?.date
        }
        func span(_ from: Date?, _ to: Date?) -> DateInterval? {
            guard let from, let to, to > from else { return nil }
            return DateInterval(start: from, end: to)
        }
        let noon = stride(from: 0.0, through: 86400, by: 120)
            .map { midnight.addingTimeInterval($0) }
            .max { height($0) < height($1) }
        let civilUp = at(civil, rising: true), civilDown = at(civil, rising: false)
        let blueUp = at(blueEnd, rising: true), blueDown = at(blueEnd, rising: false)
        return SunDay(firstLight: civilUp, sunrise: at(horizon, rising: true), noon: noon,
                      sunset: at(horizon, rising: false), lastLight: civilDown,
                      morningBlue: span(civilUp, blueUp), morningGolden: span(blueUp, at(goldenEnd, rising: true)),
                      eveningGolden: span(at(goldenEnd, rising: false), blueDown),
                      eveningBlue: span(blueDown, civilDown))
    }

    /// The next moonrise and moonset.
    static func moonTimes(after date: Date, lat: Double, lon: Double) -> (rise: Date?, set: Date?) {
        let events = crossings(of: horizon, from: date, to: date.addingTimeInterval(48 * 3600)) {
            moonAltitude($0, lat: lat, lon: lon)
        }
        return (events.first { $0.rising }?.date, events.first { !$0.rising }?.date)
    }

    // MARK: Phases

    /// How far round its cycle the moon is: 0 new, 90 first quarter, 180 full, 270 last quarter.
    static func phaseAngle(_ date: Date) -> Double { wrap(moon(date).longitude - sunLongitude(date)) }

    /// 0 (new) to 1 (full).
    static func illumination(_ date: Date) -> Double { (1 - cos(phaseAngle(date) * rad)) / 2 }

    static func phaseName(_ angle: Double) -> String {
        switch angle {
        case ..<9, 351...: "New Moon"
        case ..<81: "Waxing Crescent"
        case ..<99: "First Quarter"
        case ..<171: "Waxing Gibbous"
        case ..<189: "Full Moon"
        case ..<261: "Waning Gibbous"
        case ..<279: "Last Quarter"
        default: "Waning Crescent"
        }
    }

    /// The next time the phase angle reaches `target`.
    static func nextPhase(_ target: Double, after date: Date) -> Date {
        // How far is left to go, from 0 up to 360; it jumps back up when the target is passed.
        func left(_ date: Date) -> Double { wrap(target - phaseAngle(date)) }
        var low = date
        var high = date
        var previous = left(date)
        for _ in 0..<140 {
            high = low.addingTimeInterval(6 * 3600)
            let next = left(high)
            if next > previous { break }
            previous = next
            low = high
        }
        for _ in 0..<12 {
            let middle = low.addingTimeInterval(high.timeIntervalSince(low) / 2)
            if left(middle) < 180 { low = middle } else { high = middle }
        }
        return high
    }

    private static func wrap(_ degrees: Double) -> Double {
        let rest = degrees.truncatingRemainder(dividingBy: 360)
        return rest < 0 ? rest + 360 : rest
    }
}
