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
    /// The open tab. A launch argument `-tab 2` opens another one, for screenshots.
    @State private var tab = UserDefaults.standard.integer(forKey: "tab")

    var body: some View {
        // The dock shows symbols only; the names stay for VoiceOver.
        TabView(selection: $tab) {
            Tab(value: 0) {
                NavigationStack {
                    OverviewView().navigationDestination(for: StoreApp.self) { AppDetailView(app: $0) }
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
    }
}
