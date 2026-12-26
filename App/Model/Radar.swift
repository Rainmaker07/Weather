import Foundation

/// Rain radar around one place: the last half hour and the forecast for the next two.
struct Radar: Equatable {
    struct Frame: Equatable {
        var date: Date
        /// Hundredths of a millimetre in five minutes, row by row from the north-west.
        var values: [Int16]
    }
    var frames: [Frame]
    /// Size of the grid cut out around the place, in cells of 1 km.
    var width: Int
    var height: Int
    /// Where the cut-out starts in the whole grid.
    var left: Int
    var top: Int
    /// Where the place is within the cut-out.
    var x: Double
    var y: Double

    /// Millimetres per hour at the place.
    func rate(_ frame: Frame) -> Double {
        let column = min(max(Int(x.rounded()), 0), width - 1)
        let row = min(max(Int(y.rounded()), 0), height - 1)
        let i = row * width + column
        return frame.values.indices.contains(i) ? Double(frame.values[i]) * 0.12 : 0
    }

    struct Point: Equatable {
        /// Minutes from now.
        var minutes: Double
        var rate: Double
    }

    /// The coming hour at the place, starting with the five minutes now under way.
    func nextHour(from now: Date = .now) -> [Point] {
        frames.filter { $0.date > now.addingTimeInterval(-300) && $0.date <= now.addingTimeInterval(3600) }
            .map { Point(minutes: max($0.date.timeIntervalSince(now) / 60, 0), rate: rate($0)) }
    }

    /// The radar can't tell rain from snow, so `kind` comes from the forecast.
    static func summary(_ points: [Point], kind: String = "Rain") -> String {
        guard let first = points.first else { return "No radar data for the coming hour." }
        let wet = points.map { $0.rate > 0 }
        if !wet.contains(true) { return "Clear for the hour." }
        if first.rate > 0 {
            guard let dry = points.first(where: { $0.rate <= 0 }) else { return "\(kind) for the whole hour." }
            return "\(kind) stopping in \(max(Int(dry.minutes.rounded()), 1)) min."
        }
        let start = points.first { $0.rate > 0 }!
        return "\(kind) starting in \(max(Int(start.minutes.rounded()), 1)) min."
    }
}

/// The radar's map projection: polar stereographic on the WGS 84 ellipsoid, as Bright Sky states it.
enum RadarGrid {
    private static let a = 6_378_137.0
    private static let b = 6_356_752.3142451802
    private static let e = (1 - (b * b) / (a * a)).squareRoot()
    private static let rad = Double.pi / 180

    private static func t(_ latitude: Double) -> Double {
        let phi = latitude * rad
        let ratio = (1 - e * sin(phi)) / (1 + e * sin(phi))
        return tan(.pi / 4 - phi / 2) / pow(ratio, e / 2)
    }

    private static let scale: Double = {
        let phi = 60 * rad
        let m = cos(phi) / (1 - e * e * sin(phi) * sin(phi)).squareRoot()
        return a * m / t(60)
    }()

    /// Column and row in the whole grid; cell centres are whole numbers.
    static func cell(latitude: Double, longitude: Double) -> (x: Double, y: Double) {
        let rho = scale * t(latitude)
        let angle = (longitude - 10) * rad
        let x = 543_196.83521776402 + rho * sin(angle)
        let y = 3_622_588.8619310018 - rho * cos(angle)
        return (x / 1000, -y / 1000)
    }

    /// Germany and a little beyond, where the radar actually sees.
    static func covers(latitude: Double, longitude: Double) -> Bool {
        (46.8...55.5).contains(latitude) && (5.0...15.8).contains(longitude)
    }
}
