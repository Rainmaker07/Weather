import Foundation
import Observation
import WidgetKit

@MainActor
@Observable
final class WeatherStore {
    private(set) var place: Place?
    private(set) var forecast: Forecast?
    private(set) var warnings: WarningsState = .loading
    /// The last check failed. Warnings from an earlier one may still be on screen.
    private(set) var warningsFailed = false
    private(set) var isLoading = false
    /// Set when the last attempt failed. An older forecast may still be on screen.
    private(set) var problem: String?
    /// Which source each value comes from. Changing it fetches again.
    var choices = SourceChoices.load() {
        didSet {
            guard choices != oldValue else { return }
            choices.save()
            cache = [:]
            Task { await refresh() }
        }
    }

    /// Saved places, in the order they are swiped through.
    private(set) var places: [Place] = WeatherStore.loadPlaces() {
        didSet {
            UserDefaults.standard.set(try? JSONEncoder().encode(places), forKey: Self.placesKey)
            share()
        }
    }
    /// Where the phone was last found.
    private(set) var here: Place?

    private let location = LocationProvider()
    /// Forecasts of places visited since the start, so that swiping back shows them at once.
    private var cache: [String: Forecast] = [:]
    private static let placesKey = "places"
    private var isChecking = false
    private let usesSampleData: Bool

    /// Whether the warnings have been checked since the app started, or for this place.
    private var hasCheckedWarnings = false

    private struct Saved: Codable {
        var place: Place
        var forecast: Forecast?
        /// Optional: older saves lack them.
        var warnings: [WeatherWarning]?
        var here: Place?
    }

    private static func loadPlaces() -> [Place] {
        UserDefaults.standard.data(forKey: placesKey).flatMap { try? JSONDecoder().decode([Place].self, from: $0) } ?? []
    }

    /// The current location, once it has been used, then the saved places, then one only being looked at.
    var pages: [Place] {
        let mine = place?.isCurrentLocation == true ? place : here
        return (mine.map { [$0] } ?? []) + places + (isUnsaved ? place.map { [$0] } ?? [] : [])
    }

    /// The place on screen was looked up but not kept.
    var isUnsaved: Bool {
        guard let place, !place.isCurrentLocation else { return false }
        return !places.contains { $0.isSameSpot(as: place) }
    }

    var page: Int? {
        guard let place else { return nil }
        return pages.firstIndex { place.isCurrentLocation ? $0.isCurrentLocation : !$0.isCurrentLocation && $0.isSameSpot(as: place) }
    }

    /// Goes to the page before or after, if there is one.
    func step(_ by: Int) async {
        guard let page, pages.indices.contains(page + by) else { return }
        let target = pages[page + by]
        await select(target)
        // The phone may have moved since it was last found.
        if target.isCurrentLocation { await relocate() }
    }

    private func relocate() async {
        guard let place, place.isCurrentLocation, let found = try? await location.currentPlace(known: place),
              self.place == place, found != place else { return }
        await select(found)
    }

    func save(_ newPlace: Place) {
        guard !newPlace.isCurrentLocation, !places.contains(where: { $0.isSameSpot(as: newPlace) }) else { return }
        places.append(newPlace)
    }

    func removePlaces(at offsets: IndexSet) {
        let wasShown = place.map { shown in !shown.isCurrentLocation && offsets.contains { places[$0].isSameSpot(as: shown) } } ?? false
        var rest = places
        for i in offsets.reversed() { rest.remove(at: i) }
        places = rest
        // Its neighbour takes its place on the screen.
        if wasShown, let next = rest.isEmpty ? here : rest[min(offsets.first ?? 0, rest.count - 1)] {
            Task { await select(next) }
        }
    }

    func movePlaces(from offsets: IndexSet, to destination: Int) {
        let moving = offsets.map { places[$0] }
        var rest = places.enumerated().filter { !offsets.contains($0.offset) }.map(\.element)
        rest.insert(contentsOf: moving, at: destination - offsets.filter { $0 < destination }.count)
        places = rest
    }

    /// One at a time, so that the last save wins.
    private static let disk = DispatchQueue(label: "last-forecast", qos: .utility)
    private static let savedURL = URL.applicationSupportDirectory.appending(path: "last-forecast.json")

    init() {
        usesSampleData = false
        // Once, the place in use from before places could be saved becomes the first saved one.
        let isFirstRunWithPlaces = UserDefaults.standard.object(forKey: Self.placesKey) == nil
        defer {
            if isFirstRunWithPlaces { UserDefaults.standard.set(try? JSONEncoder().encode(places), forKey: Self.placesKey) }
        }
        guard let data = try? Data(contentsOf: Self.savedURL),
              let saved = try? JSONDecoder().decode(Saved.self, from: data) else { return }
        place = saved.place
        here = saved.here
        forecast = saved.forecast?.broughtUpToDate()
        if isFirstRunWithPlaces, !saved.place.isCurrentLocation { places = [saved.place] }
        // Shown until the first check, and without a connection.
        let known = WarningsState.loaded(saved.warnings ?? [])
        if known.hasActive(at: .now) { warnings = known }
    }

    #if DEBUG
    init(sample: Sample) {
        usesSampleData = true
        place = sample.place
        forecast = sample.forecast
        warnings = .loaded(sample.warnings)
        places = [sample.place, Place(name: "Berlin", detail: "Germany", latitude: 52.52, longitude: 13.4)]
    }
    #endif

    func select(_ newPlace: Place) async {
        guard newPlace != place else { return await refresh() }
        if newPlace.isCurrentLocation { here = newPlace }
        if let place, let forecast { cache[Self.spot(place)] = forecast }
        // A short walk shouldn't empty the screen.
        if place?.isNear(newPlace) != true {
            forecast = cache[Self.spot(newPlace)]?.broughtUpToDate()
            warnings = .loading
            warningsFailed = false
            hasCheckedWarnings = false
        }
        place = newPlace
        save()
        await refresh()
    }

    func useCurrentLocation() async {
        problem = nil
        isLoading = true
        do {
            let found = try await location.currentPlace()
            isLoading = false
            await select(found)
        } catch {
            isLoading = false
            problem = error is LocationError ? error.localizedDescription
                : "Couldn’t find your location. Try again, or search for a place."
        }
    }

    /// Called when the app comes to the front, and now and then while it is there.
    func refreshIfOld() async {
        guard !usesSampleData, !isLoading, !isChecking, let place else { return }
        isChecking = true
        defer { isChecking = false }
        if !warningsFailed, hasCheckedWarnings, let forecast, forecast.isRecent() { return }
        // Shown until the new one arrives, or for longer without a connection.
        if let newer = forecast?.broughtUpToDate(), newer != forecast { forecast = newer }
        // Finding the phone can take seconds. It is mostly where it was, so the forecast doesn't wait for that.
        async let refreshed: Void = refresh()
        if place.isCurrentLocation, let here = try? await location.currentPlace(known: place), self.place == place,
           here != place {
            await select(here)
        }
        await refreshed
    }

    /// Something couldn't be fetched, so it is worth trying again soon.
    var needsRetry: Bool { problem != nil || warningsFailed }

    func refresh() async {
        guard !usesSampleData, let place else { return }
        isLoading = true
        let chosen = choices
        async let newForecast = OpenMeteo.forecast(for: place)
        async let newAir = OpenMeteo.air(for: place)
        async let newWarnings = BrightSky.warnings(for: place)
        // The other sources need the time zone. When it is known already, they don't have to wait for the forecast.
        let zone = forecast?.timeZone
        async let early = Sources.fetch(zone == nil ? [] : chosen.extra, for: place, timeZone: zone ?? .current)

        var forecastResult: Forecast? = try? await newForecast
        if let base = forecastResult {
            let data = await (base.timeZone == zone ? early
                              : Sources.fetch(chosen.extra, for: place, timeZone: base.timeZone))
            forecastResult = base.applying(chosen, data)
        }
        // The forecast doesn't wait for the air quality and the warnings.
        if var early = forecastResult, place == self.place, chosen == choices, !Task.isCancelled {
            early.keepAir(from: forecast)
            forecast = early
        }
        let air = try? await newAir
        let warningsResult = (try? await newWarnings) ?? .failed

        // The user may have switched places or sources, or let go of pull-to-refresh, meanwhile.
        guard place == self.place, chosen == choices else { return }
        isLoading = false
        guard !Task.isCancelled else { return }
        warningsFailed = warningsResult == .failed
        if !warningsFailed { hasCheckedWarnings = true }
        // Warnings known to be in force don't disappear because a later check failed.
        if !warningsFailed || !warnings.hasActive(at: .now) { warnings = warningsResult }
        if var fresh = forecastResult {
            if let air {
                fresh.airQualityIndex = air.index
                fresh.pollen = air.pollen
                fresh.airFetchedAt = .now
            } else {
                fresh.keepAir(from: forecast)
            }
            forecast = fresh
            problem = nil
        } else {
            problem = forecast == nil ? "Couldn’t load the forecast. Check your connection and try again."
                : "Couldn’t update. Showing the last saved forecast."
        }
        save()
        share()
    }

    private static func spot(_ place: Place) -> String { "\(place.queryLatitude),\(place.queryLongitude)" }

    /// Leaves the latest for the widgets and the background checks.
    private func share() {
        guard !usesSampleData, let place else { return }
        let snapshot = Snapshot(place: place, forecast: forecast.map { Snapshot.trimmed($0) }, choices: choices, places: places, here: here)
        Self.disk.async {
            snapshot.save()
            WidgetCenter.shared.reloadAllTimelines()
        }
    }

    private func save() {
        guard let place else { return }
        let saved = Saved(place: place, forecast: forecast, warnings: warnings.active(at: .now), here: here), url = Self.savedURL
        Self.disk.async {
            try? FileManager.default.createDirectory(at: .applicationSupportDirectory, withIntermediateDirectories: true)
            try? JSONEncoder().encode(saved).write(to: url, options: .atomic)
        }
    }
}
