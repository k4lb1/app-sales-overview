import Foundation
import Observation
import WidgetKit

@MainActor @Observable
public final class Dashboard {
    /// The longest period is 90 days, compared with the 90 before.
    public static let maxDays = 180

    public private(set) var account: Account?
    public private(set) var figures = Figures()
    public private(set) var isLoading = false
    public private(set) var error: String?
    public private(set) var icons: [String: URL] = [:]
    public private(set) var reviews: [Review] = []
    /// Why there are no analytics, when Apple refused them (a key without the Admin role).
    public private(set) var analyticsError: String?
    /// Runs after each refresh with fresh numbers, the demo's too: the iPhone app notifies from here, the Mac app
    /// checks its sensors.
    public var afterRefresh: (@MainActor (Figures, [Review]) async -> Void)?
    /// How many months of monthly summaries and financial reports are loaded: a year on the iPhone, two years and a
    /// month on the Mac, to compare with the year before.
    public var months = 12
    /// Days of subscription reports for the trend and the events; the iPhone shows only the newest day.
    public var subscriptionHistory = 0

    public init() {
        account = KeyStore.load()
        let saved = UserDefaults(suiteName: AppGroup.id)?.dictionary(forKey: "icons") as? [String: String] ?? [:]
        icons = saved.compactMapValues(URL.init(string:))
        if account != nil { figures.apps = ReportCache.loadApps() }
    }

    public var isSetUp: Bool { account != nil || isDemo }
    public private(set) var isDemo = DemoData.isOn

    public func startDemo() {
        DemoData.isOn = true
        isDemo = true
        Task { await refresh() }
    }

    public func stopDemo() {
        DemoData.isOn = false
        isDemo = false
        figures = Figures()
        reviews = []
        WidgetCenter.shared.reloadAllTimelines()
    }

    public func connect(_ account: Account) async throws {
        // Checks the key before keeping it: a wrong key or ID fails here, with Apple's message.
        _ = try await Client(key: account.key).apps()
        if self.account != account { ReportCache.clear() }
        if isDemo { stopDemo() }
        KeyStore.save(account, inICloud: Keychain.keysInICloud)
        self.account = account
        figures = Figures()
        await refresh()
    }

    public func disconnect() {
        KeyStore.delete()
        ReportCache.clear()
        account = nil
        figures = Figures()
        icons = [:]
        UserDefaults(suiteName: AppGroup.id)?.removeObject(forKey: "icons")
        reviews = []
        WidgetCenter.shared.reloadAllTimelines()
    }

    public func refresh() async {
        if isDemo {
            figures = DemoData.figures(months: months)
            figures.rates = await Rates.current()
            reviews = DemoData.reviews()
            WidgetCenter.shared.reloadAllTimelines()
            await afterRefresh?(figures, reviews)
            return
        }
        guard let account, !isLoading else { return }
        isLoading = true
        error = nil
        defer { isLoading = false }
        do {
            let client = try Client(key: account.key)
            let apps = try await client.apps()
            ReportCache.saveApps(apps)
            figures.apps = apps
            figures.days = try await ReportCache.days(ReportDay.recent(Self.maxDays), client: client, vendor: account.vendorNumber)
            figures.rates = await Rates.current()
            WidgetCenter.shared.reloadAllTimelines()
            await loadMoney(client: client, vendor: account.vendorNumber)
            await loadIcons()
            await loadReviews(client: client)
            await loadDiscovery(client: client)
            await afterRefresh?(figures, reviews)
        } catch where ErrorText.isCancellation(error) {
        } catch where ErrorText.isTransient(error) && !figures.days.isEmpty {
            // Still timed out after the retries, but the saved numbers are on screen: the next refresh catches up.
            // A warning here would look as if the numbers were wrong.
        } catch {
            self.error = ErrorText.short(error)
        }
    }

    /// The last 12 months of sales and of Apple's financial reports, and the active subscriptions.
    private func loadMoney(client: Client, vendor: String) async {
        let months = ReportDay.recentMonths(self.months)
        figures.months = await MonthCache.months("months", months) { try await client.salesReport(vendor: vendor, month: $0) }
        figures.payouts = await MonthCache.months("payouts", months) { try await client.financeReport(vendor: vendor, month: $0) }
        for day in ReportDay.recent(3) {
            if let rows = try? await client.subscriptionReport(vendor: vendor, day: day) {
                figures.subscriptions = rows
                break
            }
        }
        // An account without subscriptions has nothing to show over time either.
        if subscriptionHistory > 0, !figures.subscriptions.isEmpty {
            figures.subscriptionDays = (try? await SubscriptionCache.days(ReportDay.recent(subscriptionHistory), client: client, vendor: vendor)) ?? [:]
        }
    }

    private func loadReviews(client: Client) async {
        // All apps at once, not one after the other.
        let all = await withTaskGroup(of: [Review].self) { group in
            for app in figures.apps {
                group.addTask { (try? await client.reviews(appID: app.id)) ?? [] }
            }
            var all: [Review] = []
            for await reviews in group { all += reviews }
            return all
        }
        reviews = all.sorted { $0.date > $1.date }
    }

    private func loadDiscovery(client: Client) async {
        do {
            figures.discovery = try await AnalyticsCache.discovery(apps: figures.apps, days: Self.maxDays, client: client)
            figures.usage = try await AnalyticsCache.usage(apps: figures.apps, days: 30, client: client)
            analyticsError = nil
        } catch ASCError.http(403, _) {
            analyticsError = String(localized: "Store analytics need a key with the Admin role.")
        } catch {
            analyticsError = ErrorText.short(error)
        }
    }

    /// After answering a review (or removing the answer), so the list is right without loading everything again.
    public func setResponse(_ response: ReviewResponse?, forReview id: String) {
        guard let index = reviews.firstIndex(where: { $0.id == id }) else { return }
        reviews[index].response = response
    }

    public func currencyChanged() {
        // The figures read the currency when they're shown; touching them redraws what shows an amount.
        figures.rates = figures.rates
        WidgetCenter.shared.reloadAllTimelines()
    }

    /// Icon URLs are kept, so they show right away on the next launch. They're asked for again on every refresh:
    /// a new icon in the store gets a new URL, and an old one would stay forever.
    private func loadIcons() async {
        let region = Locale.current.region?.identifier.lowercased() ?? "us"
        let storefronts = [region] + ["us", "de", "gb", "fr", "jp"].filter { $0 != region }
        let live = figures.apps.filter { $0.live != nil }.map(\.id)
        let found = await withTaskGroup(of: (String, URL?).self) { group in
            for id in live {
                group.addTask { (id, await Client.iconURL(appID: id, storefronts: storefronts)) }
            }
            var found: [String: URL] = [:]
            for await (id, url) in group { found[id] = url }
            return found
        }
        icons.merge(found) { $1 }
        UserDefaults(suiteName: AppGroup.id)?.set(icons.mapValues(\.absoluteString), forKey: "icons")
    }
}
