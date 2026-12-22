import Foundation
import Observation

/// Where the apps stand in the App Store's top charts: the free or paid list (by the app's price) and the grossing list,
/// each in the app's category and over all categories, in this iPhone's country and the four that bring the most
/// downloads. Apple's public feeds give the first 100 places. The history is kept on the device from the first check
/// on; checked at most every four hours.
@MainActor @Observable
final class Rankings {
    /// One app in one chart on one day.
    struct Place: Codable, Hashable {
        var day: String
        var appID: String
        var chart: TopChart
        var rank: Int
    }

    private(set) var places: [Place]
    /// Days on which the charts were checked, so a missing place means "not in the first 100" rather than "not looked".
    private(set) var checkedDays: Set<String>
    private(set) var lastCheck: Date?
    /// The apps' store listings (category, price, rating), as of the last check.
    private(set) var listings: [String: StoreListing]
    private(set) var isChecking = false
    /// The demo's invented charts, shown instead while it's on.
    private var demo: (places: [Place], days: Set<String>, listings: [String: StoreListing])?

    private static let file = URL.applicationSupportDirectory.appending(path: "Rankings.json")
    /// A year of history is plenty for a phone.
    private static let keptDays = 365

    private struct Stored: Codable {
        var places: [Place]
        var checkedDays: Set<String>
        var lastCheck: Date?
        var listings: [String: StoreListing]
    }

    init() {
        let stored = (try? Data(contentsOf: Self.file)).flatMap { try? JSONDecoder().decode(Stored.self, from: $0) }
        places = stored?.places ?? []
        checkedDays = stored?.checkedDays ?? []
        lastCheck = stored?.lastCheck
        listings = stored?.listings ?? [:]
    }

    private var shownPlaces: [Place] { demo?.places ?? places }
    private var shownDays: Set<String> { demo?.days ?? checkedDays }
    var shownListings: [String: StoreListing] { demo?.listings ?? listings }

    /// This iPhone's country first, then the countries with the most downloads in the last 30 days; five at most.
    static func countries(_ figures: Figures) -> [String] {
        let own = Locale.current.region?.identifier.lowercased() ?? "us"
        let top = figures.rows(30).filter { $0.kind == .download }
            .reduce(into: [String: Int]()) { $0[$1.country.lowercased(), default: 0] += $1.units }
            .sorted { $0.value > $1.value }.map(\.key)
        var result = [own]
        for country in top + ["us", "gb", "de", "jp"] where !result.contains(country) && result.count < 5 { result.append(country) }
        return result
    }

    /// The charts an app is looked for in: its list by price and the grossing list, in its category and over all.
    private func charts(for listing: StoreListing, countries: [String]) -> [TopChart] {
        let platform: StorePlatform = listing.mac ? .mac : .iPhone
        return countries.flatMap { country in
            [listing.price > 0 ? TopChart.List.paid : .free, .grossing].flatMap { list in
                [listing.genre, nil].map { TopChart(list: list, platform: platform, country: country, genre: $0) }
            }
        }
    }

    /// After each refresh. Apple's charts move during the day, but more often than every few hours tells nothing new.
    func check(apps: [StoreApp], figures: Figures, isDemo: Bool) async {
        if isDemo {
            if demo == nil { demo = Self.demoData(apps: apps) }
            return
        }
        demo = nil
        let live = apps.filter { $0.live != nil }
        guard lastCheck.map({ Date.now.timeIntervalSince($0) > 4 * 3600 }) ?? true, !isChecking, !live.isEmpty else { return }
        isChecking = true
        defer { isChecking = false }
        let countries = Self.countries(figures)
        do {
            // The category and price are the same everywhere; the first country that sells the app answers.
            var found: [String: StoreListing] = [:]
            for country in countries where found.count < live.count {
                let missing = live.map(\.id).filter { found[$0] == nil }
                for listing in try await StoreListing.load(ids: missing, country: country) { found[listing.id] = listing }
            }
            listings = found
            let wanted = Array(Set(found.values.flatMap { charts(for: $0, countries: countries) }))
            // Four at a time, so the App Store isn't asked for everything at once.
            let results = try await withThrowingTaskGroup(of: (TopChart, [String]).self) { group in
                var queue = wanted[...], results: [TopChart: [String]] = [:]
                for chart in queue.prefix(4) { group.addTask { (chart, try await chart.load()) } }
                queue = queue.dropFirst(4)
                while let (chart, ids) = try await group.next() {
                    results[chart] = ids
                    if let chart = queue.popFirst() { group.addTask { (chart, try await chart.load()) } }
                }
                return results
            }
            let day = Self.today
            let oldest = Self.day(offset: -Self.keptDays)
            places.removeAll { $0.day == day || $0.day < oldest }
            checkedDays = checkedDays.filter { $0 >= oldest }
            for listing in found.values {
                for chart in charts(for: listing, countries: countries) {
                    if let index = results[chart]?.firstIndex(of: listing.id) {
                        places.append(Place(day: day, appID: listing.id, chart: chart, rank: index + 1))
                    }
                }
            }
            checkedDays.insert(day)
            lastCheck = .now
            save()
        } catch {
            // Tried again after the next refresh; the places from before stay.
        }
    }

    // MARK: Reading

    var latestDay: String? { shownDays.max() }

    /// An app's place in a chart on a day; nil when it wasn't in the first 100 or that day wasn't checked.
    func rank(_ appID: String, in chart: TopChart, on day: String) -> Int? {
        shownPlaces.first { $0.day == day && $0.appID == appID && $0.chart == chart }?.rank
    }

    /// The charts an app was in during the last 30 days, best place today first.
    func charts(of appID: String) -> [TopChart] {
        let since = Self.day(offset: -30)
        let latest = latestDay ?? ""
        let recent = Set(shownPlaces.filter { $0.appID == appID && $0.day >= since }.map(\.chart))
        return recent.sorted {
            (rank(appID, in: $0, on: latest) ?? 999, $0.country, $0.list.rawValue)
                < (rank(appID, in: $1, on: latest) ?? 999, $1.country, $1.list.rawValue)
        }
    }

    /// The best place an app has on the newest checked day, in any chart; nil when it's in none.
    func best(_ appID: String) -> (rank: Int, chart: TopChart)? {
        guard let latest = latestDay else { return nil }
        return shownPlaces.filter { $0.appID == appID && $0.day == latest }.min { $0.rank < $1.rank }.map { ($0.rank, $0.chart) }
    }

    /// The place on the newest day against the one a week before: positive means it climbed. Nil without both.
    func change(_ appID: String, in chart: TopChart) -> Int? {
        guard let latest = latestDay, let now = rank(appID, in: chart, on: latest),
              let before = rank(appID, in: chart, on: Self.day(offset: -7, from: latest)) else { return nil }
        return before - now
    }

    /// The place per checked day over the last 30 days, oldest first; days outside the first 100 are left out.
    func history(_ appID: String, chart: TopChart) -> [(day: Date, rank: Int)] {
        let since = Self.day(offset: -30)
        return shownPlaces.filter { $0.appID == appID && $0.chart == chart && $0.day >= since }
            .sorted { $0.day < $1.day }
            .compactMap { place in Self.date(place.day).map { ($0, place.rank) } }
    }

    // MARK: Days

    private static var today: String { day(offset: 0) }

    private static func day(offset: Int, from day: String? = nil) -> String {
        let start = day.flatMap(date) ?? .now
        return formatter.string(from: Calendar.current.date(byAdding: .day, value: offset, to: start) ?? start)
    }

    private static func date(_ day: String) -> Date? { formatter.date(from: day) }

    private static let formatter: DateFormatter = {
        let formatter = DateFormatter()
        formatter.calendar = Calendar(identifier: .gregorian)
        formatter.locale = Locale(identifier: "en_US_POSIX")
        formatter.dateFormat = "yyyy-MM-dd"
        return formatter
    }()

    private func save() {
        try? FileManager.default.createDirectory(at: Self.file.deletingLastPathComponent(), withIntermediateDirectories: true)
        let stored = Stored(places: places, checkedDays: checkedDays, lastCheck: lastCheck, listings: listings)
        try? JSONEncoder().encode(stored).write(to: Self.file, options: .atomic)
    }

    /// A month of invented places for the demo's apps: Tideline climbing in Weather, Quillnote steady in Productivity,
    /// Kiln Timer slipping out of Utilities.
    private static func demoData(apps: [StoreApp]) -> (places: [Place], days: Set<String>, listings: [String: StoreListing]) {
        let setups: [(name: String, genre: Int, genreName: String, price: Double, start: Int, step: Double, rating: Double, ratings: Int)] = [
            ("Tideline", 6001, "Weather", 2.99, 48, -1.1, 4.7, 312),
            ("Quillnote", 6007, "Productivity", 4.99, 22, 0.1, 4.5, 1_204),
            ("Kiln Timer", 6002, "Utilities", 1.99, 71, 1.2, 4.2, 58),
            ("Moss", 6013, "Health & Fitness", 0, 63, -0.4, 4.8, 2_391),
        ]
        var listings: [String: StoreListing] = [:]
        var places: [Place] = []
        var days: Set<String> = []
        for app in apps {
            guard let setup = setups.first(where: { app.name.hasPrefix($0.name) }) else { continue }
            listings[app.id] = StoreListing(id: app.id, name: app.name, mac: false, genre: setup.genre, genreName: setup.genreName,
                                            price: setup.price, currency: "USD", rating: setup.rating, ratings: setup.ratings,
                                            version: "", released: nil, icon: nil)
            for age in 0..<30 {
                let day = Self.day(offset: -age)
                days.insert(day)
                let wobble = Double((age * 7 + setup.start) % 5) - 2
                for (country, offset) in [("us", 0.0), ("de", -9.0), ("gb", 6.0)] {
                    let rank = Int(Double(setup.start) - setup.step * Double(age) + offset + wobble)
                    guard (1...100).contains(rank) else { continue }
                    let chart = TopChart(list: setup.price > 0 ? .paid : .free, platform: .iPhone, country: country, genre: setup.genre)
                    places.append(Place(day: day, appID: app.id, chart: chart, rank: rank))
                }
            }
        }
        return (places, days, listings)
    }
}

extension TopChart {
    /// "Top Free · Weather", for a list of the app's charts; the country goes below.
    func title(genreName: String?) -> String {
        let list = switch self.list {
        case .free: String(localized: "Top Free")
        case .paid: String(localized: "Top Paid")
        case .grossing: String(localized: "Top Grossing")
        }
        let category = genre == nil ? String(localized: "All categories") : genreName ?? ""
        return [list, category].filter { !$0.isEmpty }.joined(separator: " · ")
    }

    var countryName: String { Figures.countryName(country.uppercased()) }
}
