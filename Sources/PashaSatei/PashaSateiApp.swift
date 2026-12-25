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
            NetProfitDemoView(mode: mode)
        } else {
            ContentView()
        }
        #else
        ContentView()
        #endif
    }
}
