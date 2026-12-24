// Apart from the other tests: WeatherKit has a `Forecast` of its own, which would clash with the app's.
import WeatherKit
import XCTest
@testable import Weathervane

final class AppleWeatherTests: XCTestCase {
    func testAppleWindyShowsTheSky() {
        XCTAssertEqual(AppleWeather.code(.windy, cloudCover: 0), 0)
        XCTAssertEqual(AppleWeather.code(.breezy, cloudCover: 0.5), 2)
        XCTAssertEqual(AppleWeather.code(.windy, cloudCover: 1), 3)
        XCTAssertNil(AppleWeather.code(.windy))
    }
}
