import Charts
import SwiftUI
import WidgetKit

@main
struct AppSalesWidgets: WidgetBundle {
    var body: some Widget {
        SalesWidget()
    }
}

struct SalesEntry: TimelineEntry {
    var date: Date
    var figures: Figures
    var isSetUp: Bool
}

/// Fetches on its own: yesterday's report arrives in the morning, and the widget shows it without
/// the app being opened. Days already on disk (from the app or an earlier run) aren't fetched again.
struct SalesProvider: TimelineProvider {
    /// 30 days for the large widget; the others show the last 7 of them.
    static let days = 30

    func placeholder(in context: Context) -> SalesEntry {
        SalesEntry(date: .now, figures: Figures(), isSetUp: true)
    }

    func getSnapshot(in context: Context, completion: @escaping (SalesEntry) -> Void) {
        completion(DemoData.isOn ? SalesEntry(date: .now, figures: DemoData.figures(), isSetUp: true) : cached())
    }

    func getTimeline(in context: Context, completion: @escaping (Timeline<SalesEntry>) -> Void) {
        // WidgetKit calls it once and doesn't touch it again until it's called back.
        nonisolated(unsafe) let completion = completion
        Task {
            let entry = await fetch()
            // Apple's reports come once a day; every three hours is enough to catch the new one early.
            completion(Timeline(entries: [entry], policy: .after(.now.addingTimeInterval(3 * 3600))))
        }
    }

    private func cached() -> SalesEntry {
        let days = ReportDay.recent(Self.days).reduce(into: [String: [SalesRow]]()) { $0[$1] = ReportCache.load($1) }
        return SalesEntry(date: .now, figures: Figures(apps: ReportCache.loadApps(), days: days), isSetUp: KeyStore.load() != nil)
    }

    private func fetch() async -> SalesEntry {
        if DemoData.isOn { return SalesEntry(date: .now, figures: DemoData.figures(), isSetUp: true) }
        guard let account = KeyStore.load(), let client = try? Client(key: account.key) else { return cached() }
        var figures = cached().figures
        if let apps = try? await client.apps() {
            figures.apps = apps
            ReportCache.saveApps(apps)
        }
        if let days = try? await ReportCache.days(ReportDay.recent(Self.days), client: client, vendor: account.vendorNumber) {
            figures.days = days
        }
        figures.rates = await Rates.current()
        return SalesEntry(date: .now, figures: figures, isSetUp: true)
    }
}

struct SalesWidget: Widget {
    var body: some WidgetConfiguration {
        StaticConfiguration(kind: "sales", provider: SalesProvider()) { entry in
            SalesWidgetView(entry: entry)
                .containerBackground(for: .widget) {
                    LinearGradient(colors: [Color(white: 0.15), Color(white: 0.04)], startPoint: .top, endPoint: .bottom)
                }
        }
        .configurationDisplayName("Downloads")
        .description("Yesterday's downloads and the last 7 days, over all your apps.")
        .supportedFamilies([.systemSmall, .systemMedium, .systemLarge, .accessoryRectangular, .accessoryInline])
    }
}

struct SalesWidgetView: View {
    @Environment(\.widgetFamily) private var family
    let entry: SalesEntry

    private var yesterday: Int { entry.figures.units(.download, days: 1) }
    private var week: Int { entry.figures.units(.download, days: 7) }
    private var newestDayString: String {
        entry.figures.latestDay.flatMap(ReportDay.date)?.formatted(.dateTime.day().month(.abbreviated)) ?? String(localized: "yesterday")
    }

    /// The newest reported day, e.g. "21 Dec", as in the app: Apple's newest report isn't always yesterday's.
    private var newestDay: Text {
        guard let latest = entry.figures.latestDay, let date = ReportDay.date(latest) else { return Text("Yesterday") }
        return Text(date.formatted(.dateTime.day().month(.abbreviated)))
    }

    var body: some View {
        if !entry.isSetUp {
            Text("Open App Sales to connect your key.").font(.caption).foregroundStyle(Color.muted)
        } else {
            switch family {
            case .accessoryInline:
                Text("↓ \(yesterday) yesterday · \(week) in 7 days")
            case .accessoryRectangular:
                HStack(spacing: 8) {
                    VStack(alignment: .leading, spacing: 1) {
                        Text("App Sales").font(.caption2.weight(.semibold))
                        Text("\(yesterday) downloads, \(newestDayString)").font(.caption)
                        Text("\(week) in 7 days").font(.caption).foregroundStyle(.secondary)
                    }
                    .frame(maxWidth: .infinity, alignment: .leading)
                    bars.frame(width: 44)
                }
            case .systemLarge:
                large
            case .systemMedium:
                HStack(spacing: 14) {
                    totals
                    chart
                }
            default:
                small
            }
        }
    }

    private var totals: some View {
        VStack(alignment: .leading, spacing: 2) {
            newestDay.font(.caption).foregroundStyle(Color.muted)
            Text("\(yesterday)").font(.system(size: 40, weight: .semibold, design: .rounded)).monospacedDigit()
                .widgetAccentable()
                .minimumScaleFactor(0.5).lineLimit(1)
            Spacer(minLength: 0)
            Text("\(week) in 7 days").font(.caption.weight(.medium))
            Text(entry.figures.proceedsText(days: 7)).font(.caption2).foregroundStyle(Color.muted).lineLimit(1)
        }
        .foregroundStyle(Color.ink)
        .frame(maxWidth: .infinity, alignment: .leading)
    }

    /// Yesterday's number, the seven days as bars below it.
    private var small: some View {
        VStack(alignment: .leading, spacing: 2) {
            newestDay.font(.caption).foregroundStyle(Color.muted)
            Text("\(yesterday)").font(.system(size: 34, weight: .semibold, design: .rounded)).monospacedDigit()
                .widgetAccentable()
                .minimumScaleFactor(0.5).lineLimit(1)
            bars.padding(.vertical, 4)
            Text("\(week) in 7 days").font(.caption.weight(.medium))
            Text(entry.figures.proceedsText(days: 7)).font(.caption2).foregroundStyle(Color.muted).lineLimit(1)
        }
        .foregroundStyle(Color.ink)
        .frame(maxWidth: .infinity, alignment: .leading)
    }

    /// The seven days without axes, yesterday brighter than the days before. In the system's tint on the Lock Screen.
    private var bars: some View {
        let points = entry.figures.downloadsPerDay(7)
        let newest = points.last?.day
        let lockScreen = family == .accessoryRectangular
        return Chart(points, id: \.day) { point in
            BarMark(x: .value("Day", point.day, unit: .day), y: .value("Downloads", point.units))
                .foregroundStyle(lockScreen ? Color.primary : Color.sales)
                .opacity(point.day == newest ? 1 : 0.45)
                .cornerRadius(2)
        }
        .chartXAxis(.hidden)
        .chartYAxis(.hidden)
        .accessibilityLabel("Downloads of the last 7 days")
    }

    /// The totals, 30 days as bars, and the apps with the most downloads of the week.
    private var large: some View {
        let figures = entry.figures
        let apps = figures.apps.map { (app: $0, units: figures.units(.download, days: 7, app: $0)) }
            .filter { $0.units > 0 }.sorted { $0.units > $1.units }
        let points = figures.downloadsPerDay(30)
        let newest = points.last?.day
        return VStack(alignment: .leading, spacing: 12) {
            HStack(alignment: .top) {
                stat(newestDay, "\(yesterday)")
                stat(Text("7 days"), "\(week)")
                stat(Text("30 days"), figures.proceedsText(days: 30))
            }
            VStack(alignment: .leading, spacing: 4) {
                Text("Downloads, last 30 days").font(.caption).foregroundStyle(Color.muted)
                Chart(points, id: \.day) { point in
                    BarMark(x: .value("Day", point.day, unit: .day), y: .value("Downloads", point.units))
                        .foregroundStyle(Color.sales)
                        .opacity(point.day == newest ? 1 : 0.6)
                        .cornerRadius(1.5)
                }
                .chartXAxis {
                    AxisMarks(values: .stride(by: .day, count: 7)) { _ in
                        AxisValueLabel(format: .dateTime.day().month(.abbreviated)).foregroundStyle(Color.muted)
                    }
                }
                .chartYAxis {
                    AxisMarks(position: .leading, values: .automatic(desiredCount: 3)) { _ in
                        AxisGridLine().foregroundStyle(Color.white.opacity(0.1))
                        AxisValueLabel().foregroundStyle(Color.muted)
                    }
                }
            }
            if !apps.isEmpty {
                VStack(alignment: .leading, spacing: 5) {
                    ForEach(apps.prefix(3), id: \.app.id) { entry in
                        HStack {
                            Text(entry.app.name).font(.caption).lineLimit(1)
                            Spacer(minLength: 8)
                            Text("\(entry.units)").font(.caption.weight(.semibold)).monospacedDigit()
                        }
                    }
                }
            }
        }
        .foregroundStyle(Color.ink)
    }

    private func stat(_ title: Text, _ value: String) -> some View {
        VStack(alignment: .leading, spacing: 2) {
            title.font(.caption).foregroundStyle(Color.muted)
            Text(value).font(.system(.title3, design: .rounded).weight(.semibold)).monospacedDigit().lineLimit(1).minimumScaleFactor(0.5)
        }
        .frame(maxWidth: .infinity, alignment: .leading)
    }

    private var chart: some View {
        Chart(entry.figures.downloadsPerDay(7), id: \.day) { point in
            BarMark(x: .value("Day", point.day, unit: .day), y: .value("Downloads", point.units))
                .foregroundStyle(Color.sales)
                .cornerRadius(2)
        }
        .chartXAxis(.hidden)
        .chartYAxis { AxisMarks(position: .leading, values: .automatic(desiredCount: 3)) }
    }
}
