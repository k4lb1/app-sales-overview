import Foundation
import Testing
@testable import ASCKit

/// What customers paid, and the in-app purchases per product.
struct PurchasesTests {
    let app = StoreApp(id: "1", name: "Tideline", bundleID: "a.b", sku: "TIDE", versions: [])
    let rates = Rates(perEuro: ["EUR": 1, "USD": 1.1], fetched: .now)

    func row(_ type: String, sku: String = "TIDE", parent: String = "", units: Int, proceeds: Double, price: Double?,
             currency: String = "EUR", title: String = "Tideline") -> SalesRow {
        SalesRow(title: title, sku: sku, appleID: "", parentSKU: parent, productType: type, units: units, proceeds: proceeds,
                 proceedsCurrency: currency, country: "DE", device: "iPhone", customerPrice: price, customerCurrency: currency)
    }

    func figures(_ rows: [SalesRow]) -> Figures {
        Figures(apps: [app], days: ["2026-12-21": rows], rates: rates)
    }

    @Test func salesCountWhatCustomersPaid() {
        let figures = figures([
            row("1F", units: 3, proceeds: 2.1, price: 2.99),
            row("1F", units: -1, proceeds: 2.1, price: 2.99),
            row("7", units: 5, proceeds: 0, price: 0),
        ])
        let expected = rates.total(["EUR": 2 * 2.99], in: DisplayCurrency.current).total
        #expect(abs((figures.salesTotal(days: 1) ?? 0) - expected) < 0.0001)
    }

    @Test func salesUnknownWhenAPriceIsMissing() {
        #expect(figures([row("1F", units: 1, proceeds: 2.1, price: nil)]).salesTotal(days: 1) == nil)
        // Free lines without a price don't matter.
        #expect(figures([row("7", units: 4, proceeds: 0, price: 0)]).salesTotal(days: 1) == 0)
    }

    @Test func productsAreGroupedAndSorted() {
        let figures = figures([
            row("IA1", sku: "TIDE.PRO", parent: "TIDE", units: 2, proceeds: 3.5, price: 4.99, title: "Pro"),
            row("IA1", sku: "TIDE.PRO", parent: "TIDE", units: 1, proceeds: 3.5, price: 4.99, title: "Pro"),
            row("IA1", sku: "TIDE.TIP", parent: "TIDE", units: 5, proceeds: 0.7, price: 0.99, title: "Tip"),
            row("1F", units: 9, proceeds: 0, price: 0),
        ])
        let products = figures.products(days: 1)
        #expect(products.map(\.sku) == ["TIDE.PRO", "TIDE.TIP"])
        #expect(products.first?.units == 3)
        #expect(products.first?.appID == "1")
        #expect(figures.products(days: 1, app: app).count == 2)
    }
}
