import SwiftUI

/// The in-app purchases and subscriptions sold in a period, one line per product, the most proceeds first.
struct ProductsCard: View {
    @Environment(Dashboard.self) private var dashboard
    let days: Int
    /// Only this app's products; with nil, all apps' with their icons.
    var app: StoreApp?

    var body: some View {
        let products = dashboard.figures.products(days: days, app: app)
        if !products.isEmpty {
            VStack(alignment: .leading, spacing: 10) {
                Text("In-app purchases").font(.headline)
                ForEach(products.prefix(8), id: \.sku) { product in
                    HStack(spacing: 10) {
                        if app == nil, let owner = dashboard.figures.apps.first(where: { $0.id == product.appID }) {
                            AppIcon(app: owner, url: dashboard.icons[owner.id], size: 26)
                        }
                        VStack(alignment: .leading, spacing: 1) {
                            Text(product.name).lineLimit(1)
                            Text("\(product.units) sold").font(.caption).foregroundStyle(Color.muted)
                        }
                        Spacer(minLength: 8)
                        Text(product.proceeds.formatted(.currency(code: DisplayCurrency.current))).monospacedDigit()
                    }
                    .accessibilityElement(children: .combine)
                }
                if products.count > 8 {
                    Text("and \(products.count - 8) more").font(.caption).foregroundStyle(Color.muted)
                }
            }
            .card()
        }
    }
}
