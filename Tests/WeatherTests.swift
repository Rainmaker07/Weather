import UIKit
import XCTest
@testable import Weathervane

final class WeatherTests: XCTestCase {
    private let t0 = Date(timeIntervalSince1970: 1_797_944_400)

    private func hour(_ i: Int, rain: Double = 0, chance: Int = 0, code: Int = 3) -> Forecast.Hour {
        .init(start: t0.addingTimeInterval(Double(i) * 3600), temperature: 5, code: code, isDay: true,
              precipitation: rain, probability: chance)
    }

    private func summary(_ hours: [Forecast.Hour], now: Date? = nil) -> String {
        RainSummary.text(hours: hours, now: now ?? t0) { "h\(Int($0.timeIntervalSince(self.t0) / 3600))" }
    }

    /// Every icon in the picker must be in the built app, or choosing it would fail.
    func testAppIconsAreBuiltIn() {
        let icons = Bundle.main.infoDictionary?["CFBundleIcons"] as? [String: Any]
        let alternates = icons?["CFBundleAlternateIcons"] as? [String: Any] ?? [:]
        XCTAssertEqual(Set(alternates.keys), Set(AppIconChoice.allCases.compactMap(\.alternateName)))
        for icon in AppIconChoice.allCases {
            XCTAssertNotNil(UIImage(named: "Preview" + icon.rawValue), icon.name)
        }
    }

    /// Every style needs a picture for every kind of weather, by day and by night.
    func testBackgroundsAreBuiltIn() {
        XCTAssertNotNil(UIImage(named: "window-drop"))
        for code in [0, 1, 2, 3, 45, 48, 51, 53, 55, 56, 57, 61, 63, 65, 66, 67, 71, 73, 75, 77, 80, 81, 82, 85, 86, 95, 96, 99, -1] {
            for isDay in [true, false] {
                let scene = WeatherScene(code: code, isDay: isDay)
                for style in BackdropStyle.allCases where style != .plain {
                    XCTAssertNotNil(UIImage(named: scene.picture(style)), scene.picture(style))
                }
            }
        }
        let kinds: [Int: WeatherScene.Kind] = [0: .clear, 2: .partly, 3: .overcast, 45: .fog, 55: .rain, 67: .rain, 71: .snow,
                                               77: .snow, 82: .rain, 86: .snow, 96: .storm]
        for (code, kind) in kinds { XCTAssertEqual(WeatherScene(code: code, isDay: true).kind, kind, "\(code)") }
        XCTAssertTrue(WeatherScene(code: 61, isDay: false).needsDarkening)
        XCTAssertFalse(WeatherScene(code: 0, isDay: false).needsDarkening)
    }

    func testSmallTilesPairUp() {
        func tile(_ kind: CardKind) -> CardSettings {
            var card = CardSettings(kind)
            card.tile = true
            return card
        }
        // Hourly has no small form, so asking for one changes nothing.
        let cards = [tile(.sun), tile(.moon), tile(.uv), tile(.hourly), tile(.wind), CardSettings(.daily), tile(.pollen)]
        XCTAssertEqual(CardSettings.rows(cards).map { $0.map(\.kind) },
                       [[.sun, .moon], [.uv], [.hourly], [.wind], [.daily], [.pollen]])
    }

    func testRainSummary() {
        XCTAssertEqual(summary((0..<14).map { hour($0) }), "No rain expected in the next 12 hours.")
        XCTAssertEqual(summary((0..<14).map { hour($0, chance: 40) }),
                       "Mostly dry, with up to a 40% chance of rain in the next 12 hours.")
        XCTAssertEqual(summary((0..<14).map { (2...3).contains($0) ? hour($0, rain: 1, chance: 80, code: 61) : hour($0) }),
                       "Rain likely from h2 to about h4.")
        XCTAssertEqual(summary((0..<14).map { $0 < 3 ? hour($0, rain: 1, chance: 80, code: 73) : hour($0) }),
                       "Snow likely until about h3.")
        XCTAssertEqual(summary((0..<14).map { hour($0, rain: 1, chance: 80, code: 61) }), "Rain likely for the next 12 hours.")
        XCTAssertEqual(summary([]), "No hourly forecast available.")
    }

    func testSummaryIgnoresHoursThatAreOver() {
        let hours = (0..<14).map { $0 == 0 ? hour(0, rain: 1, chance: 90, code: 61) : hour($0) }
        XCTAssertEqual(summary(hours, now: t0.addingTimeInterval(3700)), "No rain expected in the next 12 hours.")
    }

    func testForecastDecodingShiftsRainToTheHourItFallsIn() throws {
        let json = """
        {"timezone":"Europe/Berlin","utc_offset_seconds":3600,
         "current":{"time":1797944400,"temperature_2m":8.6,"apparent_temperature":5.1,"relative_humidity_2m":82,"weather_code":3,"is_day":1,"wind_speed_10m":32,"wind_direction_10m":270,"wind_gusts_10m":51.1},
         "hourly":{"time":[1797944400,1797948000,1797951600],"temperature_2m":[8.6,8,null],"weather_code":[3,61,3],"is_day":[1,1,0],"precipitation":[0,0,1.2],"precipitation_probability":[5,10,90]},
         "daily":{"time":[1797894000],"weather_code":[61],"temperature_2m_min":[4],"temperature_2m_max":[9],"precipitation_probability_max":[null],"precipitation_sum":[1.2],"sunrise":[1797924960],"sunset":[1797951780],"uv_index_max":[0.5]}}
        """
        let forecast = try OpenMeteo.decodeForecast(Data(json.utf8), now: t0)
        XCTAssertEqual(forecast.hours.map(\.precipitation), [0, 1.2])
        XCTAssertEqual(forecast.hours.map(\.probability), [10, 90])
        XCTAssertEqual(forecast.current.windDirection, 270)
        XCTAssertNil(forecast.days[0].probability)
        XCTAssertEqual(forecast.upcomingDays(from: t0).count, 1)
        XCTAssertTrue(forecast.upcomingDays(from: t0.addingTimeInterval(86400)).isEmpty)
        let saved = try JSONDecoder().decode(Forecast.self, from: JSONEncoder().encode(forecast))
        XCTAssertEqual(saved, forecast)
    }

    /// The service gives every midnight in today's offset from UTC, even after the clocks have changed.
    func testDaysAfterTheClocksChange() throws {
        let formatter = ISO8601DateFormatter()
        func time(_ text: String) -> Date { formatter.date(from: text)! }
        let calendar = Calendars.inZone("Europe/Berlin")
        // Summer time ends on 25 October 2026.
        for (given, expected) in [("2026-10-24T22:00:00Z", "2026-10-24T22:00:00Z"),
                                  ("2026-10-25T22:00:00Z", "2026-10-25T23:00:00Z"),
                                  ("2027-03-28T23:00:00Z", "2027-03-28T22:00:00Z")] {
            XCTAssertEqual(OpenMeteo.midnight(time(given).timeIntervalSince1970, calendar), time(expected))
        }
    }

    /// Without a connection, a saved forecast moves on with the clock.
    func testOldForecastIsBroughtUpToDate() {
        var later = hour(5, code: 61)
        later.temperature = 9
        later.feelsLike = 7
        later.pressure = 1001
        let forecast = Forecast(fetchedAt: t0, timeZoneID: "Europe/Berlin",
                                current: .init(temperature: 1, feelsLike: -2, humidity: 80, code: 3, isDay: true,
                                               windSpeed: 10, windDirection: 180, windGusts: 20),
                                hours: (0..<5).map { hour($0) } + [later], days: [], airQualityIndex: nil)
        XCTAssertEqual(forecast.broughtUpToDate(at: t0.addingTimeInterval(1800)), forecast)
        let moved = forecast.broughtUpToDate(at: t0.addingTimeInterval(5.5 * 3600))
        XCTAssertEqual(moved.current.temperature, 9)
        XCTAssertEqual(moved.current.feelsLike, 7)
        XCTAssertEqual(moved.current.code, 61)
        XCTAssertEqual(moved.current.pressure, 1001)
        XCTAssertEqual(moved.current.humidity, 80, "Not in the hourly values, so the last reading stays")
        XCTAssertEqual(moved.fetchedAt, t0)
        // Past the end of the forecast there is nothing better than the last reading.
        XCTAssertEqual(forecast.broughtUpToDate(at: t0.addingTimeInterval(9 * 3600)), forecast)

        XCTAssertTrue(forecast.isRecent(at: t0.addingTimeInterval(300)))
        XCTAssertFalse(forecast.isRecent(at: t0.addingTimeInterval(700)))
        var before = forecast
        before.fetchedAt = t0.addingTimeInterval(-60)
        XCTAssertFalse(before.isRecent(at: t0.addingTimeInterval(60)), "A new hour has begun")
    }

    /// One source's pressure now must not be compared with another's three hours ago.
    func testPressureChangeStaysWithinOneSource() {
        var earlier = hour(-3)
        earlier.pressure = 1000
        var base = Forecast(fetchedAt: t0, timeZoneID: "Europe/Berlin",
                            current: .init(temperature: 1, feelsLike: -2, humidity: 80, code: 3, isDay: true,
                                           windSpeed: 10, windDirection: 180, windGusts: 20),
                            hours: [earlier, hour(-2), hour(-1), hour(0)], days: [], airQualityIndex: nil)
        base.current.pressure = 1000.5
        var choices = SourceChoices()
        XCTAssertEqual(base.applying(choices, [:], now: t0).pressureDifference(from: t0), 0.5)
        choices.pressure = .apple
        XCTAssertEqual(base.applying(choices, [:], now: t0).pressureDifference(from: t0), 0.5, "Apple failed: all automatic")
        var apple = SourceData()
        apple.current.pressure = 1004
        XCTAssertNil(base.applying(choices, [.apple: apple], now: t0).pressureDifference(from: t0))
        apple.hours[earlier.start] = .init(pressure: 1001)
        XCTAssertEqual(base.applying(choices, [.apple: apple], now: t0).pressureDifference(from: t0), 3)
    }

    /// A failed air quality check keeps the last figures for a while.
    func testAirQualityOutlivesAFailedCheck() {
        let empty = Forecast(fetchedAt: t0, timeZoneID: "Europe/Berlin",
                             current: .init(temperature: 1, feelsLike: -2, humidity: 80, code: 3, isDay: true,
                                            windSpeed: 10, windDirection: 180, windGusts: 20),
                             hours: [], days: [], airQualityIndex: nil)
        var earlier = empty
        earlier.airQualityIndex = 34
        earlier.airFetchedAt = t0
        var soon = empty, late = empty
        soon.keepAir(from: earlier, at: t0.addingTimeInterval(3600))
        XCTAssertEqual(soon.airQualityIndex, 34)
        XCTAssertEqual(soon.airFetchedAt, t0, "It doesn't get younger by being kept")
        late.keepAir(from: earlier, at: t0.addingTimeInterval(4 * 3600))
        XCTAssertNil(late.airQualityIndex)
    }

    func testSunProtection() throws {
        let hours = (0..<6).map { i in
            var hour = hour(i)
            hour.uv = (2...3).contains(i) ? 4 : 1
            return hour
        }
        let forecast = Forecast(fetchedAt: t0, timeZoneID: "UTC",
                                current: .init(temperature: 1, feelsLike: -2, humidity: 80, code: 3, isDay: true,
                                               windSpeed: 10, windDirection: 180, windGusts: 20),
                                hours: hours, days: [], airQualityIndex: nil)
        let span = try XCTUnwrap(forecast.sunProtection(from: t0))
        XCTAssertEqual(span.start, t0.addingTimeInterval(2 * 3600))
        XCTAssertEqual(span.end, t0.addingTimeInterval(4 * 3600))
        XCTAssertNil(forecast.sunProtection(from: t0.addingTimeInterval(4.5 * 3600)))
    }

    func testFeelsLikeCardSaysSo() {
        var card = CardSettings(.temperature)
        XCTAssertEqual(card.title, "Temperature")
        card.temperature = .feelsLike
        XCTAssertEqual(card.title, "Feels like")
    }

    func testLayoutsHaveEachCardOnce() {
        for layout in CardLayout.allCases {
            XCTAssertEqual(Set(layout.cards.map(\.kind)).count, layout.cards.count, layout.name)
            for card in layout.cards where card.tile { XCTAssertTrue(card.kind.canBeTile, layout.name) }
        }
    }

    func testPollenForecast() throws {
        let json = #"""
        {"last_update":"2027-04-10 11:00 Uhr","content":[
          {"region_id":10,"region_name":"Nord","partregion_id":12,"partregion_name":"Geest",
           "Pollen":{"Birke":{"today":"1","tomorrow":"2-3","dayafter_to":"-1"},"Graeser":{"today":"0","tomorrow":"0-1","dayafter_to":"0"}}},
          {"region_id":50,"region_name":"Brandenburg und Berlin","partregion_id":-1,"partregion_name":"",
           "Pollen":{"Birke":{"today":"3","tomorrow":"3","dayafter_to":"3"}}}]}
        """#
        let day = ISO8601DateFormatter()
        let issued = day.date(from: "2027-04-10T12:00:00Z")!
        let hamburg = try XCTUnwrap(PollenForecast.area(latitude: 53.55, longitude: 9.99))
        XCTAssertEqual(hamburg.part, 12)
        XCTAssertNil(PollenForecast.area(latitude: 51.5, longitude: -0.12))
        let north = try XCTUnwrap(try PollenForecast.decode(Data(json.utf8), region: 10, part: 12, now: issued))
        XCTAssertEqual(north.region, "Geest")
        XCTAssertEqual(north.rows.map(\.plant), ["Birch", "Grass"])
        XCTAssertEqual(north.rows[0].days, [1, 2.5, nil])
        XCTAssertEqual(PollenForecast.name(north.rows[0].days[1]), "Med–high")
        // Read a day later, "tomorrow" has become today.
        let later = try XCTUnwrap(try PollenForecast.decode(Data(json.utf8), region: 10, part: 12,
                                                             now: issued.addingTimeInterval(86400)))
        XCTAssertEqual(later.rows[0].days, [2.5, nil, nil])
        XCTAssertThrowsError(try PollenForecast.decode(Data(json.utf8), region: 10, part: 12,
                                                       now: issued.addingTimeInterval(5 * 86400)), "Too old")
        let berlin = try XCTUnwrap(try PollenForecast.decode(Data(json.utf8), region: 50, part: -1, now: issued))
        XCTAssertEqual(berlin.region, "Brandenburg und Berlin")
    }

    func testCertaintyFromModelRuns() throws {
        let start = 1_798_498_800  // Midnight in Berlin.
        let times = (0..<24).map { start + $0 * 3600 }
        let body: [String: Any] = [
            "timezone": "Europe/Berlin",
            "hourly": [
                "time": times,
                "temperature_2m": times.map { _ in 2.0 },
                "temperature_2m_member01": times.map { _ in 4.0 },
                "temperature_2m_member02": times.map { _ in 12.0 },
                "precipitation": times.map { _ in 0.0 },
                "precipitation_member01": times.map { _ in 0.1 },
                "precipitation_member02": times.map { _ in 0.0 },
            ] as [String: Any],
        ]
        let days = try DayCertainty.decode(JSONSerialization.data(withJSONObject: body))
        XCTAssertEqual(days.count, 1)
        XCTAssertEqual(days[0].high, 2...12)
        XCTAssertEqual(days[0].rainChance, 33)
        XCTAssertEqual(days[0].verdict, "Uncertain")
        XCTAssertEqual(DayCertainty.text(-1.4...3.6), "-1 to 4°")
    }

    func testWhatIsWorthANotification() {
        var memory = Alerting()
        let wanted = Alerting.Wanted(rain: true, warnings: true, level: 2)
        let storm = WeatherWarning(id: "s", title: "Storm", text: "Gusts.", level: 3, onset: t0)
        let fog = WeatherWarning(id: "f", title: "Fog", text: "Thick.", level: 1, onset: t0)
        let coming: [Radar.Point] = [.init(minutes: 0, rate: 0), .init(minutes: 20, rate: 1)]
        let first = memory.messages(rain: coming, warnings: [storm, fog], place: "Hamburg", wanted: wanted, now: t0)
        XCTAssertEqual(first.map(\.title), ["Storm – Hamburg", "Rain soon – Hamburg"])
        XCTAssertEqual(first.last?.body, "Starting in about 20 minutes.")
        XCTAssertEqual(memory.messages(rain: coming, warnings: [storm, fog], place: "Hamburg", wanted: wanted,
                                       now: t0.addingTimeInterval(900)), [], "Said already")
        let raining: [Radar.Point] = [.init(minutes: 0, rate: 1)]
        XCTAssertEqual(memory.messages(rain: raining, warnings: [], place: "Hamburg", wanted: wanted,
                                       now: t0.addingTimeInterval(4 * 3600)), [], "It is too late to announce it")
    }

    /// The widgets get a short copy.
    func testSnapshotIsSmall() throws {
        let forecast = Forecast(fetchedAt: t0, timeZoneID: "Europe/Berlin",
                                current: .init(temperature: 1, feelsLike: -2, humidity: 80, code: 3, isDay: true,
                                               windSpeed: 10, windDirection: 180, windGusts: 20),
                                hours: (-24..<240).map { hour($0) }, days: [], airQualityIndex: nil)
        let short = Snapshot.trimmed(forecast, now: t0)
        XCTAssertEqual(short.hours.count, 36)
        XCTAssertEqual(short.hours.first?.start, t0)
    }

    @MainActor
    func testCardsMovePastHiddenOnes() {
        let store = CardStore(sample: [CardKind.temperature, .tides, .wind, .uv].map { CardSettings($0) })
        let shown: [CardKind] = [.temperature, .wind, .uv]
        store.move(.wind, by: -1, among: shown)
        XCTAssertEqual(store.cards.map(\.kind), [.wind, .temperature, .tides, .uv])
        store.move(.wind, by: 1, among: [.wind, .temperature, .uv])
        XCTAssertEqual(store.cards.map(\.kind), [.temperature, .wind, .tides, .uv])
        store.move(.uv, by: 1, among: [.temperature, .wind, .uv])
        XCTAssertEqual(store.cards.count, 4)
    }

    func testDwdPollenDecidesTheLevels() {
        let dwd = PollenForecast(region: "", rows: [.init(plant: "Hazel", days: [1, nil, nil]),
                                                    .init(plant: "Alder", days: [2.5, nil, nil]),
                                                    .init(plant: "Grass", days: [0, 3, 3])])
        XCTAssertEqual(dwd.today(.tree), .high)
        XCTAssertEqual(dwd.today(.grass), .minimal)
        XCTAssertNil(dwd.today(.weed))
    }

    func testActiveWarnings() {
        let over = WeatherWarning(id: "a", title: "", text: "", onset: t0, expires: t0.addingTimeInterval(60))
        let open = WeatherWarning(id: "b", title: "", text: "", onset: t0)
        XCTAssertEqual(WarningsState.loaded([over, open]).active(at: t0.addingTimeInterval(120)).map(\.id), ["b"])
        XCTAssertFalse(WarningsState.loaded([over]).hasActive(at: t0.addingTimeInterval(120)))
        XCTAssertFalse(WarningsState.failed.hasActive(at: t0))
    }

    func testOverallCondition() {
        XCTAssertEqual(Conditions.overall([3, 3, 0, 61]), 61)
        XCTAssertEqual(Conditions.overall([3, 0, 0]), 0)
        XCTAssertNil(Conditions.overall([]))
    }

    func testNearbyPlaces() {
        let berlin = Place(name: "", detail: "", latitude: 52.52, longitude: 13.40)
        let nextStreet = Place(name: "", detail: "", latitude: 52.521, longitude: 13.401)
        let suburb = Place(name: "", detail: "", latitude: 52.54, longitude: 13.42)
        let potsdam = Place(name: "", detail: "", latitude: 52.40, longitude: 13.06)
        XCTAssertTrue(berlin.isSameSpot(as: nextStreet))
        XCTAssertFalse(berlin.isSameSpot(as: suburb))
        XCTAssertTrue(berlin.isNear(suburb))
        XCTAssertFalse(berlin.isNear(potsdam))
    }

    func testWarnings() throws {
        func alert(_ id: String, _ severity: String, status: String = "actual", type: String = "prepare") -> String {
            """
            {"id":1,"alert_id":"\(id)","status":"\(status)","effective":"2026-12-22T09:00:00+00:00","onset":"2026-12-22T11:00:00+00:00","expires":null,"response_type":"\(type)","severity":"\(severity)","event_en":"wind gusts","event_de":"WINDBÖEN","headline_en":"Official WARNING","description_en":"Gusts.","description_de":"Böen.","instruction_en":null}
            """
        }
        let json = "{\"alerts\":[\(alert("a", "minor")),\(alert("b", "severe")),\(alert("c", "extreme", status: "test")),\(alert("d", "minor", type: "allclear"))],\"location\":null}"
        let list = try BrightSky.decodeWarnings(Data(json.utf8))
        XCTAssertEqual(list.map(\.id), ["b", "a"])
        XCTAssertEqual(list.map(\.level), [3, 1])
        XCTAssertEqual(list[0].title, "Wind gusts")
        XCTAssertTrue(list[0].isActive(at: .now))
    }

    // An iPad build would need all four orientations, or App Store Connect rejects the upload.
    func testAppIsBuiltForIPhoneOnly() {
        XCTAssertEqual(Bundle.main.object(forInfoDictionaryKey: "UIDeviceFamily") as? [Int], [1])
    }

    func testMixingSources() throws {
        let start = t0
        let base = Forecast(fetchedAt: t0, timeZoneID: "Europe/Berlin",
                            current: .init(temperature: 1, feelsLike: -2, humidity: 80, code: 3, isDay: true,
                                           windSpeed: 10, windDirection: 180, windGusts: 20),
                            hours: [hour(0)], days: [], airQualityIndex: nil)
        var station = SourceData()
        station.current.temperature = 4
        station.hours[start] = .init(temperature: 6, precipitation: 2)
        var choices = SourceChoices()
        choices.temperature = .brightSky
        choices.wind = .ecmwf

        let mixed = base.applying(choices, [.brightSky: station], now: t0)
        XCTAssertEqual(mixed.current.temperature, 4)
        XCTAssertEqual(mixed.current.feelsLike, -2)
        XCTAssertEqual(mixed.hours[0].temperature, 6)
        XCTAssertEqual(mixed.hours[0].precipitation, 0, "Rain was not chosen from this source")
        XCTAssertEqual(mixed.current.windSpeed, 10)
        XCTAssertEqual(mixed.notes?.count, 2, "One source failed and one has gaps")
        XCTAssertNil(choices.everything)
        choices.everything = .gfs
        XCTAssertEqual(choices.extra, [.gfs])
    }

    func testCompass() {
        XCTAssertEqual([0, 44, 270, 350, 360].map { Conditions.compass($0) }, ["N", "NE", "W", "N", "N"])
    }

    @MainActor
    func testOldSettingsStillLoad() throws {
        let choices = try JSONDecoder().decode(SourceChoices.self, from: Data(#"{"temperature":"gfs","wind":"ecmwf"}"#.utf8))
        XCTAssertEqual(choices.temperature, .gfs)
        XCTAssertEqual(choices.pressure, .automatic)
        let cards = try JSONDecoder().decode([CardSettings].self, from: Data(#"[{"kind":"wind","compact":true}]"#.utf8))
        XCTAssertEqual(cards.map(\.kind), [.wind])
        XCTAssertTrue(cards[0].compact)
        XCTAssertTrue(cards[0].showGusts)
    }

    func testReadings() {
        XCTAssertEqual(Readings.dewPoint(temperature: 20, humidity: 50), 9.3, accuracy: 0.1)
        XCTAssertEqual(Readings.feeling(actual: 9, feelsLike: 5), "It feels colder than the actual temperature.")
        XCTAssertEqual(Readings.pressureChange(0.5), "Steady")
        XCTAssertEqual(Readings.pressureChange(-2), "Falling")
    }

    func testDayPartsAndRainTotals() {
        // t0 is a full hour; in this time zone it is 14:00 on 22 December.
        let forecast = Forecast(fetchedAt: t0, timeZoneID: "Europe/Berlin",
                                current: .init(temperature: 1, feelsLike: 1, humidity: 80, code: 3, isDay: true,
                                               windSpeed: 10, windDirection: 180, windGusts: 20),
                                hours: (-1..<30).map { hour($0, rain: 0.5) }, days: [], airQualityIndex: nil)
        let parts = forecast.dayParts(from: t0)
        XCTAssertEqual(parts.map(\.name), ["Afternoon", "Evening", "Overnight"])
        XCTAssertEqual(parts.map(\.hours.count), [4, 6, 6])
        XCTAssertEqual(forecast.rainLastHour(from: t0), 0.5)
        XCTAssertEqual(forecast.rainNextDay(from: t0), 12, accuracy: 0.001)
    }

    func testAirAndPollen() throws {
        let air = try OpenMeteo.decodeAir(Data(#"{"current":{"european_aqi":33.6,"alder_pollen":0.4,"birch_pollen":20,"olive_pollen":null,"grass_pollen":null,"mugwort_pollen":null,"ragweed_pollen":null}}"#.utf8))
        XCTAssertEqual(air.index, 34)
        XCTAssertEqual(air.pollen, Pollen(tree: 20, grass: nil, weed: nil))
        XCTAssertEqual(PollenLevel(grains: 0, kind: .grass), .minimal)
        XCTAssertEqual(PollenLevel(grains: 20, kind: .tree), .medium)
        XCTAssertEqual(PollenLevel(grains: 900, kind: .weed), .veryHigh)
    }

    @MainActor
    func testNewCardsAreAddedToASavedArrangement() {
        let old = [CardKind.temperature, .hourly, .wind].map { CardSettings($0) }
        XCTAssertEqual(CardStore.upgraded(old, from: 0).map(\.kind), [.alerts, .temperature, .daily, .wind])
        XCTAssertEqual(CardStore.upgraded(old, from: 3), old)
        XCTAssertEqual(CardStore.upgraded(old, from: 2).map(\.kind), [.temperature, .wind],
                       "The hours are at the top now")
        var changed = old
        changed[1].hourCount = 48
        XCTAssertEqual(CardStore.upgraded(changed, from: 2), changed, "A card that was set up stays")
        XCTAssertEqual(CardSettings(.hourly).style, .horizontalStack)
    }

    /// Known moments: the solar eclipse of 8 April 2024 and the lunar eclipse of 14 March 2025.
    func testSunAndMoon() {
        let formatter = ISO8601DateFormatter()
        func date(_ text: String) -> Date { formatter.date(from: text)! }
        let new = Sky.nextPhase(0, after: date("2024-04-01T00:00:00Z"))
        XCTAssertEqual(new.timeIntervalSince(date("2024-04-08T18:21:00Z")), 0, accuracy: 2 * 3600)
        let full = Sky.nextPhase(180, after: date("2025-03-01T00:00:00Z"))
        XCTAssertEqual(full.timeIntervalSince(date("2025-03-14T06:55:00Z")), 0, accuracy: 2 * 3600)
        XCTAssertGreaterThan(Sky.illumination(full), 0.99)

        // Berlin at midsummer: up about 04:43 and down about 21:33 local time.
        let day = Sky.sunDay(from: date("2024-06-19T22:00:00Z"), lat: 52.52, lon: 13.41)
        XCTAssertEqual(day.sunrise!.timeIntervalSince(date("2024-06-20T02:43:00Z")), 0, accuracy: 240)
        XCTAssertEqual(day.sunset!.timeIntervalSince(date("2024-06-20T19:33:00Z")), 0, accuracy: 240)
        XCTAssertLessThan(day.morningBlue!.end, day.morningGolden!.end)
        XCTAssertEqual(day.noon!.timeIntervalSince(date("2024-06-20T11:08:00Z")), 0, accuracy: 120)

        // Each phase comes next, never earlier, from any starting point.
        for start in stride(from: 0.0, to: 60, by: 1.7) {
            let from = date("2026-01-01T00:00:00Z").addingTimeInterval(start * 86400)
            for target in [0.0, 90, 180, 270] {
                let next = Sky.nextPhase(target, after: from)
                XCTAssertGreaterThan(next.timeIntervalSince(from), -60)
                XCTAssertLessThan(next.timeIntervalSince(from), 30.5 * 86400)
                XCTAssertEqual(cos((Sky.phaseAngle(next) - target) * .pi / 180), 1, accuracy: 1e-6)
            }
        }
    }

    func testTideTurns() {
        let tides = Tides(levels: (0..<30).map {
            .init(date: t0.addingTimeInterval(Double($0) * 3600), height: sin(Double($0) / 12 * 2 * .pi))
        })
        XCTAssertEqual(tides.turns.map(\.isHigh), [true, false, true, false, true])
        XCTAssertEqual(tides.turns[0].date.timeIntervalSince(t0), 3 * 3600, accuracy: 60)
        XCTAssertEqual(tides.turns[0].height, 1, accuracy: 0.01)
        XCTAssertEqual(tides.now(t0.addingTimeInterval(1800))?.rising, true)
    }

    func testClimateAverages() {
        let dates = (1...12).flatMap { m in [String(format: "2024-%02d-01", m), String(format: "2025-%02d-01", m)] }
        let highs: [Double?] = (0..<24).map { $0 % 2 == 0 ? 10 : 14 }
        let climate = Climate(dates: dates, highs: highs, lows: highs, rain: Array(repeating: 2, count: 24),
                              firstYear: 2024, lastYear: 2025)
        XCTAssertEqual(climate?.months[0].high, 12)
        XCTAssertEqual(climate?.months[0].rain ?? 0, 62, accuracy: 0.001)
        XCTAssertNil(Climate(dates: ["2024-01-01"], highs: [1], lows: [0], rain: [0], firstYear: 2024, lastYear: 2024))
    }

    func testActivityScores() {
        var mild = hour(0)
        mild.feelsLike = 15
        mild.windSpeed = 10
        var wet = mild
        wet.precipitation = 3
        wet.probability = 90
        let walk = ActivityChoice(activity: .walking)
        // t0 is early afternoon in Germany, so the sun is up.
        func score(_ hour: Forecast.Hour) -> Double {
            ActivityRules.score(walk, hour: hour, localHour: 14, airQuality: nil, lat: 52.5, lon: 13.4)
        }
        XCTAssertEqual(score(mild), 1)
        XCTAssertLessThan(score(wet), 0.45)
        XCTAssertEqual(ActivityRules.best([0.2, 0.9, 0.9, 0.3, 0.9]), 1...2)
        XCTAssertNil(ActivityRules.best([0.1, 0.2]))
    }

    /// The corners Bright Sky publishes for its radar grid.
    func testRadarProjection() {
        let corner = RadarGrid.cell(latitude: 55.86208711, longitude: 1.463301510)
        XCTAssertEqual(corner.x, -0.5, accuracy: 0.01)
        XCTAssertEqual(corner.y, -0.5, accuracy: 0.01)
        let opposite = RadarGrid.cell(latitude: 45.68460578, longitude: 16.58086935)
        XCTAssertEqual(opposite.x, 1099.5, accuracy: 0.01)
        XCTAssertEqual(opposite.y, 1199.5, accuracy: 0.01)
    }

    func testRadarDecoding() throws {
        // Four values (0, 25, 0, 300), packed the way the service sends them.
        let json = #"{"radar":[{"timestamp":"2026-12-22T13:00:00+00:00","precipitation_5":"eJxjYJBkYGDQYQQAAPcARw=="}],"bbox":[10,20,11,21],"latlon_position":{"x":1.2,"y":0.9}}"#
        let radar = try BrightSky.decodeRadar(Data(json.utf8))
        XCTAssertEqual(radar.frames[0].values, [0, 25, 0, 300])
        XCTAssertEqual(radar.rate(radar.frames[0]), 36, accuracy: 0.001)
    }

    func testRainSentences() {
        func summary(_ rates: [Double]) -> String {
            Radar.summary(rates.enumerated().map { .init(minutes: Double($0.offset * 5), rate: $0.element) })
        }
        XCTAssertEqual(summary([0, 0, 0]), "Dry for the hour.")
        XCTAssertEqual(summary([0, 0, 1]), "Rain starting in 10 min.")
        XCTAssertEqual(summary([1, 0, 0]), "Rain stopping in 5 min.")
        XCTAssertEqual(summary([1, 1]), "Rain for the whole hour.")
        XCTAssertEqual(Radar.summary([.init(minutes: 0, rate: 1)], kind: "Snow"), "Snow for the whole hour.")
    }

    /// Talks to the real services, so a changed format is noticed. Only in the test job.
    func testLiveServices() async throws {
        try XCTSkipUnless(ProcessInfo.processInfo.environment["LIVE"] == "1", "LIVE is not set")
        let berlin = try await OpenMeteo.search("Berlin").first
        let place = try XCTUnwrap(berlin)
        XCTAssertEqual(place.latitude, 52.5, accuracy: 0.2)
        let forecast = try await OpenMeteo.forecast(for: place)
        XCTAssertEqual(forecast.upcomingDays().count, 10)
        let live = try XCTUnwrap(forecast.hour())
        XCTAssertNotNil(live.feelsLike)
        XCTAssertNotNil(live.pressure)
        XCTAssertNotNil(live.visibility)
        XCTAssertNotNil(forecast.current.uv)
        XCTAssertNotNil(forecast.rainLastHour())
        XCTAssertGreaterThan(forecast.upcomingHours().count, 20)
        XCTAssertEqual(forecast.timeZoneID, "Europe/Berlin")
        for source in WeatherSource.allCases where source != .automatic && source != .apple {  // WeatherKit needs a signed app.
            let data: SourceData
            if let model = source.openMeteoModel {
                data = try await OpenMeteo.data(model: model, for: place)
            } else {
                data = try await BrightSky.data(for: place, timeZone: forecast.timeZone)
            }
            XCTAssertNotNil(data.current.temperature, source.name)
            XCTAssertNotNil(forecast.upcomingHours().first.flatMap { data.hours[$0.start]?.temperature }, source.name)
            XCTAssertNotNil(data.days[forecast.upcomingDays()[1].date]?.high, source.name)
        }
        let inland = try await OpenMeteo.tides(for: place)
        XCTAssertNil(inland, "Berlin is not on the coast")
        let cuxhaven = Place(name: "Cuxhaven", detail: "", latitude: 53.87, longitude: 8.70)
        let coast = try await OpenMeteo.tides(for: cuxhaven)
        XCTAssertGreaterThan(coast?.turns.count ?? 0, 6)
        let history = try await OpenMeteo.history(for: place)
        XCTAssertEqual(history.count, 31)
        let climate = try await OpenMeteo.climate(for: place, firstYear: 2016, lastYear: 2025)
        XCTAssertGreaterThan(climate.months[6].high, climate.months[0].high + 10)
        let radar = try await BrightSky.radar(for: place)
        XCTAssertGreaterThan(radar?.nextHour().count ?? 0, 8)
        XCTAssertEqual(radar?.width, 201)
        let certainty = try await DayCertainty.load(for: place)
        XCTAssertGreaterThanOrEqual(certainty.count, 6)
        let pollen = try await PollenForecast.load(for: place)
        XCTAssertGreaterThanOrEqual(pollen?.rows.count ?? 0, 6)
        // Every area in the list has to exist in DWD's file.
        for (lat, lon) in [(54.9, 8.4), (54.09, 12.13), (53.08, 8.8), (52.37, 9.73), (51.23, 6.78), (52.02, 8.53), (50.87, 8.02),
                           (52.13, 11.63), (51.83, 10.79), (50.98, 11.03), (50.61, 10.69), (51.34, 12.37), (50.83, 12.92),
                           (51.31, 9.49), (50.11, 8.68), (49.99, 8.27), (50.56, 7.9), (49.24, 6.99), (47.99, 7.85),
                           (48.78, 9.18), (48.06, 8.46), (48.14, 11.58), (48.57, 13.43), (49.45, 11.08), (49.79, 9.94)] {
            let there = try await PollenForecast.load(for: Place(name: "", detail: "", latitude: lat, longitude: lon))
            XCTAssertNotNil(there, "\(lat), \(lon)")
        }
        let outside = try await BrightSky.radar(for: Place(name: "London", detail: "", latitude: 51.5, longitude: -0.12))
        XCTAssertNil(outside)
        let air = try await OpenMeteo.air(for: place)
        XCTAssertNotNil(air.index)
        guard case .loaded = try await BrightSky.warnings(for: place) else { return XCTFail("No answer for Berlin") }
        let london = Place(name: "London", detail: "", latitude: 51.5, longitude: -0.12)
        let abroad = try await BrightSky.warnings(for: london)
        XCTAssertEqual(abroad, .outsideGermany)
    }
}
