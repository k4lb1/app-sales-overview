import SwiftUI

@main
struct AppSalesApp: App {
    @State private var dashboard: Dashboard
    @State private var rankings: Rankings
    @AppStorage("welcomeSeen") private var welcomeSeen = false
    @AppStorage(Palette.key, store: Palette.store) private var palette = Palette.gray

    init() {
        Notifier.register()
        let dashboard = Dashboard()
        // 90 days of subscription reports for the subscriptions page; loaded only when the account sells any.
        dashboard.subscriptionHistory = 90
        let rankings = Rankings()
        // The demo's apps aren't remembered as seen.
        dashboard.afterRefresh = { figures, reviews in
            if !DemoData.isOn { await Notifier.notice(figures, reviews: reviews, notify: false) }
            await rankings.check(apps: figures.apps, figures: figures, isDemo: DemoData.isOn)
        }
        _dashboard = State(initialValue: dashboard)
        _rankings = State(initialValue: rankings)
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
            .environment(rankings)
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
    /// The open tab. A launch argument `-tab 2` opens another one, for screenshots.
    @State private var tab = UserDefaults.standard.integer(forKey: "tab")
    @State private var path: [StoreApp] = []
    /// `-openApp Subscriptions` opens the subscriptions page instead, for screenshots.
    @State private var showsSubscriptions = false
    @Environment(Dashboard.self) private var dashboard

    var body: some View {
        // The dock shows symbols only; the names stay for VoiceOver.
        TabView(selection: $tab) {
            Tab(value: 0) {
                NavigationStack(path: $path) {
                    OverviewView().navigationDestination(for: StoreApp.self) { AppDetailView(app: $0) }
                        #if DEBUG
                        .navigationDestination(isPresented: $showsSubscriptions) { SubscriptionsView() }
                        #endif
                }
            } label: {
                Label("Overview", systemImage: "chart.bar.xaxis").labelStyle(.iconOnly)
            }
            Tab(value: 1) {
                NavigationStack { StoreView() }
            } label: {
                Label("Store", systemImage: "bag").labelStyle(.iconOnly)
            }
            Tab(value: 2) {
                NavigationStack { ExploreView() }
            } label: {
                Label("Explore", systemImage: "chart.xyaxis.line").labelStyle(.iconOnly)
            }
            Tab(value: 3) {
                NavigationStack { SettingsView() }
            } label: {
                Label("Settings", systemImage: "wrench.adjustable").labelStyle(.iconOnly)
            }
        }
        #if DEBUG
        // A launch argument `-openApp Moss` opens that app's page, for screenshots.
        .onChange(of: dashboard.figures.apps) { _, apps in
            if UserDefaults.standard.string(forKey: "openApp") == "Subscriptions", !apps.isEmpty { showsSubscriptions = true }
            if path.isEmpty, let name = UserDefaults.standard.string(forKey: "openApp"),
               let app = apps.first(where: { $0.name.hasPrefix(name) }) { path = [app] }
        }
        #endif
    }
}
