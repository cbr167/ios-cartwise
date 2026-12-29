import SwiftUI

struct ShopView: View {
    let onLogExpense: () -> Void
    @Environment(ShoppingStore.self) private var store
    @State private var sheet: ShopSheet?
    @State private var tripToDiscard: ShoppingTrip?

    private enum ShopSheet: Identifiable {
        case start, settings, paused
        case add(UUID)
        case edit(UUID, ShoppingItem)
        case check(UUID, ShoppingItem)
        case finish(ShoppingTrip)

        var id: String {
            switch self {
            case .start: "start"
            case .settings: "settings"
            case .paused: "paused"
            case .add(let trip): "add-\(trip)"
            case .edit(_, let item): "edit-\(item.id)"
            case .check(_, let item): "check-\(item.id)"
            case .finish(let trip): "finish-\(trip.id)"
            }
        }
    }

    var body: some View {
        ZStack {
            if let trip = store.ledger.activeTrip {
                activeTrip(trip)
            } else {
                welcome
            }
        }
        .navigationTitle("Cartwise")
        .toolbar {
            ToolbarItem(placement: .primaryAction) {
                Menu {
                    if let trip = store.ledger.activeTrip {
                        Button("Finish trip", systemImage: "checkmark") { present(.finish(trip)) }
                        Button("Save for later", systemImage: "pause.circle") { store.pause(trip.id) }
                        Button("Start another trip", systemImage: "cart.badge.plus") { present(.start) }
                        Button("Discard trip", systemImage: "trash", role: .destructive) {
                            tripToDiscard = trip
                        }
                    }
                    if !store.ledger.pausedTrips.isEmpty {
                        Button("Paused trips", systemImage: "tray") { present(.paused) }
                    }
                    Button("Settings", systemImage: "gearshape") { present(.settings) }
                } label: {
                    Label("Shopping options", systemImage: "ellipsis.circle")
                }
            }
        }
        .sheet(item: $sheet, onDismiss: { store.errorMessage = nil }) { selection in
            NavigationStack {
                switch selection {
                case .start:
                    StartTripView(
                        lastBudgetCents: store.ledger.lastBudgetCents,
                        pausingActiveTrip: store.ledger.activeTrip != nil
                    )
                case .settings: SettingsView()
                case .paused: PausedTripsView()
                case .add(let tripID): ItemEditorView(tripID: tripID)
                case .edit(let tripID, let item): ItemEditorView(tripID: tripID, item: item)
                case .check(let tripID, let item): CheckItemView(tripID: tripID, item: item)
                case .finish(let trip): FinishTripView(trip: trip)
                }
            }
        }
        .confirmationDialog(
            "Discard this unfinished trip?", isPresented: confirmsDiscard, titleVisibility: .visible,
            presenting: tripToDiscard
        ) { trip in
            Button("Discard trip", role: .destructive) {
                store.discardTrip(trip.id)
            }
        } message: { trip in
            Text("This removes the unfinished trip for \(trip.displayName).")
        }
        .alert("Shopping changes", isPresented: showsError) {
            Button("OK") { store.errorMessage = nil }
        } message: {
            Text(store.errorMessage ?? "")
        }
    }

    private var confirmsDiscard: Binding<Bool> {
        Binding(get: { tripToDiscard != nil }, set: { if !$0 { tripToDiscard = nil } })
    }

    private var showsError: Binding<Bool> {
        Binding(
            get: { sheet == nil && store.errorMessage != nil },
            set: { if !$0 { store.errorMessage = nil } }
        )
    }

    private var welcome: some View {
        ScrollView {
            VStack(alignment: .leading, spacing: 18) {
                Image(systemName: "cart.fill")
                    .font(.system(size: 32, weight: .semibold))
                    .foregroundStyle(Color.accentColor)
                    .padding(14)
                    .background(Color.accentColor.opacity(0.14), in: RoundedRectangle(cornerRadius: 16))
                    .accessibilityHidden(true)
                Text("See what’s left before checkout")
                    .font(.system(.largeTitle, design: .rounded, weight: .bold))
                    .accessibilityAddTraits(.isHeader)
                Text("Track prices as you shop or log a receipt after checkout.")
                    .foregroundStyle(.secondary)
                Button {
                    present(.start)
                } label: {
                    Label("Start shopping", systemImage: "cart")
                        .frame(maxWidth: .infinity, minHeight: 32)
                }
                .buttonStyle(.borderedProminent)
                .padding(.top, 4)
                Button(action: onLogExpense) {
                    Label("Log expense", systemImage: "receipt")
                        .frame(maxWidth: .infinity, minHeight: 32)
                }
                .buttonStyle(.bordered)
                if !store.ledger.pausedTrips.isEmpty {
                    Button {
                        present(.paused)
                    } label: {
                        Label("Paused trips (\(store.ledger.pausedTrips.count))", systemImage: "tray")
                            .frame(maxWidth: .infinity, minHeight: 32)
                    }
                    .buttonStyle(.bordered)
                }
            }
            .padding(24)
            .frame(maxWidth: 520, alignment: .leading)
            .background(Color.accentColor.opacity(0.08), in: RoundedRectangle(cornerRadius: 24))
            .frame(maxWidth: .infinity)
            .padding(20)
        }
    }

    private func activeTrip(_ trip: ShoppingTrip) -> some View {
        List {
            Section {
                BudgetCard(trip: trip)
                    .listRowInsets(EdgeInsets())
                    .listRowBackground(Color.clear)
            } header: {
                Text(trip.displayName)
            }

            itemSection("To buy", items: trip.planned, trip: trip, empty: "Add what you plan to pick up.")
            itemSection("In cart", items: trip.purchased, trip: trip, empty: "Items you check off appear here.")

            if !trip.items.isEmpty {
                Section {
                    Button("Finish trip", systemImage: "checkmark") { present(.finish(trip)) }
                }
            }
        }
        .cartwiseListStyle()
        .safeAreaInset(edge: .bottom) {
            VStack(spacing: 10) {
                if let removal = store.removal, removal.tripID == trip.id {
                    HStack {
                        Text("Removed \(removal.item.displayName)")
                            .font(.subheadline)
                            .frame(maxWidth: .infinity, alignment: .leading)
                        Button("Undo") { store.undoRemoval() }
                        Button { store.dismissUndo() } label: {
                            Image(systemName: "xmark")
                        }
                        .accessibilityLabel("Dismiss undo")
                        .padding(.leading, 4)
                    }
                }
                Button {
                    present(.add(trip.id))
                } label: {
                    Label("Add item", systemImage: "plus")
                        .frame(maxWidth: .infinity, minHeight: 32)
                }
                .buttonStyle(.borderedProminent)
            }
            .padding(.horizontal, 20)
            .padding(.vertical, 10)
            .background(.regularMaterial)
        }
    }

    private func itemSection(
        _ title: String, items: [ShoppingItem], trip: ShoppingTrip, empty: String
    ) -> some View {
        Section {
            if items.isEmpty {
                Text(empty).font(.subheadline).foregroundStyle(.secondary)
            }
            ForEach(items) { item in
                itemRow(item, trip: trip)
            }
        } header: {
            Text(title)
        }
    }

    private func itemRow(_ item: ShoppingItem, trip: ShoppingTrip) -> some View {
        HStack(spacing: 8) {
            Button {
                if !item.isInCart, item.unitPriceCents == nil {
                    present(.check(trip.id, item))
                } else {
                    store.mark(item.id, tripID: trip.id, inCart: !item.isInCart)
                }
            } label: {
                Image(systemName: item.isInCart ? "checkmark.circle.fill" : "circle")
                    .font(.title2)
                    .foregroundStyle(item.isInCart ? Color.accentColor : Color.secondary)
                    .frame(minWidth: 44, minHeight: 44)
                    .contentShape(Rectangle())
            }
            .buttonStyle(.borderless)
            .accessibilityLabel(item.isInCart ? "Put back \(item.displayName)" : "Add \(item.displayName) to cart")

            Button {
                present(.edit(trip.id, item))
            } label: {
                HStack(alignment: .firstTextBaseline) {
                    ItemSummary(item: item)
                    Spacer(minLength: 12)
                    if let total = item.lineTotal {
                        Text(Money.display(total)).font(.subheadline.weight(.semibold)).monospacedDigit()
                    }
                }
                .frame(maxWidth: .infinity, minHeight: 44, alignment: .leading)
                .contentShape(Rectangle())
            }
            .foregroundStyle(.primary)
            .buttonStyle(.borderless)
            .accessibilityHint("Edits the item")
            .accessibilityAction(named: "Remove item") { store.remove(item.id, tripID: trip.id) }
        }
        .swipeActions(edge: .trailing, allowsFullSwipe: false) {
            Button(role: .destructive) {
                store.remove(item.id, tripID: trip.id)
            } label: {
                Label("Remove", systemImage: "trash")
            }
        }
    }

    private func present(_ selection: ShopSheet) {
        store.errorMessage = nil
        sheet = selection
    }
}

private struct PausedTripsView: View {
    @Environment(ShoppingStore.self) private var store
    @Environment(\.dismiss) private var dismiss
    @State private var tripToDelete: ShoppingTrip?

    var body: some View {
        List {
            Section {
                ForEach(store.ledger.pausedTrips) { trip in
                    Button {
                        if store.resume(trip.id) { dismiss() }
                    } label: {
                        HStack {
                            VStack(alignment: .leading, spacing: 4) {
                                Text(trip.displayName).font(.headline).foregroundStyle(.primary)
                                Text("\(trip.items.count) items · \(trip.startedAt.formatted(date: .abbreviated, time: .shortened))")
                                    .font(.footnote)
                                    .foregroundStyle(.secondary)
                            }
                            Spacer()
                            Text("Resume").font(.subheadline.weight(.semibold))
                        }
                    }
                    .swipeActions(allowsFullSwipe: false) {
                        Button("Delete trip", systemImage: "trash", role: .destructive) {
                            tripToDelete = trip
                        }
                    }
                    .accessibilityAction(named: "Delete trip") { tripToDelete = trip }
                }
                if store.ledger.pausedTrips.isEmpty {
                    Text("No paused trips").foregroundStyle(.secondary)
                }
            } footer: {
                if let active = store.ledger.activeTrip {
                    Text("Resuming another trip saves your \(active.displayName) trip for later.")
                }
            }
            ErrorNote()
        }
        .cartwiseListStyle()
        .navigationTitle("Paused trips")
        .toolbar {
            ToolbarItem(placement: .cancellationAction) {
                Button("Done") { dismiss() }
            }
        }
        .alert("Delete paused trip?", isPresented: confirmsDeletion, presenting: tripToDelete) { trip in
            Button("Delete trip", role: .destructive) { store.deletePausedTrip(trip.id) }
            Button("Cancel", role: .cancel) {}
        } message: { trip in
            Text("This removes the unfinished trip for \(trip.displayName).")
        }
    }

    private var confirmsDeletion: Binding<Bool> {
        Binding(get: { tripToDelete != nil }, set: { if !$0 { tripToDelete = nil } })
    }
}
