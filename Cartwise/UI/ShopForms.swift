import SwiftUI

struct StartTripView: View {
    @Environment(ShoppingStore.self) private var store
    @Environment(\.dismiss) private var dismiss
    @Environment(\.locale) private var locale
    @State private var budget = ""
    @State private var selectedStore = StoreChoice.none
    @State private var otherStore = ""
    @State private var useSavedList = true
    let lastBudgetCents: Int?
    let pausingActiveTrip: Bool

    private enum StoreChoice: Hashable {
        case none, named(String), custom
    }

    private var storeOptions: [String] {
        let presets = ["Costco", "Fry’s", "Walmart"]
        let presetKeys = Set(presets.map(SavedStoreList.key))
        return presets + store.ledger.savedStores.filter { !presetKeys.contains(SavedStoreList.key(for: $0)) }
    }

    private var storeName: String {
        switch selectedStore {
        case .none: ""
        case .named(let name): name
        case .custom: otherStore
        }
    }

    private var amount: Int? {
        Money.parse(budget, locale: locale).flatMap { $0 > 0 ? $0 : nil }
    }

    var body: some View {
        Form {
            Section("Trip budget · Optional") {
                TextField("Amount in USD", text: $budget, prompt: Text("100.00"))
                    .moneyKeyboard()
                if !budget.isEmpty && amount == nil {
                    Text("Enter a positive amount with up to two decimal places.")
                        .font(.footnote)
                        .foregroundStyle(.secondary)
                }
            }
            Section("Store · Optional") {
                Picker("Store", selection: $selectedStore) {
                    Text("None").tag(StoreChoice.none)
                    ForEach(storeOptions, id: \.self) { Text($0).tag(StoreChoice.named($0)) }
                    Text("Other…").tag(StoreChoice.custom)
                }
                if selectedStore == .custom {
                    TextField("Store name", text: $otherStore)
                }
            }
            if let list = store.ledger.savedList(for: storeName) {
                Section {
                    Toggle("Use saved list", isOn: $useSavedList)
                } footer: {
                    Text(list.items.count == 1
                         ? "Bring over 1 unchecked item with a blank price."
                         : "Bring over \(list.items.count) unchecked items with blank prices.")
                }
            }
            if pausingActiveTrip, let current = store.ledger.activeTrip {
                Section {
                    Label("Your \(current.displayName) trip will be saved for later.", systemImage: "pause.circle")
                        .foregroundStyle(.secondary)
                }
            }
            ErrorNote()
        }
        .navigationTitle("Start a trip")
        .toolbar {
            ToolbarItem(placement: .cancellationAction) {
                Button("Cancel", role: .cancel) { dismiss() }
            }
            ToolbarItem(placement: .confirmationAction) {
                Button("Start") {
                    if store.start(
                        budget: amount, store: storeName, useSavedList: useSavedList,
                        pausingActiveTrip: pausingActiveTrip
                    ) {
                        dismiss()
                    }
                }
                .disabled(!budget.isEmpty && amount == nil)
            }
        }
        .onAppear {
            if budget.isEmpty, let lastBudgetCents {
                budget = Money.input(lastBudgetCents, locale: locale)
            }
        }
        .onChange(of: SavedStoreList.key(for: storeName)) { _, _ in useSavedList = true }
    }
}

struct ItemEditorView: View {
    @Environment(ShoppingStore.self) private var store
    @Environment(\.dismiss) private var dismiss
    @FocusState private var typingDetails: Bool
    @State private var draft: ItemDraft
    @State private var cents: Int
    @State private var showPrice: Bool
    let tripID: UUID
    let item: ShoppingItem?
    let location: TripLocation

    init(tripID: UUID, item: ShoppingItem? = nil, location: TripLocation = .active) {
        self.tripID = tripID
        self.item = item
        self.location = location
        _draft = State(initialValue: ItemDraft(item: item, inCart: location == .history))
        _cents = State(initialValue: item?.unitPriceCents ?? 0)
        _showPrice = State(initialValue: item?.isInCart ?? (location == .history))
    }

    var body: some View {
        ScrollView {
            VStack(alignment: .leading, spacing: 16) {
                if item == nil {
                    Picker("Add to", selection: $draft.isInCart) {
                        Text(location == .history ? "Not purchased" : "To buy").tag(false)
                        Text(location == .history ? "Purchased" : "In cart").tag(true)
                    }
                    .pickerStyle(.segmented)
                    .onChange(of: draft.isInCart) { _, isInCart in
                        showPrice = isInCart
                        typingDetails = false
                    }
                } else {
                    Toggle(location == .history ? "Purchased" : "In cart", isOn: $draft.isInCart)
                }

                if location == .active, draft.isInCart, item == nil {
                    DisclosureGroup("Item name and notes") { itemFields }
                } else {
                    itemFields
                }

                QuantityControl(quantity: $draft.quantity)
                DisclosureGroup(isExpanded: $showPrice) {
                    VStack(spacing: 12) {
                        Text(Money.display(cents))
                            .font(.title.monospacedDigit().bold())
                            .accessibilityLabel("Unit price \(Money.display(cents))")
                        CentsKeypad(cents: $cents)
                        if cents > 0 {
                            Button("Clear price") { cents = 0 }
                                .font(.footnote)
                        }
                    }
                    .padding(.top, 6)
                } label: {
                    Text(cents > 0 ? "Unit price · \(Money.display(cents))" : "Unit price · Optional")
                }

                if location == .active, item == nil, draft.isInCart, let subtotal = store.ledger.activeTrip?.subtotal {
                    LabeledContent("Current cart subtotal", value: Money.display(subtotal))
                        .font(.subheadline)
                }
                ErrorNote()

                Button(actionLabel) { save() }
                    .buttonStyle(.borderedProminent)
                    .controlSize(.large)
                    .disabled(!draft.canSave)
            }
            .padding(20)
            .frame(maxWidth: 520)
            .frame(maxWidth: .infinity)
        }
        .scrollDismissesKeyboard(.interactively)
        .navigationTitle(item == nil ? "Add item" : "Edit item")
        .toolbar {
            ToolbarItem(placement: .cancellationAction) {
                Button(item == nil ? "Done" : "Cancel") { dismiss() }
            }
        }
    }

    private var itemFields: some View {
        VStack(alignment: .leading, spacing: 10) {
            TextField(draft.isInCart ? "Item name (optional)" : "Item name", text: $draft.name)
                .textFieldStyle(.roundedBorder)
                .focused($typingDetails)
            TextField("Notes (optional)", text: $draft.notes)
                .textFieldStyle(.roundedBorder)
            if item == nil, !draft.isInCart {
                Text("Examples: brand, size, or target price.")
                    .font(.caption)
                    .foregroundStyle(.secondary)
            }
        }
    }

    private var actionLabel: String {
        if item != nil { return "Save changes" }
        if location == .history { return "Add item" }
        if !draft.isInCart { return "Add to list" }
        return cents > 0 ? "Add \(Money.display(cents * draft.quantity)) to cart" : "Add to cart"
    }

    private func save() {
        draft.unitPriceCents = cents > 0 ? cents : nil
        guard store.save(draft, itemID: item?.id, tripID: tripID, location: location) else { return }
        if location == .active, item == nil, draft.isInCart {
            draft = ItemDraft(inCart: true)
            cents = 0
            typingDetails = false
        } else {
            dismiss()
        }
    }
}

struct CheckItemView: View {
    @Environment(ShoppingStore.self) private var store
    @Environment(\.dismiss) private var dismiss
    @State private var cents = 0
    @State private var draft: ItemDraft
    let tripID: UUID
    let item: ShoppingItem

    init(tripID: UUID, item: ShoppingItem) {
        self.tripID = tripID
        self.item = item
        _draft = State(initialValue: ItemDraft(item: item))
    }

    var body: some View {
        ScrollView {
            VStack(spacing: 14) {
                Text(item.displayName).font(.headline)
                Text(Money.display(cents))
                    .font(.system(.largeTitle, design: .rounded, weight: .bold))
                    .monospacedDigit()
                    .accessibilityLabel("Unit price \(Money.display(cents))")
                QuantityControl(quantity: $draft.quantity)
                CentsKeypad(cents: $cents)
                ErrorNote()
                Button("Add \(Money.display(cents * draft.quantity))") { add() }
                    .buttonStyle(.borderedProminent)
                    .controlSize(.large)
                    .disabled(cents == 0)
                Button("Skip price for now") {
                    cents = 0
                    add()
                }
            }
            .padding(20)
            .frame(maxWidth: 480)
            .frame(maxWidth: .infinity)
        }
        .navigationTitle("Add to cart")
        .toolbar {
            ToolbarItem(placement: .cancellationAction) {
                Button("Cancel", role: .cancel) { dismiss() }
            }
        }
    }

    private func add() {
        draft.isInCart = true
        draft.unitPriceCents = cents > 0 ? cents : nil
        if store.save(draft, itemID: item.id, tripID: tripID) { dismiss() }
    }
}

struct FinishTripView: View {
    @Environment(ShoppingStore.self) private var store
    @Environment(\.dismiss) private var dismiss
    @Environment(\.locale) private var locale
    @State private var checkout = ""
    @State private var rememberList = true
    let trip: ShoppingTrip

    private var amount: Int? { Money.parse(checkout, locale: locale) }
    private var needsTotal: Bool { !trip.hasBudget && trip.items.isEmpty }

    var body: some View {
        Form {
            Section("Trip summary") {
                LabeledContent("Cart subtotal · Before tax", value: Money.display(trip.subtotal))
                if trip.hasBudget {
                    LabeledContent("Budget", value: Money.display(trip.budgetCents))
                }
                if trip.missingPriceCount > 0 {
                    Text("Some cart items have no price and aren’t included in the estimate.")
                        .font(.footnote)
                        .foregroundStyle(.secondary)
                }
            }
            Section {
                TextField("Amount in USD", text: $checkout, prompt: Text("0.00"))
                    .moneyKeyboard()
            } header: {
                Text(needsTotal ? "Amount paid" : "Actual checkout total · Optional")
            } footer: {
                Text("Enter the amount on your receipt, including tax and discounts.")
            }
            if let list = SavedStoreList(trip: trip) {
                Section {
                    Toggle("Remember list for \(list.name)", isOn: $rememberList)
                } footer: {
                    Text("Save the named items on this trip for your next visit.")
                }
            }
            ErrorNote()
        }
        .navigationTitle("Finish trip")
        .toolbar {
            ToolbarItem(placement: .cancellationAction) {
                Button("Cancel", role: .cancel) { dismiss() }
            }
            ToolbarItem(placement: .confirmationAction) {
                Button("Save trip") {
                    if store.finish(trip.id, checkoutTotal: amount, rememberList: rememberList) { dismiss() }
                }
                .disabled(needsTotal ? (amount ?? 0) <= 0 : !checkout.isEmpty && amount == nil)
            }
        }
    }
}
