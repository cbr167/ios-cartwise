import SwiftUI

@main
struct CartwiseApp: App {
    @State private var store = ShoppingStore()

    var body: some Scene {
        WindowGroup {
            Group {
                if store.isReady {
                    TabView {
                        NavigationStack { ShopView() }
                            .tabItem { Label("Shop", systemImage: "cart") }

                        NavigationStack { HistoryView() }
                            .tabItem { Label("History", systemImage: "clock") }
                    }
                } else if store.loadFailed {
                    ContentUnavailableView {
                        Label("Shopping data unavailable", systemImage: "externaldrive.badge.exclamationmark")
                    } description: {
                        Text("Cartwise couldn't open your saved trips. Your data has been kept.")
                    } actions: {
                        Button("Try again") { store.load() }
                            .buttonStyle(.borderedProminent)
                    }
                } else {
                    ProgressView("Opening Cartwise…")
                }
            }
            .environment(store)
            .tint(.accentColor)
            .task { store.load() }
        }
    }
}
