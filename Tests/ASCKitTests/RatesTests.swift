import Foundation
import Testing
@testable import ASCKit

/// Currencies the ECB doesn't list: dollar-pegged ones are converted, the rest is shown short.
struct RatesTests {
    let rates = Rates(perEuro: ["EUR": 1, "USD": 1.1], fetched: .now)

    @Test func peggedCurrencyIsConverted() {
        let (total, rest) = rates.total(["AED": 3.6725, "EUR": 1], in: "EUR")
        #expect(rest.isEmpty)
        #expect(abs(total - (1 + 1 / 1.1)) < 0.0001)
    }

    @Test func peggedCurrencyAsTarget() {
        #expect(abs(rates.total(["USD": 1], in: "SAR").total - 3.75) < 0.0001)
    }

    @Test func unknownCurrencyStaysApart() {
        #expect(rates.total(["TWD": 30], in: "EUR").rest == ["TWD": 30])
    }

    @Test func textShowsAtMostOneExtraCurrency() {
        let one = Figures.proceedsText(total: 2, rest: ["TWD": 30], in: "EUR")
        #expect(one.contains("+") && !one.contains("…"))
        let many = Figures.proceedsText(total: 2, rest: ["TWD": 30, "EGP": 5, "NGN": 100], in: "EUR")
        #expect(many.hasSuffix("+ …"))
        #expect(many.components(separatedBy: " + ").count == 3)
        #expect(!Figures.proceedsText(total: 2, rest: ["TWD": 0], in: "EUR").contains("+"))
    }
}
