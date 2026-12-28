import SwiftUI

struct SettingsView: View {
    @Environment(ShoppingStore.self) private var store
    @Environment(\.dismiss) private var dismiss
    @State private var confirmDelete = false

    var body: some View {
        List {
            Section("Privacy") {
                NavigationLink("How Cartwise handles data") {
                    PrivacyView()
                }
                if let url = URL(string: "https://sites.google.com/view/cartwise-privacy/home") {
                    Link("Privacy policy", destination: url)
                }
            }

            Section("Shopping data") {
                Button("Delete shopping data", role: .destructive) {
                    confirmDelete = true
                }
                .disabled(!store.ledger.hasShoppingData)
            }
            ErrorNote()
        }
        .cartwiseListStyle()
        .navigationTitle("Settings")
        .toolbar {
            ToolbarItem(placement: .cancellationAction) {
                Button("Done") { dismiss() }
            }
        }
        .confirmationDialog("Delete all shopping data on this iPhone?", isPresented: $confirmDelete, titleVisibility: .visible) {
            Button("Delete shopping data", role: .destructive) { store.deleteShoppingData() }
        } message: {
            Text("This removes your current trip, paused trips, saved store lists, trip history, and most recent budget.")
        }
    }
}

private struct PrivacyView: View {
    var body: some View {
        List {
            Section("Shopping data") {
                Text("Cartwise stores your lists, notes, budgets, prices, and trip history on this device. The app works offline and uses no accounts, ads, or analytics.")
                Text("Cartwise does not send this shopping data to the developer. Your iPhone may include app data in a system backup or device transfer, depending on your settings.")
            }
            Section("Deleting shopping data") {
                Text("Use Delete shopping data in Cartwise Settings to clear the data on this iPhone. You can manage system backups in your iPhone settings.")
            }
        }
        .cartwiseListStyle()
        .navigationTitle("Privacy")
    }
}
