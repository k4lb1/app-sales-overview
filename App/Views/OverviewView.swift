import Charts
import SwiftUI

struct OverviewView: View {
    /// Redraws the view when the palette changes.
    @AppStorage(Palette.key, store: Palette.store) private var palette = Palette.gray
    @Environment(Dashboard.self) private var dashboard
    @Environment(Rankings.self) private var rankings
    @State private var period = 7
    @State private var showsStatement = false

    var body: some View {
        ScrollView {
            VStack(alignment: .leading, spacing: 16) {
                Picker("Period", selection: $period) {
                    Text(newestDay).tag(1)
                    Text("7 days").tag(7)
                    Text("30 days").tag(30)
                    Text("90 days").tag(90)
                }
                .pickerStyle(.segmented)

                totals
                if period > 1 { chart }
                appList
                subscriptions
                ProductsCard(days: period)
                months
                payouts

                if let error = dashboard.error {
                    Label(error, systemImage: "exclamationmark.triangle").font(.caption).foregroundStyle(.orange)
                }
                footnote
            }
            .padding(16)
        }
        .backdrop()
        .navigationTitle("Overview")
        .toolbar {
            ToolbarItem(placement: .topBarTrailing) { ExportMenu(days: period) }
        }
        .refreshable { await dashboard.refresh() }
        .sheet(isPresented: $showsStatement) { StatementView() }
        .overlay {
            if dashboard.isLoading && dashboard.figures.apps.isEmpty { ProgressView() }
        }
    }

    /// The newest reported day, e.g. "21 Dec". Apple's newest report isn't always yesterday's.
    private var newestDay: String {
        guard let latest = dashboard.figures.latestDay, let date = ReportDay.date(latest) else { return String(localized: "Yesterday") }
        return date.formatted(.dateTime.day().month(.abbreviated))
    }

    private var totals: some View {
        let figures = dashboard.figures
        let downloads = figures.units(.download, days: period)
        let proceeds = figures.proceedsTotal(days: period)
        let refunds = figures.refunds(days: period)
        return HStack(spacing: 12) {
            figure("Downloads", downloads.formatted(),
                   change: figures.change(Double(downloads), Double(figures.units(.download, days: period, previous: true)), days: period))
            figure("Proceeds", figures.proceedsText(days: period),
                   change: figures.change(proceeds, figures.proceedsTotal(days: period, previous: true), days: period),
                   note: refunds > 0 ? String(localized: "\(refunds) refunded") : nil,
                   detail: salesDetail(figures.salesTotal(days: period), proceeds: proceeds))
        }
        .fixedSize(horizontal: false, vertical: true)
    }

    private func figure(_ title: LocalizedStringKey, _ value: String, change: Double?, note: String? = nil, detail: String? = nil) -> some View {
        VStack(alignment: .leading, spacing: 4) {
            Text(title).font(.caption).foregroundStyle(Color.muted)
            Text(value).font(.system(size: 32, weight: .semibold, design: .rounded)).monospacedDigit()
                .lineLimit(1).minimumScaleFactor(0.5)
            HStack(spacing: 6) {
                if let change { ChangeLabel(change: change, period: period) }
                if let note { Text(note).foregroundStyle(Color.muted) }
            }
            .font(.caption)
            if let detail { Text(detail).font(.caption).foregroundStyle(Color.muted).lineLimit(1).minimumScaleFactor(0.8) }
        }
        // Both tiles of a row as high as the taller one.
        .frame(maxHeight: .infinity, alignment: .topLeading)
        .card()
    }

    private var chart: some View {
        VStack(alignment: .leading, spacing: 12) {
            Text("Downloads per day").font(.headline)
            Chart(dashboard.figures.downloadsPerDay(period), id: \.day) { point in
                BarMark(x: .value("Day", point.day, unit: .day), y: .value("Downloads", point.units))
                    .foregroundStyle(Color.sales)
                    .cornerRadius(period > 30 ? 1 : 3)
            }
            .chartYAxis { AxisMarks(position: .leading) }
            .frame(height: 150)
        }
        .card()
    }

    private var appList: some View {
        // Counted once per app, not on every comparison while sorting.
        let figures = dashboard.figures
        let downloads = Dictionary(figures.apps.map { ($0.id, figures.units(.download, days: period, app: $0)) }, uniquingKeysWith: { $1 })
        return VStack(alignment: .leading, spacing: 10) {
            Text("Apps").font(.headline)
            ForEach(figures.apps.sorted { downloads[$0.id, default: 0] > downloads[$1.id, default: 0] }) { app in
                NavigationLink(value: app) {
                    HStack(spacing: 12) {
                        AppIcon(app: app, url: dashboard.icons[app.id])
                        VStack(alignment: .leading, spacing: 2) {
                            Text(app.name).font(.body.weight(.medium)).lineLimit(1)
                            HStack(spacing: 6) {
                                Text(app.live.map { "\($0.string)" } ?? String(localized: "Not in the store yet"))
                                if let best = rankings.best(app.id) {
                                    Text(verbatim: "#\(best.rank) \(best.chart.genre == nil ? String(localized: "overall") : rankings.shownListings[app.id]?.genreName ?? "")")
                                        .lineLimit(1)
                                }
                            }
                            .font(.caption).foregroundStyle(Color.muted)
                        }
                        Spacer(minLength: 8)
                        if period > 1 { Sparkline(points: figures.downloadsPerDay(period, app: app)) }
                        Text("\(downloads[app.id, default: 0])").font(.body.weight(.semibold)).monospacedDigit()
                            .frame(minWidth: 44, alignment: .trailing)
                    }
                    .contentShape(.rect)
                }
                .buttonStyle(.plain)
            }
        }
        .card()
    }

    /// Only when the account sells subscriptions.
    @ViewBuilder
    private var subscriptions: some View {
        let figures = dashboard.figures
        if !figures.subscriptions.isEmpty {
            VStack(alignment: .leading, spacing: 12) {
                NavigationLink {
                    SubscriptionsView()
                } label: {
                    HStack {
                        Text("Subscriptions").font(.headline)
                        Spacer()
                        Image(systemName: "chevron.right").font(.footnote.weight(.semibold)).foregroundStyle(Color.muted)
                    }
                    .contentShape(.rect)
                }
                .buttonStyle(.plain)
                HStack(spacing: 0) {
                    stat("Active", figures.activeSubscriptions().formatted())
                    stat("In trial", figures.trials().formatted())
                    stat("Per month", figures.monthlyRecurring().formatted(.currency(code: DisplayCurrency.current).precision(.fractionLength(0))))
                }
                Text("Active subscriptions as of Apple's newest report. Per month: what the paid ones bring in at their standard price.")
                    .font(.caption).foregroundStyle(Color.muted)
            }
            .card()
        }
    }

    @ViewBuilder
    private var months: some View {
        let monthly = dashboard.figures.monthly()
        if !monthly.isEmpty {
            VStack(alignment: .leading, spacing: 12) {
                Text("Last 12 months").font(.headline)
                Chart(monthly, id: \.month) { point in
                    BarMark(x: .value("Month", point.month, unit: .month), y: .value("Downloads", point.downloads))
                        .foregroundStyle(Color.sales)
                        .cornerRadius(3)
                }
                .chartXAxis { AxisMarks(values: .stride(by: .month, count: 2)) { _ in AxisValueLabel(format: .dateTime.month(.abbreviated)) } }
                .chartYAxis { AxisMarks(position: .leading) }
                .frame(height: 140)
                let total = monthly.reduce(0) { $0 + $1.proceeds }
                let downloads = String(localized: "\(monthly.reduce(0) { $0 + $1.downloads }) downloads")
                Text(verbatim: "\(downloads) · \(total.formatted(.currency(code: DisplayCurrency.current)))")
                    .font(.caption).foregroundStyle(Color.muted)
                Button("Monthly statement", systemImage: "doc.text") { showsStatement = true }
                    .font(.callout)
            }
            .card()
        }
    }

    /// Apple's financial reports: what each month earned, and when it's paid.
    @ViewBuilder
    private var payouts: some View {
        let months = dashboard.figures.payoutMonths().filter { $0.amount != 0 }
        if !months.isEmpty {
            VStack(alignment: .leading, spacing: 10) {
                Text("Payouts").font(.headline)
                ForEach(months.prefix(6), id: \.month) { month in
                    HStack {
                        VStack(alignment: .leading, spacing: 2) {
                            Text(month.month.formatted(.dateTime.month(.wide).year()))
                            Text(month.expected > .now
                                 ? "Expected around \(month.expected.formatted(.dateTime.day().month(.abbreviated)))"
                                 : "Paid")
                                .font(.caption).foregroundStyle(Color.muted)
                        }
                        Spacer()
                        Text(month.amount.formatted(.currency(code: DisplayCurrency.current))).monospacedDigit()
                    }
                }
                Text("From Apple's financial reports, converted at the ECB's rate. Apple pays within 33 days of a month's end, at its own rate, after taxes it withholds.")
                    .font(.caption).foregroundStyle(Color.muted)
            }
            .card()
        }
    }

    private func stat(_ title: LocalizedStringKey, _ value: String) -> some View {
        VStack(alignment: .leading, spacing: 2) {
            Text(value).font(.title3.weight(.semibold)).monospacedDigit().lineLimit(1).minimumScaleFactor(0.6)
            Text(title).font(.caption2).foregroundStyle(Color.muted)
        }
        .frame(maxWidth: .infinity, alignment: .leading)
    }

    @ViewBuilder
    private var footnote: some View {
        if let latest = dashboard.figures.latestDay, let date = ReportDay.date(latest) {
            Text("Apple's newest report: \(date.formatted(.dateTime.day().month(.wide))). Each day's report arrives the next morning, Pacific time.")
                .font(.caption).foregroundStyle(Color.muted)
        }
    }
}

/// "Customers paid €2,080": the sales before Apple's share, shown under the proceeds when they're known and differ.
func salesDetail(_ sales: Double?, proceeds: Double) -> String? {
    guard let sales, sales > 0, abs(sales - proceeds) >= 0.01 else { return nil }
    return String(localized: "Customers paid \(sales.formatted(.currency(code: DisplayCurrency.current).precision(.fractionLength(0))))")
}

/// An app's downloads per day as a small line, so one sees at a glance whether it's rising.
struct Sparkline: View {
    let points: [(day: Date, units: Int)]

    var body: some View {
        Chart(points, id: \.day) { point in
            AreaMark(x: .value("Day", point.day), y: .value("Downloads", point.units))
                .foregroundStyle(Color.sales.opacity(0.18))
                .interpolationMethod(.monotone)
            LineMark(x: .value("Day", point.day), y: .value("Downloads", point.units))
                .foregroundStyle(Color.sales)
                .lineStyle(StrokeStyle(lineWidth: 1.5))
                .interpolationMethod(.monotone)
        }
        .chartXAxis(.hidden).chartYAxis(.hidden)
        .frame(width: 48, height: 24)
        .accessibilityHidden(true)
    }
}

/// "▲ 18 %" against the period before.
struct ChangeLabel: View {
    let change: Double
    let period: Int

    var body: some View {
        let up = change >= 0
        let percent = abs(change).formatted(.percent.precision(.fractionLength(0)))
        Text(verbatim: "\(up ? "▲" : "▼") \(percent)")
            .foregroundStyle(up ? Color.green : Color.red)
            .accessibilityLabel(spoken(up: up, percent: percent))
    }

    private func spoken(up: Bool, percent: String) -> LocalizedStringKey {
        switch (up, period == 1) {
        case (true, true): "Up \(percent) on the day before"
        case (true, false): "Up \(percent) on the \(period) days before"
        case (false, true): "Down \(percent) on the day before"
        case (false, false): "Down \(percent) on the \(period) days before"
        }
    }
}
