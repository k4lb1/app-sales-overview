import Foundation

/// The App Group that the app and its widgets share: the reports on disk and the apps.
public enum AppGroup {
    public static let id = Bundle.main.object(forInfoDictionaryKey: "AppGroup") as? String ?? ""

    public static var folder: URL {
        FileManager.default.containerURL(forSecurityApplicationGroupIdentifier: id) ?? .applicationSupportDirectory
    }
}

/// Daily reports on disk, one file per day, in the App Group so the widgets read them too.
/// A day Apple has reported doesn't change any more, so it's fetched once; after that only new days are asked for.
public enum ReportCache {
    private static var folder: URL {
        let url = AppGroup.folder.appending(path: "reports")
        try? FileManager.default.createDirectory(at: url, withIntermediateDirectories: true)
        return url
    }

    /// A day saved before the app read the version column is fetched again, for the release marks in the charts.
    public static func load(_ day: String) -> [SalesRow]? {
        guard let data = try? Data(contentsOf: folder.appending(path: "\(day).json")),
              let rows = try? JSONDecoder().decode([SalesRow].self, from: data),
              rows.isEmpty || rows.contains(where: { $0.version != nil }) else { return nil }
        return rows
    }

    public static func save(_ rows: [SalesRow], for day: String) {
        guard let data = try? JSONEncoder().encode(rows) else { return }
        try? data.write(to: folder.appending(path: "\(day).json"), options: .atomic)
    }

    /// The apps as last fetched, for the widgets when Apple can't be reached.
    public static func loadApps() -> [StoreApp] {
        guard let data = try? Data(contentsOf: folder.appending(path: "apps.json")) else { return [] }
        return (try? JSONDecoder().decode([StoreApp].self, from: data)) ?? []
    }

    public static func saveApps(_ apps: [StoreApp]) {
        guard let data = try? JSONEncoder().encode(apps) else { return }
        try? data.write(to: folder.appending(path: "apps.json"), options: .atomic)
    }

    /// When the key changes, the old account's reports go.
    public static func clear() {
        for kind in ["reports", "analytics", "months", "payouts", "subscriptions"] {
            try? FileManager.default.removeItem(at: AppGroup.folder.appending(path: kind))
        }
    }

    /// Apple sometimes answers "no sales" before a day's report is ready, so an empty day is asked for again
    /// until it's three days old.
    static func isSettled(_ rows: [SalesRow], day: String, now: Date = .now) -> Bool {
        !rows.isEmpty || day < ReportDay.string(now.addingTimeInterval(-3 * 86_400))
    }

    /// The given days from disk, the missing ones from Apple, six at a time. Days Apple hasn't
    /// reported yet are left out, and so are young days Apple calls empty (see `isSettled`).
    public static func days(_ wanted: [String], client: Client, vendor: String) async throws -> [String: [SalesRow]] {
        var result: [String: [SalesRow]] = [:]
        var missing: [String] = []
        for day in wanted {
            if let rows = load(day), isSettled(rows, day: day) { result[day] = rows } else { missing.append(day) }
        }
        try await withThrowingTaskGroup(of: (String, [SalesRow]?).self) { group in
            var queue = missing[...]
            for day in queue.prefix(6) { group.addTask { try await fetch(day, client: client, vendor: vendor) } }
            queue = queue.dropFirst(6)
            while let (day, rows) = try await group.next() {
                // A young empty day may only mean Apple isn't done yet. It counts once lines arrive or it's
                // three days old; until then the overview, the widgets and the notification would show 0 downloads.
                if let rows, isSettled(rows, day: day) {
                    result[day] = rows
                    save(rows, for: day)
                }
                if let day = queue.popFirst() { group.addTask { try await fetch(day, client: client, vendor: vendor) } }
            }
        }
        return result
    }

    private static func fetch(_ day: String, client: Client, vendor: String) async throws -> (String, [SalesRow]?) {
        do { return (day, try await client.salesReport(vendor: vendor, day: day)) }
        catch SalesReportError.notYet { return (day, nil) }
    }
}

/// The analytics report instances on disk, one file per instance. Apple completes a day within three days,
/// so younger instances are fetched again until they're settled.
public enum AnalyticsCache {
    private static var folder: URL {
        let url = AppGroup.folder.appending(path: "analytics")
        try? FileManager.default.createDirectory(at: url, withIntermediateDirectories: true)
        return url
    }

    public static func load(_ instance: String) -> [DiscoveryRow]? {
        guard let data = try? Data(contentsOf: folder.appending(path: "\(instance).json")) else { return nil }
        return try? JSONDecoder().decode([DiscoveryRow].self, from: data)
    }

    public static func save(_ rows: [DiscoveryRow], for instance: String) {
        guard let data = try? JSONEncoder().encode(rows) else { return }
        try? data.write(to: folder.appending(path: "\(instance).json"), options: .atomic)
    }

    /// Crashes and sessions of the last `days` days for these apps, one line per day and app; instances that are
    /// settled come from the cache. Empty while Apple has too few users who share analytics for an app.
    public static func usage(apps: [StoreApp], days: Int, client: Client) async throws -> [UsageRow] {
        let settled = ReportDay.string(.now.addingTimeInterval(-4 * 86_400))
        let oldest = ReportDay.string(.now.addingTimeInterval(-Double(days + 4) * 86_400))
        var sums: [String: UsageRow] = [:]
        for app in apps {
            let request = try await client.ensureAnalyticsRequest(appID: app.id)
            for name in [Client.crashReport, Client.sessionReport] {
                for instance in try await client.reportInstances(requestID: request, name: name) where instance.day >= oldest {
                    let file = folder.appending(path: "usage-\(instance.id).json")
                    var rows = (try? Data(contentsOf: file)).flatMap { try? JSONDecoder().decode([UsageRow].self, from: $0) }
                    if rows == nil || instance.day >= settled {
                        rows = try await client.usageRows(instanceID: instance.id)
                        try? JSONEncoder().encode(rows).write(to: file, options: .atomic)
                    }
                    for row in rows ?? [] {
                        let key = row.date + "|" + row.appID
                        var sum = sums[key] ?? UsageRow(date: row.date, appID: row.appID, crashes: 0, sessions: 0)
                        sum.crashes += row.crashes
                        sum.sessions += row.sessions
                        sums[key] = sum
                    }
                }
            }
        }
        return sums.values.sorted { ($0.date, $0.appID) < ($1.date, $1.appID) }
    }

    /// The discovery lines of the last `days` days for these apps: asks Apple for the report where needed,
    /// and downloads only instances that are new or not settled yet.
    public static func discovery(apps: [StoreApp], days: Int, client: Client) async throws -> [DiscoveryRow] {
        let settled = ReportDay.string(.now.addingTimeInterval(-4 * 86_400))
        let oldest = ReportDay.string(.now.addingTimeInterval(-Double(days + 4) * 86_400))
        var rows: [DiscoveryRow] = []
        for app in apps {
            let request = try await client.ensureAnalyticsRequest(appID: app.id)
            for instance in try await client.reportInstances(requestID: request, name: Client.discoveryReport) where instance.day >= oldest {
                if instance.day < settled, let cached = load(instance.id) {
                    rows += cached
                } else {
                    let fresh = try await client.discoveryRows(instanceID: instance.id)
                    save(fresh, for: instance.id)
                    rows += fresh
                }
            }
        }
        return rows
    }
}

/// Monthly sales and financial reports on disk, one file per month. A month that's reported doesn't change.
public enum MonthCache {
    private static func folder(_ kind: String) -> URL {
        let url = AppGroup.folder.appending(path: kind)
        try? FileManager.default.createDirectory(at: url, withIntermediateDirectories: true)
        return url
    }

    public static func load<Row: Decodable>(_ kind: String, _ month: String) -> [Row]? {
        guard let data = try? Data(contentsOf: folder(kind).appending(path: "\(month).json")) else { return nil }
        return try? JSONDecoder().decode([Row].self, from: data)
    }

    public static func save<Row: Encodable>(_ rows: [Row], _ kind: String, _ month: String) {
        guard let data = try? JSONEncoder().encode(rows) else { return }
        try? data.write(to: folder(kind).appending(path: "\(month).json"), options: .atomic)
    }

    /// The months from disk, the rest from Apple. A financial month can come out empty before Apple has published it,
    /// so an empty month is only kept once it's two months past.
    public static func months<Row: Codable & Sendable>(_ kind: String, _ wanted: [String],
                                                fetch: @escaping @Sendable (String) async throws -> [Row]) async -> [String: [Row]] {
        let settled = ReportDay.recentMonths(2).last ?? ""
        var result: [String: [Row]] = [:]
        for month in wanted {
            if let rows: [Row] = load(kind, month) {
                result[month] = rows
            } else if let rows = try? await fetch(month) {
                result[month] = rows
                if !rows.isEmpty || month < settled { save(rows, kind, month) }
            }
        }
        return result
    }
}

/// One day of subscriptions: who was subscribed at its end, and what subscribers did during it.
public struct SubscriptionDay: Codable, Hashable, Sendable {
    public var rows: [SubscriptionRow]
    public var events: [SubscriptionEvent]

    public init(rows: [SubscriptionRow], events: [SubscriptionEvent]) {
        self.rows = rows
        self.events = events
    }
}

/// The subscription reports per day on disk, like the sales: a day Apple has reported is fetched once.
public enum SubscriptionCache {
    private static var folder: URL {
        let url = AppGroup.folder.appending(path: "subscriptions")
        try? FileManager.default.createDirectory(at: url, withIntermediateDirectories: true)
        return url
    }

    /// The given days from disk, the missing ones from Apple, six at a time; days not reported yet are left out.
    public static func days(_ wanted: [String], client: Client, vendor: String) async throws -> [String: SubscriptionDay] {
        var result: [String: SubscriptionDay] = [:]
        var missing: [String] = []
        for day in wanted {
            if let data = try? Data(contentsOf: folder.appending(path: "\(day).json")),
               let stored = try? JSONDecoder().decode(SubscriptionDay.self, from: data) {
                result[day] = stored
            } else {
                missing.append(day)
            }
        }
        try await withThrowingTaskGroup(of: (String, SubscriptionDay?).self) { group in
            var queue = missing[...]
            for day in queue.prefix(6) { group.addTask { try await fetch(day, client: client, vendor: vendor) } }
            queue = queue.dropFirst(6)
            while let (day, stored) = try await group.next() {
                if let stored {
                    result[day] = stored
                    if let data = try? JSONEncoder().encode(stored) {
                        try? data.write(to: folder.appending(path: "\(day).json"), options: .atomic)
                    }
                }
                if let day = queue.popFirst() { group.addTask { try await fetch(day, client: client, vendor: vendor) } }
            }
        }
        return result
    }

    private static func fetch(_ day: String, client: Client, vendor: String) async throws -> (String, SubscriptionDay?) {
        do {
            async let rows = client.subscriptionReport(vendor: vendor, day: day)
            async let events = client.subscriptionEvents(vendor: vendor, day: day)
            return (day, SubscriptionDay(rows: try await rows, events: try await events))
        } catch SalesReportError.notYet {
            return (day, nil)
        }
    }
}
