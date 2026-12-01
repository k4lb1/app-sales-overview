import Foundation

/// Apple pays each country's sales in its own currency. To show one total, the proceeds are converted with the
/// European Central Bank's daily reference rates: a public file, fetched without anything about the user.
public struct Rates: Codable, Sendable {
    /// Units of each currency per euro, as the ECB publishes them.
    public var perEuro: [String: Double] = ["EUR": 1]
    public var fetched: Date = .distantPast

    public static let source = URL(string: "https://www.ecb.europa.eu/stats/eurofxref/eurofxref-daily.xml")!
    private static var file: URL { AppGroup.folder.appending(path: "rates.json") }

    public static func cached() -> Rates {
        guard let data = try? Data(contentsOf: file), let rates = try? JSONDecoder().decode(Rates.self, from: data) else { return Rates() }
        return rates
    }

    /// Today's rates; the cached ones while they're younger than 12 hours or when the ECB can't be reached.
    public static func current() async -> Rates {
        let cached = cached()
        guard cached.fetched < .now.addingTimeInterval(-12 * 3600),
              let (data, _) = try? await URLSession.shared.data(from: source) else { return cached }
        let xml = String(decoding: data, as: UTF8.self)
        var rates = Rates(fetched: .now)
        // Lines like <Cube currency='USD' rate='1.0812'/>
        let pattern = #/currency='([A-Z]{3})'\s+rate='([0-9.]+)'/#
        for match in xml.matches(of: pattern) {
            if let rate = Double(match.2) { rates.perEuro[String(match.1)] = rate }
        }
        guard rates.perEuro.count > 1 else { return cached }
        if let data = try? JSONEncoder().encode(rates) { try? data.write(to: file, options: .atomic) }
        return rates
    }

    /// Currencies the ECB doesn't list but that are pegged to the US dollar: units per dollar, fixed by their central banks.
    static let perDollar: [String: Double] = [
        "AED": 3.6725, "SAR": 3.75, "QAR": 3.64, "BHD": 0.376, "OMR": 0.3845, "JOD": 0.709,
    ]

    /// Units of `currency` per euro: the ECB's rate, or for a dollar-pegged currency its peg times the ECB's dollar rate.
    func rate(_ currency: String) -> Double? {
        if let rate = perEuro[currency] { return rate }
        guard let peg = Self.perDollar[currency], let dollar = perEuro["USD"] else { return nil }
        return peg * dollar
    }

    /// The sum in `target`, and what couldn't be converted (currencies neither the ECB lists nor pegged), left as it is.
    public func total(_ sums: [String: Double], in target: String) -> (total: Double, rest: [String: Double]) {
        var total = 0.0
        var rest: [String: Double] = [:]
        for (currency, amount) in sums {
            if let from = rate(currency), let to = rate(target) {
                total += amount / from * to
            } else {
                rest[currency] = amount
            }
        }
        return (total, rest)
    }
}

/// The currency totals are shown in: the user's choice, by default the device's.
public enum DisplayCurrency {
    public static let key = "displayCurrency"
    public static let choices = ["EUR", "USD", "GBP", "CHF", "JPY", "CAD", "AUD", "SEK", "NOK", "DKK", "PLN", "CZK"]

    public static var current: String {
        UserDefaults(suiteName: AppGroup.id)?.string(forKey: key)
            ?? (choices.contains(Locale.current.currency?.identifier ?? "") ? Locale.current.currency!.identifier : "EUR")
    }

    public static func set(_ code: String) {
        UserDefaults(suiteName: AppGroup.id)?.set(code, forKey: key)
    }
}
