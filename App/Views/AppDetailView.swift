import Charts
import SwiftUI

/// One app: its numbers over a chosen period, the chart places, versions, countries and reviews.
struct AppDetailView: View {
    /// Redraws the view when the palette changes.
    @AppStorage(Palette.key, store: Palette.store) private var palette = Palette.gray
    @Environment(Dashboard.self) private var dashboard
    @Environment(Rankings.self) private var rankings
    @AppStorage("detail.period") private var period = 30
    @AppStorage("detail.metric") private var metric = Metric.downloads
    let app: StoreApp

    private var figures: Figures { dashboard.figures }
    private var listing: StoreListing? { rankings.shownListings[app.id] }

    var body: some View {
        ScrollView {
            VStack(alignment: .leading, spacing: 16) {
                header
                Picker("Period", selection: $period) {
                    Text("7 days").tag(7)
                    Text("30 days").tag(30)
                    Text("90 days").tag(90)
                }
                .pickerStyle(.segmented)
                totals
                chart
                store
                ProductsCard(days: period, app: app)
                charts
                versions
                countries
                reviews
                Text("Bundle ID \(app.bundleID)").font(.caption).foregroundStyle(Color.muted)
                    .textSelection(.enabled)
            }
            .padding(16)
        }
        .backdrop()
        .navigationTitle(app.name)
        .navigationBarTitleDisplayMode(.inline)
    }

    // MARK: Header

    private var header: some View {
        HStack(alignment: .top, spacing: 16) {
            AppIcon(app: app, url: dashboard.icons[app.id], size: 76)
            VStack(alignment: .leading, spacing: 6) {
                Text(app.name).font(.title3.weight(.semibold)).lineLimit(2)
                if let listing {
                    HStack(spacing: 6) {
                        if !listing.genreName.isEmpty { Text(listing.genreName) }
                        if listing.ratings > 0 {
                            Text(verbatim: "·")
                            Text(verbatim: "★ \(listing.rating.formatted(.number.precision(.fractionLength(1))))")
                            Text(verbatim: "(\(listing.ratings.formatted()))")
                        }
                    }
                    .font(.caption).foregroundStyle(Color.muted)
                }
                ForEach(app.versions.prefix(2), id: \.self) { StatePill(version: $0) }
            }
        }
        .card()
    }

    // MARK: Numbers

    private var totals: some View {
        let downloads = figures.units(.download, days: period, app: app)
        let proceeds = figures.proceedsTotal(days: period, app: app)
        return VStack(spacing: 12) {
            HStack(spacing: 12) {
                figure("Downloads", downloads.formatted(),
                       change: figures.change(Double(downloads), Double(figures.units(.download, days: period, app: app, previous: true)), days: period))
                figure("Proceeds", figures.proceedsText(days: period, app: app),
                       change: figures.change(proceeds, figures.proceedsTotal(days: period, app: app, previous: true), days: period),
                       detail: salesDetail(figures.salesTotal(days: period, app: app), proceeds: proceeds))
            }
            .fixedSize(horizontal: false, vertical: true)
            HStack(spacing: 0) {
                stat("Updates", figures.units(.update, days: period, app: app).formatted())
                stat("Re-downloads", figures.units(.redownload, days: period, app: app).formatted())
                stat("Total downloads", figures.lifetimeDownloads(app: app).formatted())
            }
            .card()
            if figures.activeSubscriptions(app: app) + figures.trials(app: app) > 0 {
                HStack(spacing: 0) {
                    stat("Active", figures.activeSubscriptions(app: app).formatted())
                    stat("In trial", figures.trials(app: app).formatted())
                    stat("Per month", figures.monthlyRecurring(app: app).formatted(.currency(code: DisplayCurrency.current).precision(.fractionLength(0))))
                }
                .card()
            }
        }
    }

    private func figure(_ title: LocalizedStringKey, _ value: String, change: Double?, detail: String? = nil) -> some View {
        VStack(alignment: .leading, spacing: 4) {
            Text(title).font(.caption).foregroundStyle(Color.muted)
            Text(value).font(.system(size: 28, weight: .semibold, design: .rounded)).monospacedDigit()
                .lineLimit(1).minimumScaleFactor(0.5)
            if let change { ChangeLabel(change: change, period: period).font(.caption) }
            if let detail { Text(detail).font(.caption).foregroundStyle(Color.muted).lineLimit(1).minimumScaleFactor(0.8) }
        }
        // Both tiles of a row as high as the taller one.
        .frame(maxHeight: .infinity, alignment: .topLeading)
        .card()
    }

    private func stat(_ title: LocalizedStringKey, _ value: String) -> some View {
        VStack(alignment: .leading, spacing: 2) {
            Text(value).font(.title3.weight(.semibold)).monospacedDigit().lineLimit(1).minimumScaleFactor(0.6)
            Text(title).font(.caption2).foregroundStyle(Color.muted).lineLimit(1).minimumScaleFactor(0.7)
        }
        .frame(maxWidth: .infinity, alignment: .leading)
    }

    /// Downloads or proceeds per day, switchable.
    private var chart: some View {
        let points = figures.explore(metric, by: .none, days: period, app: app).points
        return VStack(alignment: .leading, spacing: 12) {
            Picker("Chart", selection: $metric) {
                Text("Downloads").tag(Metric.downloads)
                Text("Proceeds").tag(Metric.proceeds)
            }
            .pickerStyle(.segmented)
            Chart(points) { point in
                BarMark(x: .value("Day", point.day, unit: .day), y: .value(metric.title, point.value))
                    .foregroundStyle(Color.sales)
                    .cornerRadius(period > 30 ? 1 : 3)
            }
            .chartYAxis { AxisMarks(position: .leading) }
            .frame(height: 170)
        }
        .card()
        .onAppear { if metric != .downloads && metric != .proceeds { metric = .downloads } }
    }

    @ViewBuilder
    private var store: some View {
        if !figures.discovery.isEmpty {
            VStack(alignment: .leading, spacing: 12) {
                Text("In the store").font(.headline)
                HStack(spacing: 0) {
                    stat("Impressions", figures.impressions(days: period, app: app).formatted())
                    stat("Page views", figures.pageViews(days: period, app: app).formatted())
                    stat("Conversion", figures.conversion(days: period, app: app).map { $0.formatted(.percent.precision(.fractionLength(1))) } ?? "–")
                }
            }
            .card()
        }
    }

    // MARK: Charts

    /// The top charts the app was in during the last 30 days, with its place and the change in a week.
    @ViewBuilder
    private var charts: some View {
        let list = rankings.charts(of: app.id)
        if !list.isEmpty {
            VStack(alignment: .leading, spacing: 12) {
                Text("Top charts").font(.headline)
                ForEach(list.prefix(6), id: \.self) { chart in
                    ChartPlaceRow(app: app, chart: chart, genreName: listing?.genreName)
                }
                Text("Places in Apple's top 100 on iPhone, in this iPhone's country and where the app is downloaded most. Checked every few hours while the app is open.")
                    .font(.caption).foregroundStyle(Color.muted)
            }
            .card()
        }
    }

    // MARK: Versions

    @ViewBuilder
    private var versions: some View {
        let released = figures.releases(app: app).reversed().prefix(5)
        if app.pending != nil || !released.isEmpty {
            VStack(alignment: .leading, spacing: 0) {
                Text("Versions").font(.headline).padding(.bottom, 12)
                if let pending = app.pending {
                    timelineRow(dot: VersionState(pending.state).color, version: pending.string,
                                detail: Text(VersionState(pending.state).title), last: released.isEmpty)
                }
                ForEach(Array(released.enumerated()), id: \.offset) { index, release in
                    timelineRow(dot: Color.sales, version: release.version,
                                detail: Text(release.day.formatted(.dateTime.day().month(.abbreviated).year())),
                                last: index == released.count - 1)
                }
            }
            .card()
        }
    }

    private func timelineRow(dot: Color, version: String, detail: Text, last: Bool) -> some View {
        HStack(alignment: .top, spacing: 12) {
            VStack(spacing: 0) {
                Circle().fill(dot).frame(width: 9, height: 9).padding(.top, 5)
                if !last { Rectangle().fill(Color.white.opacity(0.15)).frame(width: 1).frame(maxHeight: .infinity) }
            }
            .frame(width: 9)
            HStack {
                Text(version).monospacedDigit()
                Spacer()
                detail.font(.callout).foregroundStyle(Color.muted)
            }
            .padding(.bottom, last ? 0 : 14)
        }
        .fixedSize(horizontal: false, vertical: true)
    }

    // MARK: Countries

    @ViewBuilder
    private var countries: some View {
        let list = figures.countries(days: period, app: app)
        if !list.isEmpty {
            let largest = Double(list.first?.units ?? 1)
            VStack(alignment: .leading, spacing: 10) {
                Text("Countries").font(.headline)
                ForEach(list.prefix(8), id: \.country) { entry in
                    VStack(alignment: .leading, spacing: 4) {
                        HStack {
                            Text(Figures.countryName(entry.country)).lineLimit(1)
                            Spacer()
                            Text("\(entry.units)").monospacedDigit()
                        }
                        GeometryReader { proxy in
                            Capsule().fill(Color.sales).frame(width: max(2, proxy.size.width * Double(entry.units) / max(largest, 1)))
                        }
                        .frame(height: 4)
                    }
                }
                if list.count > 8 {
                    Text("and \(list.count - 8) more").font(.caption).foregroundStyle(Color.muted)
                }
            }
            .card()
        }
    }

    // MARK: Reviews

    @ViewBuilder
    private var reviews: some View {
        let list = dashboard.reviews.filter { $0.appID == app.id }
        if !list.isEmpty {
            VStack(alignment: .leading, spacing: 12) {
                Text("Reviews").font(.headline)
                ForEach(list.prefix(10)) { review in
                    ReviewRow(review: review, app: nil, icon: nil)
                    if review.id != list.prefix(10).last?.id { Divider().overlay(Color.white.opacity(0.1)) }
                }
            }
            .card()
        }
    }
}

/// "#12  Top Paid · Weather · Germany  ▲ 3" with the last 30 days as a small line, the top at the top.
struct ChartPlaceRow: View {
    @Environment(Rankings.self) private var rankings
    let app: StoreApp
    let chart: TopChart
    let genreName: String?

    var body: some View {
        let latest = rankings.latestDay ?? ""
        let rank = rankings.rank(app.id, in: chart, on: latest)
        let history = rankings.history(app.id, chart: chart)
        HStack(spacing: 12) {
            Text(rank.map { "#\($0)" } ?? "–")
                .font(.system(.title3, design: .rounded).weight(.semibold)).monospacedDigit()
                .frame(width: 52, alignment: .leading)
            VStack(alignment: .leading, spacing: 2) {
                Text(chart.title(genreName: genreName)).font(.callout).lineLimit(1)
                HStack(spacing: 6) {
                    Text(chart.countryName).foregroundStyle(Color.muted)
                    if let change = rankings.change(app.id, in: chart), change != 0 {
                        Text(verbatim: "\(change > 0 ? "▲" : "▼") \(abs(change))")
                            .foregroundStyle(change > 0 ? Color.green : Color.red)
                            .accessibilityLabel(change > 0 ? Text("Up \(change) places in a week") : Text("Down \(abs(change)) places in a week"))
                    }
                }
                .font(.caption)
            }
            Spacer(minLength: 8)
            if history.count > 1 {
                Chart(history, id: \.day) { point in
                    LineMark(x: .value("Day", point.day), y: .value("Place", point.rank))
                        .foregroundStyle(Color.sales)
                        .lineStyle(StrokeStyle(lineWidth: 1.5))
                        .interpolationMethod(.monotone)
                }
                .chartYScale(domain: .automatic(includesZero: false, reversed: true))
                .chartXAxis(.hidden).chartYAxis(.hidden)
                .frame(width: 56, height: 26)
                .accessibilityHidden(true)
            }
        }
        .accessibilityElement(children: .combine)
    }
}
