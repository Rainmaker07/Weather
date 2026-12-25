import CoreLocation

enum LocationError: LocalizedError {
    case denied
    var errorDescription: String? { "Location is turned off for this app. Turn it on in Settings, or search for a place." }
}

@MainActor
final class LocationProvider: NSObject, CLLocationManagerDelegate {
    private let manager = CLLocationManager()
    /// Everyone who asked gets the same answer.
    private var waiting: [CheckedContinuation<CLLocation, Error>] = []
    private static let unnamed = "Current location"

    override init() {
        super.init()
        manager.delegate = self
        manager.desiredAccuracy = kCLLocationAccuracyKilometer
    }

    /// Returns `known` when the phone is still there, which saves looking up the name.
    func currentPlace(known: Place? = nil) async throws -> Place {
        let location = try await locate()
        let here = Place(name: "", detail: "", latitude: location.coordinate.latitude, longitude: location.coordinate.longitude)
        if let known, known.name != Self.unnamed, known.isSameSpot(as: here) { return known }
        let mark = try? await CLGeocoder().reverseGeocodeLocation(location).first
        return Place(name: mark?.locality ?? mark?.name ?? Self.unnamed, detail: mark?.administrativeArea ?? "",
                     latitude: location.coordinate.latitude, longitude: location.coordinate.longitude,
                     isCurrentLocation: true)
    }

    private func locate() async throws -> CLLocation {
        try await withCheckedThrowingContinuation { continuation in
            waiting.append(continuation)
            if waiting.count == 1 { proceed() }
        }
    }

    private func proceed() {
        guard !waiting.isEmpty else { return }
        switch manager.authorizationStatus {
        case .notDetermined: manager.requestWhenInUseAuthorization()
        case .authorizedWhenInUse, .authorizedAlways: manager.requestLocation()
        default: finish(.failure(LocationError.denied))
        }
    }

    private func finish(_ result: Result<CLLocation, Error>) {
        let all = waiting
        waiting = []
        all.forEach { $0.resume(with: result) }
    }

    // Core Location calls these on the main thread, where the manager was created.
    nonisolated func locationManagerDidChangeAuthorization(_ manager: CLLocationManager) {
        MainActor.assumeIsolated {
            if self.manager.authorizationStatus != .notDetermined { proceed() }
        }
    }

    nonisolated func locationManager(_ manager: CLLocationManager, didUpdateLocations locations: [CLLocation]) {
        guard let last = locations.last else { return }
        MainActor.assumeIsolated { finish(.success(last)) }
    }

    nonisolated func locationManager(_ manager: CLLocationManager, didFailWithError error: Error) {
        MainActor.assumeIsolated { finish(.failure(error)) }
    }
}
