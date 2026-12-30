import AppIntents
import WidgetKit

// What can be chosen with "Edit Widget" on the home screen. "As in the app" follows the page "Widgets" in the app.

enum GroundChoice: String, AppEnum {
    case app, black, graphite, navy, light
    static let typeDisplayRepresentation: TypeDisplayRepresentation = "Background"
    static let caseDisplayRepresentations: [GroundChoice: DisplayRepresentation] = [.app: "As in the app", .black: "Black", .graphite: "Graphite", .navy: "Navy blue", .light: "White"]
    var value: String? { self == .app ? nil : rawValue }
}
enum ColorsChoice: String, AppEnum {
    case app, green, blue, grey
    static let typeDisplayRepresentation: TypeDisplayRepresentation = "Colours"
    static let caseDisplayRepresentations: [ColorsChoice: DisplayRepresentation] = [.app: "As in the app", .green: "Green and red", .blue: "Blue and orange", .grey: "Black and white"]
    var value: String? { self == .app ? nil : rawValue }
}
enum OrderChoice: String, AppEnum {
    case app, mine, moves, best
    static let typeDisplayRepresentation: TypeDisplayRepresentation = "Order"
    static let caseDisplayRepresentations: [OrderChoice: DisplayRepresentation] = [.app: "As in the app", .mine: "My order", .moves: "Biggest move first", .best: "Best first"]
    var value: String? { self == .app ? nil : rawValue }
}

/// A watchlist, or one section of it.
struct ListChoice: AppEntity {
    static let typeDisplayRepresentation: TypeDisplayRepresentation = "List"
    static let defaultQuery = ListQuery()
    var id: String                                   // the name of the list, a line break, the section
    var displayRepresentation: DisplayRepresentation {
        let p = parts
        if p.name.isEmpty { return DisplayRepresentation(title: "The list that is open in the app") }
        return p.sec.isEmpty ? DisplayRepresentation(title: "\(p.name)") : DisplayRepresentation(title: "\(p.sec)", subtitle: "\(p.name)")
    }
    var parts: (name: String, sec: String) { let a = id.components(separatedBy: "\n"); return (a[0], a.count > 1 ? a[1] : "") }
    var query: String { let p = parts; return p.name.isEmpty ? "" : "&list=" + p.name.webSafe + (p.sec.isEmpty ? "" : "&sec=" + p.sec.webSafe) }
}
struct ListQuery: EntityQuery {
    func entities(for ids: [String]) async throws -> [ListChoice] { ids.map { ListChoice(id: $0) } }
    func suggestedEntities() async throws -> [ListChoice] {
        let f = await WidgetPi.ask("what=lists", within: 5).feed
        return [ListChoice(id: "\n")] + (f?.lists ?? []).flatMap { l in [ListChoice(id: l.name)] + l.secs.map { ListChoice(id: l.name + "\n" + $0) } }
    }
}

struct CoinChoice: AppEntity {
    static let typeDisplayRepresentation: TypeDisplayRepresentation = "Coin"
    static let defaultQuery = CoinQuery()
    var id: String                                   // market, a line break, short name, a line break, long name
    init(id: String) { self.id = id }
    init(_ key: String, _ short: String, _ long: String) { id = [key, short, long].joined(separator: "\n") }
    var parts: [String] { let a = id.components(separatedBy: "\n"); return a.count == 3 ? a : [a[0], a[0], ""] }
    var key: String { parts[0] }
    var displayRepresentation: DisplayRepresentation { let p = parts; return DisplayRepresentation(title: "\(p[1])", subtitle: "\(p[2])") }
    static let bitcoin = CoinChoice("binance:spot:BTCUSDT", "BTC", "Bitcoin")
}
struct CoinQuery: EntityStringQuery {
    func entities(for ids: [String]) async throws -> [CoinChoice] { ids.map { CoinChoice(id: $0) } }
    func suggestedEntities() async throws -> [CoinChoice] {
        let c = await WidgetPi.ask("what=lists", within: 5).feed?.coins ?? []
        return c.isEmpty ? [.bitcoin] : c.map { CoinChoice($0.k, $0.s, $0.n) }
    }
    func entities(matching text: String) async throws -> [CoinChoice] {
        let found = await WidgetPi.search(text)
        return found.prefix(30).map { x in CoinChoice([x.ex, x.market ?? "", x.sym].joined(separator: ":"), x.label, [x.name ?? "", x.venue ?? ""].filter { !$0.isEmpty }.joined(separator: ", ")) }
    }
}

struct ListIntent: WidgetConfigurationIntent {
    static let title: LocalizedStringResource = "Watchlist"
    static let description = IntentDescription("Which list, in which order and in which colours.")
    @Parameter(title: "List") var list: ListChoice?
    @Parameter(title: "Order", default: .app) var order: OrderChoice
    @Parameter(title: "Background", default: .app) var ground: GroundChoice
    @Parameter(title: "Colours", default: .app) var colors: ColorsChoice
}
struct CoinIntent: WidgetConfigurationIntent {
    static let title: LocalizedStringResource = "One coin"
    static let description = IntentDescription("Which coin, and in which colours.")
    @Parameter(title: "Coin") var coin: CoinChoice?
    @Parameter(title: "Background", default: .app) var ground: GroundChoice
    @Parameter(title: "Colours", default: .app) var colors: ColorsChoice
}
struct PlainIntent: WidgetConfigurationIntent {
    static let title: LocalizedStringResource = "Colours"
    static let description = IntentDescription("The colours of this widget.")
    @Parameter(title: "Background", default: .app) var ground: GroundChoice
    @Parameter(title: "Colours", default: .app) var colors: ColorsChoice
}

// MARK: the small arrows

struct TurnPage: AppIntent {
    static let title: LocalizedStringResource = "Turn the page"
    static let isDiscoverable = false
    @Parameter(title: "Place") var slot: String
    @Parameter(title: "Page") var page: Int
    init() {}
    init(_ slot: String, _ page: Int) { self.slot = slot; self.page = page }
    func perform() async throws -> some IntentResult { let u = UserDefaults.standard; u.set(page, forKey: "page." + slot); u.set(Date().timeIntervalSince1970, forKey: "turned"); return .result() }
}
struct AskAgain: AppIntent {
    static let title: LocalizedStringResource = "Refresh"
    static let isDiscoverable = false
    init() {}
    func perform() async throws -> some IntentResult { UserDefaults.standard.set(Date().timeIntervalSince1970, forKey: "again"); return .result() }
}
