import BackgroundTasks
import HealthKit
import SwiftUI
import UserNotifications

@main struct HealthApp: App {
    @UIApplicationDelegateAdaptor(AppDelegate.self) private var delegate
    @Environment(\.scenePhase) private var phase

    var body: some Scene {
        WindowGroup { ShellView(shell: delegate.shell).ignoresSafeArea() }
            .onChange(of: phase, initial: true) { _, p in
                if p == .active { Task { await delegate.pi.front() } }
                if p == .background { Background.plan() }
            }
    }
}

@MainActor final class AppDelegate: NSObject, UIApplicationDelegate {
    let pi = HealthPi()
    lazy var shell: Shell = {
        let s = Shell(look: Look(
            tabs: [Tab(title: "Overview", symbol: "house.fill", hash: "#/", pages: [""]), Tab(title: "Heart", symbol: "heart.fill", hash: "#/heart", pages: ["heart"]), Tab(title: "Sleep", symbol: "moon.fill", hash: "#/sleep", pages: ["sleep"]),
                   Tab(title: "Activity", symbol: "figure.walk", hash: "#/activity", pages: ["activity"]), Tab(title: "More", symbol: "ellipsis", hash: "#/more", pages: ["more", "age", "body", "labs", "trends", "report", "sync", "me"])],
            light: UIColor(red: 0.906, green: 0.937, blue: 0.941, alpha: 1), dark: UIColor(red: 0.027, green: 0.082, blue: 0.098, alpha: 1),
            accent: UIColor { $0.userInterfaceStyle == .dark ? UIColor(red: 0.455, green: 0.89, blue: 0.875, alpha: 1) : UIColor(red: 0.039, green: 0.451, blue: 0.478, alpha: 1) },
            policy: "default-src 'none'; script-src mh:; style-src mh: 'unsafe-inline'; img-src mh: data: blob:; font-src mh:; connect-src mh:; manifest-src mh:; base-uri 'none'; form-action 'none'"), backend: pi)
        pi.shell = s
        return s
    }()

    func application(_ a: UIApplication, didFinishLaunchingWithOptions o: [UIApplication.LaunchOptionsKey: Any]? = nil) -> Bool {
        UNUserNotificationCenter.current().delegate = Notes.shared
        Background.start(pi)
        Task { await Notes.look() }
        return true
    }
}

/// New values reach the Pi without opening the app: when Health says that something is new, and now and then when iOS allows it.
@MainActor enum Background {
    private static let id = "app.myhealth.refresh"
    private static var health: Bool?
    static var word: String { UIApplication.shared.backgroundRefreshStatus != .available ? "off" : health == true ? "on" : "some" }

    static func start(_ pi: HealthPi) {
        BGTaskScheduler.shared.register(forTaskWithIdentifier: id, using: .main) { task in
            MainActor.assumeIsolated {
                plan()
                let work = Task { await pi.sync.run(light: true); task.setTaskCompleted(success: pi.sync.error == nil) }
                task.expirationHandler = { work.cancel() }
            }
        }
        guard HKHealthStore.isHealthDataAvailable() else { return }
        for t: HKSampleType in [HKCategoryType(.sleepAnalysis), HKQuantityType(.restingHeartRate), HKQuantityType(.heartRateVariabilitySDNN), HKQuantityType(.stepCount), HKQuantityType(.vo2Max), HKQuantityType(.bodyMass)] {
            pi.sync.store.execute(HKObserverQuery(sampleType: t, predicate: nil) { _, finished, error in
                guard error == nil else { return finished() }
                Task { @MainActor in
                    // in front the app syncs by itself, and one visit per half hour is enough
                    if UIApplication.shared.applicationState == .background, pi.sync.last.map({ Date().timeIntervalSince($0) > 1800 }) ?? false { await pi.sync.run(light: true) }
                    finished()
                }
            })
            pi.sync.store.enableBackgroundDelivery(for: t, frequency: .hourly) { ok, _ in
                Task { @MainActor in if health != false || ok { health = ok }; pi.shell?.push() }
            }
        }
    }

    static func plan() {
        let r = BGAppRefreshTaskRequest(identifier: id); r.earliestBeginDate = Date(timeIntervalSinceNow: 2 * 3600)
        try? BGTaskScheduler.shared.submit(r)
    }
}

/// The message in the morning, and the reminder to renew the app.
@MainActor final class Notes: NSObject, UNUserNotificationCenterDelegate {
    static let shared = Notes()
    private(set) static var on = false

    static func look() async { on = await UNUserNotificationCenter.current().notificationSettings().authorizationStatus == .authorized }
    static func allow() async -> Bool {
        #if DEBUG
        if UserDefaults.standard.bool(forKey: "seed") { return false }
        #endif
        on = (try? await UNUserNotificationCenter.current().requestAuthorization(options: [.alert, .sound])) ?? false
        if on { await Renewal.plan("My Health") }
        return on
    }
    static func show(_ text: String) async {
        let c = UNMutableNotificationContent(); c.title = "My Health"; c.body = text
        try? await UNUserNotificationCenter.current().add(UNNotificationRequest(identifier: "sync", content: c, trigger: nil))
    }
    nonisolated func userNotificationCenter(_ c: UNUserNotificationCenter, willPresent n: UNNotification) async -> UNNotificationPresentationOptions { [.banner] }
}
