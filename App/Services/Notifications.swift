import BackgroundTasks
import Observation
import SwiftUI
import UIKit
import UserNotifications

/// Rain and warning notifications. The phone checks now and then by itself; a push server, if one is set up,
/// checks every few minutes and is far more punctual.
@MainActor
@Observable
final class Notifier: NSObject, UNUserNotificationCenterDelegate {
    struct Settings: Codable, Equatable {
        var rain = false
        var warnings = false
        var level = 1
        var server = ""
        var key = ""

        var isOn: Bool { rain || warnings }
        var serverURL: URL? {
            let text = server.trimmingCharacters(in: .whitespaces)
            guard text.hasPrefix("https://"), let url = URL(string: text), url.host != nil else { return nil }
            return url
        }
    }

    enum ServerState: Equatable { case none, connecting, connected, failed(String) }

    static let shared = Notifier()
    static let task = "com.rainmaker07.weathervane.refresh"

    private static let settingsKey = "notificationSettings", stateKey = "alerting", tokenKey = "pushToken"

    var settings: Settings = SharedStore.read(Notifier.settingsKey)
        .flatMap { try? JSONDecoder().decode(Settings.self, from: $0) } ?? Settings() {
        didSet {
            guard settings != oldValue else { return }
            if let data = try? JSONEncoder().encode(settings) { SharedStore.write(data, Self.settingsKey) }
        }
    }
    private(set) var isDenied = false
    private(set) var server = ServerState.none
    private var watched: Place?
    private var token: String? = UserDefaults.standard.string(forKey: Notifier.tokenKey)

    func start() {
        UNUserNotificationCenter.current().delegate = self
    }

    /// Asks for permission and tells the server, after a change in the settings.
    func apply() async {
        if settings.isOn {
            let allowed = (try? await UNUserNotificationCenter.current().requestAuthorization(options: [.alert, .sound])) ?? false
            isDenied = !allowed
            if allowed, settings.serverURL != nil { UIApplication.shared.registerForRemoteNotifications() }
            schedule()
        }
        await register()
    }

    func received(token data: Data) async {
        token = data.map { String(format: "%02x", $0) }.joined()
        UserDefaults.standard.set(token, forKey: Self.tokenKey)
        await register()
    }

    func failedToRegister(_ error: Error) { server = .failed("iOS gave no address for push: \(error.localizedDescription)") }

    /// Sends the server what to watch. With everything off, it is told to forget the phone.
    func register(_ shown: Place? = nil) async {
        if let shown { watched = shown }
        guard let base = settings.serverURL, let token else { server = .none; return }
        // The place on screen is saved a moment later than it changes, so it is preferred.
        guard let place = watched ?? Snapshot.load()?.place else { return }
        server = .connecting
        var request = URLRequest(url: base.appending(path: settings.isOn ? "register" : "unregister"), timeoutInterval: 15)
        request.httpMethod = "POST"
        request.setValue("Bearer \(settings.key)", forHTTPHeaderField: "Authorization")
        request.setValue("application/json", forHTTPHeaderField: "Content-Type")
        let body: [String: Any] = [
            "token": token, "place": place.name, "lat": place.queryLatitude, "lon": place.queryLongitude,
            "rain": settings.rain, "warnings": settings.warnings, "level": settings.level,
        ]
        request.httpBody = try? JSONSerialization.data(withJSONObject: body)
        do {
            let (_, response) = try await URLSession.shared.data(for: request)
            let status = (response as? HTTPURLResponse)?.statusCode ?? 0
            server = status == 200 ? (settings.isOn ? .connected : .none)
                : .failed(status == 401 ? "The server didn’t accept the key." : "The server answered \(status).")
        } catch {
            server = .failed("Couldn’t reach the server.")
        }
    }

    /// Asks iOS to wake the app some time later. When that is, iOS decides.
    func schedule() {
        guard settings.isOn else { return }
        let request = BGAppRefreshTaskRequest(identifier: Self.task)
        request.earliestBeginDate = Date(timeIntervalSinceNow: 15 * 60)
        try? BGTaskScheduler.shared.submit(request)
    }

    /// The check made in the background.
    func check() async {
        schedule()
        // A connected server does this better, and two notifications for one shower would be one too many.
        guard settings.isOn, settings.serverURL == nil || token == nil, let place = Snapshot.load()?.place else { return }
        let wanted = Alerting.Wanted(rain: settings.rain, warnings: settings.warnings, level: settings.level)
        async let radar = Self.radar(place, if: wanted.rain)
        async let warnings = Self.warnings(place, if: wanted.warnings)
        let points = await radar?.nextHour() ?? []
        let state = await warnings
        var memory = UserDefaults.standard.data(forKey: Self.stateKey)
            .flatMap { try? JSONDecoder().decode(Alerting.self, from: $0) } ?? Alerting()
        let known = memory.warned
        let messages = memory.messages(rain: points, warnings: state?.active(at: .now) ?? [], place: place.name,
                                       wanted: wanted)
        // A failed check says nothing about which warnings are still there.
        if state == nil { memory.warned = known }
        UserDefaults.standard.set(try? JSONEncoder().encode(memory), forKey: Self.stateKey)
        for message in messages {
            let content = UNMutableNotificationContent()
            content.title = message.title
            content.body = message.body
            content.sound = .default
            try? await UNUserNotificationCenter.current()
                .add(UNNotificationRequest(identifier: UUID().uuidString, content: content, trigger: nil))
        }
    }

    private nonisolated static func radar(_ place: Place, if wanted: Bool) async -> Radar? {
        guard wanted else { return nil }
        return try? await BrightSky.radar(for: place)
    }

    private nonisolated static func warnings(_ place: Place, if wanted: Bool) async -> WarningsState? {
        guard wanted else { return nil }
        return try? await BrightSky.warnings(for: place)
    }

    nonisolated func userNotificationCenter(_ center: UNUserNotificationCenter,
                                            willPresent notification: UNNotification) async -> UNNotificationPresentationOptions {
        [.banner, .sound]
    }
}

final class AppDelegate: NSObject, UIApplicationDelegate {
    func application(_ application: UIApplication,
                     didFinishLaunchingWithOptions options: [UIApplication.LaunchOptionsKey: Any]? = nil) -> Bool {
        Notifier.shared.start()
        return true
    }

    func application(_ application: UIApplication, didRegisterForRemoteNotificationsWithDeviceToken token: Data) {
        Task { await Notifier.shared.received(token: token) }
    }

    func application(_ application: UIApplication, didFailToRegisterForRemoteNotificationsWithError error: Error) {
        Notifier.shared.failedToRegister(error)
    }
}
