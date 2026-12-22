import Foundation

/// What Sales and Trends showed besides the proceeds: what customers paid, and the in-app purchases one by one.
extension Figures {
    /// One in-app purchase or subscription product over a period.
    public struct ProductSales: Sendable {
        public let sku: String
        public let name: String
        /// The app it belongs to, when it's one of the account's apps.
        public let appID: String?
        public let units: Int
        /// Proceeds in the display currency, without currencies the ECB doesn't list.
        public let proceeds: Double
    }

    /// What customers paid in the display currency: price × units, before Apple's commission and taxes, refunds taken
    /// off. Nil when a line of the period comes from a report cached before the price was read, so a sum is never short.
    public func salesTotal(days count: Int, app: StoreApp? = nil, previous: Bool = false) -> Double? {
        let paid = rows(count, app: app, previous: previous).filter { ($0.customerPrice ?? 1) != 0 }
        guard paid.allSatisfy({ $0.customerPrice != nil }) else { return nil }
        let sums = paid.reduce(into: [String: Double]()) { sums, row in
            guard let price = row.customerPrice, let currency = row.customerCurrency, !currency.isEmpty else { return }
            sums[currency, default: 0] += price * Double(row.units)
        }
        return rates.total(sums, in: DisplayCurrency.current).total
    }

    /// The in-app purchases and subscriptions sold in the period, the one with the most proceeds first.
    public func products(days count: Int, app: StoreApp? = nil) -> [ProductSales] {
        let lines = rows(count, app: app).filter { $0.kind == .purchase }
        return Dictionary(grouping: lines, by: \.sku).map { sku, lines in
            let owner = apps.first { app in lines.contains { belongs($0, to: app) } }
            return ProductSales(sku: sku, name: lines.last?.title ?? sku, appID: owner?.id,
                                units: lines.reduce(0) { $0 + $1.units },
                                proceeds: rates.total(Self.sums(lines), in: DisplayCurrency.current).total)
        }
        .sorted { ($0.proceeds, $0.units) > ($1.proceeds, $1.units) }
    }
}
