import Foundation
import Observation

@MainActor
@Observable
final class WeatherStore {
    private(set) var place: Place?
    private(set) var forecast: Forecast?
    private(set) var warnings: WarningsState = .loading
    private(set) var isLoading = false
    /// Set when the last attempt failed. An older forecast may still be on screen.
    private(set) var problem: String?
    /// Which source each value comes from. Changing it fetches again.
    var choices = SourceChoices.load() {
        didSet {
            guard choices != oldValue else { return }
            choices.save()
            Task { await refresh() }
        }
    }

    private let location = LocationProvider()
    private let usesSampleData: Bool

    private struct Saved: Codable {
        var place: Place
        var forecast: Forecast?
    }

    private static let savedURL = URL.applicationSupportDirectory.appending(path: "last-forecast.json")

    init() {
        usesSampleData = false
        guard let data = try? Data(contentsOf: Self.savedURL),
              let saved = try? JSONDecoder().decode(Saved.self, from: data) else { return }
        place = saved.place
        forecast = saved.forecast
    }

    #if DEBUG
    init(sample: Sample) {
        usesSampleData = true
        place = sample.place
        forecast = sample.forecast
        warnings = .loaded(sample.warnings)
    }
    #endif

    func select(_ newPlace: Place) async {
        guard newPlace != place else { return await refresh() }
        place = newPlace
        forecast = nil
        warnings = .loading
        save()
        await refresh()
    }

    func useCurrentLocation() async {
        problem = nil
        isLoading = true
        do {
            let here = try await location.currentPlace()
            isLoading = false
            await select(here)
        } catch {
            isLoading = false
            problem = error is LocationError ? error.localizedDescription
                : "Couldn’t find your location. Try again, or search for a place."
        }
    }

    /// Called when the app comes to the front.
    func refreshIfOld() async {
        guard !usesSampleData, !isLoading, let place else { return }
        if warnings != .failed, warnings != .loading, let forecast,
           forecast.fetchedAt.timeIntervalSinceNow > -600 { return }
        if place.isCurrentLocation, let here = try? await location.currentPlace(), self.place == place,
           (here.queryLatitude, here.queryLongitude) != (place.queryLatitude, place.queryLongitude) {
            await select(here)
        } else {
            await refresh()
        }
    }

    func refresh() async {
        guard !usesSampleData, let place else { return }
        isLoading = true
        let chosen = choices
        async let newForecast = OpenMeteo.forecast(for: place)
        async let newAir = OpenMeteo.air(for: place)
        async let newWarnings = BrightSky.warnings(for: place)

        var forecastResult: Forecast? = try? await newForecast
        if let base = forecastResult {
            forecastResult = base.applying(chosen, await Self.fetch(chosen.extra, for: place, timeZone: base.timeZone))
        }
        let air = try? await newAir
        let warningsResult = (try? await newWarnings) ?? .failed

        // The user may have switched places or sources, or let go of pull-to-refresh, meanwhile.
        guard place == self.place, chosen == choices else { return }
        isLoading = false
        guard !Task.isCancelled else { return }
        warnings = warningsResult
        if var fresh = forecastResult {
            fresh.airQualityIndex = air?.index
            fresh.pollen = air?.pollen
            forecast = fresh
            problem = nil
            save()
        } else {
            problem = forecast == nil ? "Couldn’t load the forecast. Check your connection and try again."
                : "Couldn’t update. Showing the last saved forecast."
        }
    }

    /// A source that fails is left out of the result.
    private nonisolated static func fetch(_ sources: Set<WeatherSource>, for place: Place,
                                          timeZone: TimeZone) async -> [WeatherSource: SourceData] {
        await withTaskGroup(of: (WeatherSource, SourceData?).self) { group in
            for source in sources {
                group.addTask {
                    if let model = source.openMeteoModel {
                        return (source, try? await OpenMeteo.data(model: model, for: place))
                    }
                    if source == .apple {
                        return (source, try? await AppleWeather.data(for: place, timeZone: timeZone))
                    }
                    return (source, try? await BrightSky.data(for: place, timeZone: timeZone))
                }
            }
            var result: [WeatherSource: SourceData] = [:]
            for await (source, data) in group { result[source] = data }
            return result
        }
    }

    private func save() {
        guard let place, let data = try? JSONEncoder().encode(Saved(place: place, forecast: forecast)) else { return }
        try? FileManager.default.createDirectory(at: .applicationSupportDirectory, withIntermediateDirectories: true)
        try? data.write(to: Self.savedURL, options: .atomic)
    }
}
