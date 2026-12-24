import Foundation

// MARK: - Bright Sky: DWD rain radar

extension BrightSky {
    /// Nil where the radar doesn't reach.
    static func radar(for place: Place, now: Date = .now) async throws -> Radar? {
        guard RadarGrid.covers(latitude: place.latitude, longitude: place.longitude) else { return nil }
        let formatter = ISO8601DateFormatter()
        do {
            let data = try await HTTP.get("https://api.brightsky.dev/radar", [
                "lat": String(place.queryLatitude), "lon": String(place.queryLongitude), "distance": "100000",
                "date": formatter.string(from: now.addingTimeInterval(-1800)),
                "last_date": formatter.string(from: now.addingTimeInterval(7200)),
                "format": "compressed",
            ])
            return try decodeRadar(data)
        } catch APIError.badStatus(404) {
            return nil
        }
    }

    static func decodeRadar(_ data: Data) throws -> Radar {
        struct Response: Decodable {
            struct Record: Decodable {
                var timestamp: String
                var precipitation_5: String
            }
            struct Position: Decodable { var x, y: Double }
            var radar: [Record]
            var bbox: [Int]
            var latlon_position: Position
        }
        let response = try JSONDecoder().decode(Response.self, from: data)
        guard response.bbox.count == 4 else { throw APIError.badData }
        let top = response.bbox[0], left = response.bbox[1]
        let height = response.bbox[2] - top + 1, width = response.bbox[3] - left + 1
        guard width > 0, height > 0 else { throw APIError.badData }
        let formatter = ISO8601DateFormatter()
        let frames = try response.radar.map { record in
            guard let date = formatter.date(from: record.timestamp),
                  let packed = Data(base64Encoded: record.precipitation_5) else { throw APIError.badData }
            let values = try unpack(packed)
            guard values.count == width * height else { throw APIError.badData }
            return Radar.Frame(date: date, values: values)
        }
        guard !frames.isEmpty else { throw APIError.badData }
        return Radar(frames: frames.sorted { $0.date < $1.date }, width: width, height: height,
                     left: left, top: top, x: response.latlon_position.x, y: response.latlon_position.y)
    }

    /// zlib-packed little-endian 16-bit numbers.
    static func unpack(_ packed: Data) throws -> [Int16] {
        guard packed.count > 6 else { throw APIError.badData }
        // Apple's "zlib" is the bare compressed stream, without the two-byte header and four-byte checksum.
        let stream = Data(packed.dropFirst(2).dropLast(4))
        let bytes = try (stream as NSData).decompressed(using: .zlib) as Data
        var values = [Int16](repeating: 0, count: bytes.count / 2)
        _ = values.withUnsafeMutableBytes { bytes.copyBytes(to: $0) }  // iPhones are little-endian too.
        return values
    }
}
