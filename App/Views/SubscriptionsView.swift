import Charts
import SwiftUI

/// Subscriptions over time, as Sales and Trends showed them: paying subscribers and trials per day, what started,
/// converted and ended, and why people cancelled. From Apple's daily subscription reports.
struct SubscriptionsView: View {
    /// Redraws the view when the palette changes.
    @AppStorage(Palette.key, store: Palette.store) private var palette = Palette.gray
    @Environment(Dashboard.self) private var dashboard
    @AppStorage("subscriptions.period") private var period = 30

    private var figures: Figures { dashboard.figures }

    var body: some View {
        ScrollView {
            VStack(alignment: .leading, spacing: 16) {
                Picker("Period", selection: $period) {
                    Text("7 days").tag(7)
                    Text("30 days").tag(30)
                    Text("90 days").tag(90)
                }
                .pickerStyle(.segmented)

                if figures.subscriptionDays.isEmpty {
                    ContentUnavailableView("No subscription reports yet", systemImage: "arrow.triangle.2.circlepath",
                                           description: Text("Apple's daily subscription reports load in the background. Pull down on the overview to load them again."))
                        .card()
                } else {
                    now
                    trend
                    events
                    reasons
                }
                Text("From Apple's daily subscription reports. Per month: what the paying subscriptions bring in at their standard price.")
                    .font(.caption).foregroundStyle(Color.muted)
            }
            .padding(16)
        }
        .backdrop()
        .navigationTitle("Subscriptions")
        .navigationBarTitleDisplayMode(.inline)
    }

    private var now: some View {
        HStack(spacing: 0) {
            stat("Paying", figures.activeSubscriptions().formatted())
            stat("In trial", figures.trials().formatted())
            stat("Per month", figures.monthlyRecurring().formatted(.currency(code: DisplayCurrency.current).precision(.fractionLength(0))))
        }
        .card()
    }

    private var trend: some View {
        let points = figures.subscriptionTrend(days: period)
        return VStack(alignment: .leading, spacing: 12) {
            Text("Paying subscribers").font(.headline)
            Chart(points, id: \.day) { point in
                AreaMark(x: .value("Day", point.day), yStart: .value("Floor", floor(points)), yEnd: .value("Subscribers", point.subscribers))
                    .foregroundStyle(Color.sales.opacity(0.15))
                    .interpolationMethod(.monotone)
                LineMark(x: .value("Day", point.day), y: .value("Subscribers", point.subscribers))
                    .foregroundStyle(Color.sales)
                    .interpolationMethod(.monotone)
            }
            .chartYScale(domain: floor(points)...max(floor(points) + 1, (points.map(\.subscribers).max() ?? 0)))
            .chartYAxis { AxisMarks(position: .leading) }
            .frame(height: 170)
        }
        .card()
    }

    /// Where the area under the line starts: a little below the smallest value, so the line's movement shows.
    private func floor(_ points: [Figures.SubscriptionPoint]) -> Int {
        let low = points.map(\.subscribers).min() ?? 0, high = points.map(\.subscribers).max() ?? 0
        return max(0, low - max(1, (high - low) / 4))
    }

    private var events: some View {
        VStack(alignment: .leading, spacing: 14) {
            Text("In the period").font(.headline)
            HStack(spacing: 0) {
                stat("New", figures.subscriptionEvents(.start, days: period).formatted())
                stat("Converted", figures.subscriptionEvents(.conversion, days: period).formatted())
                stat("Cancelled", figures.subscriptionEvents(.cancellation, days: period).formatted())
            }
            HStack(spacing: 0) {
                stat("Trials that paid", figures.trialConversion(days: period).map(percent) ?? "–")
                stat("Churn", figures.churn(days: period).map(percent) ?? "–")
                stat("Came back", figures.subscriptionEvents(.reactivation, days: period).formatted())
            }
            Text("Churn: of those paying at the start, the share who cancelled. Trials that paid: of the trials that ended, the share that turned into paying ones.")
                .font(.caption).foregroundStyle(Color.muted)
        }
        .card()
    }

    @ViewBuilder
    private var reasons: some View {
        let list = figures.cancellationReasons(days: period)
        if !list.isEmpty {
            let total = Double(list.reduce(0) { $0 + $1.count })
            VStack(alignment: .leading, spacing: 10) {
                Text("Why they cancelled").font(.headline)
                ForEach(list, id: \.reason) { entry in
                    VStack(alignment: .leading, spacing: 4) {
                        HStack {
                            Text(Self.reasonTitle(entry.reason))
                            Spacer()
                            Text("\(entry.count)").monospacedDigit()
                        }
                        GeometryReader { proxy in
                            Capsule().fill(Color.sales).frame(width: max(2, proxy.size.width * Double(entry.count) / max(total, 1)))
                        }
                        .frame(height: 4)
                    }
                }
            }
            .card()
        }
    }

    private func stat(_ title: LocalizedStringKey, _ value: String) -> some View {
        VStack(alignment: .leading, spacing: 2) {
            Text(value).font(.system(.title3, design: .rounded).weight(.semibold)).monospacedDigit().lineLimit(1).minimumScaleFactor(0.6)
            Text(title).font(.caption2).foregroundStyle(Color.muted).lineLimit(1).minimumScaleFactor(0.7)
        }
        .frame(maxWidth: .infinity, alignment: .leading)
    }

    private func percent(_ value: Double) -> String { value.formatted(.percent.precision(.fractionLength(0))) }

    /// Apple's reasons in the report, in plain words.
    static func reasonTitle(_ reason: String) -> String {
        switch reason {
        case "Billing issue", "Billing Issue": String(localized: "Payment failed")
        case "Price increase", "Price Increase": String(localized: "Price went up")
        case "Canceled", "Cancelled": String(localized: "Cancelled by the subscriber")
        case "Removed from Sale", "Removed from sale": String(localized: "Removed from sale")
        case "Other": String(localized: "Other")
        default: reason
        }
    }
}
