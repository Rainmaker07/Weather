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
        /// A server that was replaced and hasn't yet been told to forget this phone.
        struct Old: Codable, Equatable {
            var server: String
            var key: String
        }

        var rain = false
        var warnings = false
        var level = 1
        var server = ""
        var key = ""
        /// The saved place to watch. Nil follows the phone.
        var place: Place?
        var stale: [Old]?

        var isOn: Bool { rain || warnings }
        var serverURL: URL? { Self.url(server) }

        static func url(_ server: String) -> URL? {
            let text = server.trimmingCharacters(in: .whitespaces)
            guard text.hasPrefix("https://"), let url = URL(string: text), url.host != nil else { return nil }
            return url
        }
    }

    /// `ready`: the server answers, with nothing to watch yet.
    enum ServerState: Equatable { case none, connecting, connected, ready, failed(String) }

    /// What the app knows about places.
    struct Watchable: Equatable {
        var here: Place?
        var places: [Place] = []
        var shown: Place?
    }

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
    private var watched: Watchable?
    private var pushError: String?
    private var token: String? = UserDefaults.standard.string(forKey: Notifier.tokenKey)

    var known: Watchable {
        watched ?? Snapshot.load().map { Watchable(here: $0.here, places: $0.places, shown: $0.place) } ?? Watchable()
    }

    /// The place notifications are about. Looking at another one doesn't change it.
    var target: Place? {
        let known = known
        if let chosen = settings.place, known.places.contains(where: { $0.isSameSpot(as: chosen) }) { return chosen }
        return known.here ?? known.places.first ?? known.shown
    }

    func start() {
        UNUserNotificationCenter.current().delegate = self
    }

    func watch(_ places: Watchable) async {
        let before = target
        watched = places
        if target != before { await register() }
    }

    /// Asks for permission and tells the server, after a change in the settings.
    func apply() async {
        if settings.isOn {
            let allowed = (try? await UNUserNotificationCenter.current().requestAuthorization(options: [.alert, .sound])) ?? false
            isDenied = !allowed
            schedule()
        }
        // An address for push needs no permission, and lets "Connect" be tried out first.
        if settings.serverURL != nil { UIApplication.shared.registerForRemoteNotifications() }
        await register()
    }

    func connect(server: String, key: String) async {
        var new = settings
        var stale = new.stale ?? []
        if new.serverURL != nil, new.serverURL != Settings.url(server) { stale.append(.init(server: new.server, key: new.key)) }
        stale.removeAll { Settings.url($0.server) == Settings.url(server) }
        new.stale = stale.isEmpty ? nil : stale
        new.server = server
        new.key = key
        settings = new
        await apply()
    }

    func received(token data: Data) async {
        token = data.map { String(format: "%02x", $0) }.joined()
        pushError = nil
        UserDefaults.standard.set(token, forKey: Self.tokenKey)
        await register()
    }

    func failedToRegister(_ error: Error) {
        pushError = "iOS gave no address for push: \(error.localizedDescription)"
        server = .failed(pushError ?? "")
    }

    /// Sends the server what to watch. With everything off, it is told to forget the phone.
    /// True when the server took it.
    @discardableResult
    func register() async -> Bool {
        await forgetOld()
        guard !settings.server.trimmingCharacters(in: .whitespaces).isEmpty else { server = .none; return false }
        guard let base = settings.serverURL else {
            server = .failed("The address has to start with https://")
            return false
        }
        guard let token else {
            server = pushError.map { .failed($0) } ?? .connecting
            return false
        }
        var body: [String: Any] = ["token": token]
        if settings.isOn {
            guard let place = target else { server = .failed("Open the Today screen first."); return false }
            body.merge(["place": place.name, "lat": place.queryLatitude, "lon": place.queryLongitude,
                        "rain": settings.rain, "warnings": settings.warnings, "level": settings.level]) { a, _ in a }
        }
        server = .connecting
        let status = await Self.post(base.appending(path: settings.isOn ? "register" : "unregister"), key: settings.key, body: body)
        switch status {
        case 200: server = settings.isOn ? .connected : .ready
        case 401: server = .failed("The server didn’t accept the key.")
        case 0: server = .failed("Couldn’t reach the server.")
        default: server = .failed("The server answered \(status).")
        }
        return status == 200
    }

    private func forgetOld() async {
        guard let token, let stale = settings.stale else { return }
        for old in stale {
            guard let url = Settings.url(old.server) else { continue }
            let status = await Self.post(url.appending(path: "unregister"), key: old.key, body: ["token": token])
            // Anything but silence means trying again would change nothing.
            if status != 0 { settings.stale?.removeAll { $0 == old } }
        }
        if settings.stale?.isEmpty == true { settings.stale = nil }
    }

    /// The status of the answer, or 0 for none.
    private static func post(_ url: URL, key: String, body: [String: Any]) async -> Int {
        var request = URLRequest(url: url, timeoutInterval: 8)
        request.httpMethod = "POST"
        request.setValue("Bearer \(key)", forHTTPHeaderField: "Authorization")
        request.setValue("application/json", forHTTPHeaderField: "Content-Type")
        request.httpBody = try? JSONSerialization.data(withJSONObject: body)
        let response = try? await URLSession.shared.data(for: request).1
        return (response as? HTTPURLResponse)?.statusCode ?? 0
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
        guard settings.isOn else { return }
        // A server that answers does this better, and two notifications for one shower would be one too many.
        // One that doesn't answer leaves it to the phone.
        if await register() { return }
        guard let place = target else { return }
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
