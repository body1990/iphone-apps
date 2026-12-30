import BackgroundTasks
import HealthKit
import SwiftUI
import UserNotifications
import WidgetKit

@main struct HealthApp: App {
    @UIApplicationDelegateAdaptor(AppDelegate.self) private var delegate
    @Environment(\.scenePhase) private var phase

    var body: some Scene {
        WindowGroup {
            #if DEBUG
            if let k = UserDefaults.standard.string(forKey: "board") { Gallery(names: k) } else { pages }
            #else
            pages
            #endif
        }
            .onChange(of: phase, initial: true) { _, p in
                if p == .active { Task { await delegate.pi.front() } }
                if p == .background { Background.plan(); Boards.renew() }
            }
    }
    private var pages: some View {
        ShellView(shell: delegate.shell).ignoresSafeArea().onOpenURL { u in
            // any website can call such a link, so only the places of the widgets are let in
            let p = u.path().trimmingCharacters(in: CharacterSet(charactersIn: "/"))
            if p == "widgets" || VKind.allCases.contains(where: { $0.page == p }) { delegate.shell.open("#/" + p) }
        }
    }
}

/// The widgets on the home screen get new numbers.
@MainActor enum Boards {
    static func renew() { WidgetCenter.shared.reloadAllTimelines() }
}

#if DEBUG
/// All widgets with an invented person, for the pictures of the test: "-board heart,night" and "-light YES"
private struct Gallery: View {
    let names: String
    var body: some View {
        let light = UserDefaults.standard.bool(forKey: "light"), scheme: ColorScheme = light ? .light : .dark
        VStack(spacing: 14) {
            ForEach(names.split(separator: ",").compactMap { VKind(rawValue: String($0)) }, id: \.self) { k in
                let s = size(k)
                VBoard(kind: k, got: VGot(feed: .sample(), at: Date())).frame(width: s.width, height: s.height).background { VBack(kind: k, ink: Ink(dark: !light)) }.clipShape(RoundedRectangle(cornerRadius: 28, style: .continuous))
            }
        }.frame(maxWidth: .infinity, maxHeight: .infinity).background(light ? Color(white: 0.8) : Color(white: 0.25)).environment(\.colorScheme, scheme).statusBarHidden()
    }
    private func size(_ k: VKind) -> CGSize {
        switch k { case .everything, .lab: CGSize(width: 349, height: 565); case .hologram, .clock, .factory: CGSize(width: 349, height: 365); case .dna, .battery: CGSize(width: 163, height: 163); default: CGSize(width: 349, height: 163) }
    }
}
#endif

@MainActor final class AppDelegate: NSObject, UIApplicationDelegate {
    let pi = HealthPi()
    lazy var shell: Shell = {
        let s = Shell(look: Look(
            tabs: [],                                          // the pages bring their own bar
            light: UIColor(red: 0.933, green: 0.953, blue: 0.957, alpha: 1), dark: UIColor(red: 0.024, green: 0.051, blue: 0.071, alpha: 1),
            accent: UIColor { $0.userInterfaceStyle == .dark ? UIColor(red: 0.455, green: 0.89, blue: 0.875, alpha: 1) : UIColor(red: 0.039, green: 0.451, blue: 0.478, alpha: 1) },
            policy: "default-src 'none'; script-src mh:; style-src mh: 'unsafe-inline'; img-src mh: data: blob:; font-src mh:; connect-src mh:; manifest-src mh:; base-uri 'none'; form-action 'none'", bar: false), backend: pi)
        pi.shell = s
        return s
    }()

    func application(_ a: UIApplication, didFinishLaunchingWithOptions o: [UIApplication.LaunchOptionsKey: Any]? = nil) -> Bool {
        UNUserNotificationCenter.current().delegate = Notes.shared
        _ = shell                                              // a tap on a message may come before the first picture
        Pills.start(pi); Background.start(pi)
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
                let work = Task { await Pills.renew(); await pi.sync.run(light: true); task.setTaskCompleted(success: pi.sync.error == nil) }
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
    nonisolated func userNotificationCenter(_ c: UNUserNotificationCenter, willPresent n: UNNotification) async -> UNNotificationPresentationOptions { n.request.content.categoryIdentifier == Pills.kind ? [.banner, .list, .sound] : [.banner] }
    nonisolated func userNotificationCenter(_ c: UNUserNotificationCenter, didReceive r: UNNotificationResponse, withCompletionHandler done: @escaping () -> Void) {
        let q = r.notification.request.content, what = r.actionIdentifier, time = q.userInfo["time"] as? String ?? "", day = q.userInfo["day"] as? String ?? Pills.day(r.notification.date), title = q.title, body = q.body
        guard q.categoryIdentifier == Pills.kind, !time.isEmpty else { return done() }
        Task { @MainActor in await Pills.answer(what, day, time, title, body); done() }
    }
}
