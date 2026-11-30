import SwiftUI

@main
struct AppSalesApp: App {
    @State private var dashboard: Dashboard
    @AppStorage("welcomeSeen") private var welcomeSeen = false
    @AppStorage(Palette.key, store: Palette.store) private var palette = Palette.gray

    init() {
        Notifier.register()
        let dashboard = Dashboard()
        // The demo's apps aren't remembered as seen.
        dashboard.afterRefresh = { figures, reviews in
            if !DemoData.isOn { await Notifier.notice(figures, reviews: reviews, notify: false) }
        }
        _dashboard = State(initialValue: dashboard)
    }
    @Environment(\.scenePhase) private var scenePhase

    var body: some Scene {
        WindowGroup {
            Group {
                if dashboard.isSetUp {
                    RootView()
                } else {
                    NavigationStack { SetupView() }
                }
            }
            .environment(dashboard)
            .preferredColorScheme(.dark)
            .tint(Color.sales)
            .sheet(isPresented: Binding(get: { !welcomeSeen }, set: { if !$0 { welcomeSeen = true } })) { WelcomeView() }
            .task { await dashboard.refresh() }
            .onChange(of: scenePhase) { _, phase in
                if phase == .active { Task { await dashboard.refresh() } }
                if phase == .background { Notifier.schedule() }
            }
        }
    }
}

struct RootView: View {
    var body: some View {
        TabView {
            Tab("Overview", systemImage: "chart.bar.xaxis") {
                NavigationStack {
                    OverviewView().navigationDestination(for: StoreApp.self) { AppDetailView(app: $0) }
                }
            }
            Tab("Store", systemImage: "bag") {
                NavigationStack { StoreView() }
            }
            Tab("Explore", systemImage: "chart.xyaxis.line") {
                NavigationStack { ExploreView() }
            }
            Tab("Settings", systemImage: "wrench.adjustable") {
                NavigationStack { SettingsView() }
            }
        }
    }
}
