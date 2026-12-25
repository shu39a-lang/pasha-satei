import SwiftUI

@main
struct PashaSateiApp: App {
    var body: some Scene {
        WindowGroup {
            root
        }
    }

    @ViewBuilder
    private var root: some View {
        #if DEBUG
        if let mode = UserDefaults.standard.string(forKey: "demo") {
            if mode == "paywall" {
                PaywallView().environmentObject(PurchaseStore.shared)
            } else if ["wait", "result", "compare", "picture"].contains(mode) {
                FlowDemoView(mode: mode)
            } else {
                NetProfitDemoView(mode: mode)
            }
        } else {
            ContentView()
        }
        #else
        ContentView()
        #endif
    }
}
