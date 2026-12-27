import Foundation

enum Sources {
    /// A source that fails is left out of the result.
    static func fetch(_ sources: Set<WeatherSource>, for place: Place,
                      timeZone: TimeZone) async -> [WeatherSource: SourceData] {
        await withTaskGroup(of: (WeatherSource, SourceData?).self) { group in
            for source in sources {
                group.addTask {
                    if let model = source.openMeteoModel {
                        return (source, try? await OpenMeteo.data(model: model, for: place))
                    }
                    if source == .apple {
                        #if WIDGET
                        return (source, nil)  // Widgets have no WeatherKit permission of their own.
                        #else
                        return (source, try? await AppleWeather.data(for: place, timeZone: timeZone))
                        #endif
                    }
                    return (source, try? await BrightSky.data(for: place, timeZone: timeZone))
                }
            }
            var result: [WeatherSource: SourceData] = [:]
            for await (source, data) in group { result[source] = data }
            return result
        }
    }
}
