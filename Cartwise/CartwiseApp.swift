import SwiftUI

@main
struct CartwiseApp: App {
    @State private var store = ShoppingStore()

    private enum Tab { case shop, history }
    @State private var tab = Tab.shop
    @State private var selectedMonth: Date?
    @State private var showingExpense = false
    @State private var historyPath: [UUID] = []

    var body: some Scene {
        WindowGroup {
            Group {
                if store.isReady {
                    TabView(selection: $tab) {
                        NavigationStack { ShopView(onLogExpense: openExpense) }
                            .tabItem { Label("Shop", systemImage: "cart") }
                            .tag(Tab.shop)

                        NavigationStack(path: $historyPath) {
                            HistoryView(selectedMonth: $selectedMonth, onLogExpense: openExpense)
                        }
                        .tabItem { Label("History", systemImage: "clock") }
                        .tag(Tab.history)
                    }
                    .sheet(isPresented: $showingExpense, onDismiss: { store.errorMessage = nil }) {
                        NavigationStack {
                            HistoryEditor(trip: nil) { date in
                                selectedMonth = date
                                historyPath.removeAll()
                                tab = .history
                            }
                        }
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
    private func openExpense() {
        store.errorMessage = nil
        showingExpense = true
    }

}
