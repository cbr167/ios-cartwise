import SwiftUI

struct HistoryView: View {
    @Environment(ShoppingStore.self) private var store
    @Environment(\.calendar) private var calendar
    @Environment(\.timeZone) private var timeZone
    @State private var selectedMonth: Date?
    @AppStorage("historySortOrder") private var sortOrder = TripSortOrder.newest

    private var localCalendar: Calendar {
        var localCalendar = calendar
        localCalendar.timeZone = timeZone
        return localCalendar
    }

    var body: some View {
        let trips = store.ledger.history
        let month = MonthlyHistory.monthStart(
            for: selectedMonth ?? trips.map(\.date).max() ?? .now, calendar: localCalendar
        )
        let summary = MonthlyHistory(trips: trips, month: month, calendar: localCalendar)
        let months = MonthlyHistory.availableMonths(trips: trips, including: [.now, month], calendar: localCalendar)

        List {
            Section {
                monthCard(summary, month: month, months: months)
                    .listRowInsets(EdgeInsets())
                    .listRowBackground(Color.clear)
            }
            if summary.trips.isEmpty {
                ContentUnavailableView(
                    "No completed trips", systemImage: "clock",
                    description: Text(trips.isEmpty ? "Finish a shopping trip to see it here." : "There are no trips for this month.")
                )
                .listRowBackground(Color.clear)
            }
            ForEach(summary.days(order: sortOrder)) { day in
                Section {
                    ForEach(day.trips) { trip in
                        NavigationLink(value: trip.id) { tripRow(trip) }
                    }
                } header: {
                    Text(day.date, format: .dateTime.weekday(.wide).month(.abbreviated).day())
                }
            }
        }
        .cartwiseListStyle()
        .navigationTitle("History")
        .navigationDestination(for: UUID.self) { TripDetailView(tripID: $0) }
        .toolbar {
            ToolbarItem(placement: .primaryAction) {
                Menu {
                    Picker("Sort trips", selection: $sortOrder) {
                        ForEach(TripSortOrder.allCases) { order in Text(order.title).tag(order) }
                    }
                } label: {
                    Label("Sort trips", systemImage: "arrow.up.arrow.down")
                }
                .disabled(trips.isEmpty)
            }
        }
    }

    private func monthCard(_ summary: MonthlyHistory, month: Date, months: [Date]) -> some View {
        VStack(alignment: .leading, spacing: 12) {
            Menu {
                Picker("Month", selection: Binding(get: { month }, set: { selectedMonth = $0 })) {
                    ForEach(months, id: \.self) { date in
                        Text(date, format: .dateTime.month(.wide).year()).tag(date)
                    }
                }
            } label: {
                HStack(spacing: 8) {
                    Image(systemName: "calendar")
                    Text(month, format: .dateTime.month(.wide).year())
                    Image(systemName: "chevron.down").font(.caption.bold())
                }
                .font(.subheadline.weight(.semibold))
            }
            .accessibilityHint("Select a month")
            .buttonStyle(.borderless)
            .disabled(months.count == 1)

            VStack(alignment: .leading, spacing: 2) {
                Text(summary.hasEstimates ? "Monthly spending · Includes estimates" : "Monthly spending")
                    .font(.subheadline)
                    .foregroundStyle(.secondary)
                Text(Money.display(summary.totalCents))
                    .font(.system(.largeTitle, design: .rounded, weight: .bold).monospacedDigit())
                Text(summary.trips.count == 1 ? "1 completed trip" : "\(summary.trips.count) completed trips")
                    .font(.footnote)
                    .foregroundStyle(.secondary)
            }
            .accessibilityElement(children: .combine)

            if summary.hasEstimates {
                Divider()
                LabeledContent("Actual checkout totals", value: Money.display(summary.paidCents))
                LabeledContent("Estimated subtotals", value: Money.display(summary.estimatedCents))
                if summary.hasIncompleteEstimates {
                    Text("Trips with missing prices may be underestimated.")
                        .font(.caption)
                        .foregroundStyle(.secondary)
                }
            }
        }
        .font(.subheadline)
        .padding(20)
        .frame(maxWidth: .infinity, alignment: .leading)
        .background(Color.accentColor.opacity(0.1), in: RoundedRectangle(cornerRadius: 22))
    }

    private func tripRow(_ trip: ShoppingTrip) -> some View {
        HStack(alignment: .firstTextBaseline, spacing: 12) {
            VStack(alignment: .leading, spacing: 4) {
                Text(trip.displayName).font(.headline)
                Text(trip.date, format: .dateTime.hour().minute())
                    .font(.caption)
                    .foregroundStyle(.secondary)
            }
            Spacer(minLength: 0)
            VStack(alignment: .trailing, spacing: 4) {
                Text(Money.display(trip.checkoutTotalCents ?? trip.subtotal))
                    .font(.headline.monospacedDigit())
                Text(trip.checkoutTotalCents == nil ? "Estimated" : "Paid")
                    .font(.caption)
                    .foregroundStyle(.secondary)
            }
        }
        .padding(.vertical, 3)
        .accessibilityElement(children: .combine)
    }
}

private struct TripDetailView: View {
    @Environment(ShoppingStore.self) private var store
    @Environment(\.dismiss) private var dismiss
    @State private var editor: Editor?
    @State private var deletion: Deletion?
    let tripID: UUID

    private enum Editor: Identifiable {
        case trip(ShoppingTrip), addItem, item(ShoppingItem)

        var id: String {
            switch self {
            case .trip: "trip"
            case .addItem: "add"
            case .item(let item): item.id.uuidString
            }
        }
    }

    private enum Deletion {
        case trip, item(ShoppingItem)

        var title: String {
            switch self {
            case .trip: "Delete completed trip?"
            case .item(let item): "Delete \(item.displayName)?"
            }
        }
    }

    var body: some View {
        if let trip = store.ledger.history.first(where: { $0.id == tripID }) {
            List {
                Section("Trip summary") {
                    LabeledContent("Date") {
                        Text(trip.date, format: .dateTime.month(.abbreviated).day().year())
                    }
                    LabeledContent("Budget", value: Money.display(trip.budgetCents))
                    LabeledContent("Estimated subtotal", value: Money.display(trip.subtotal))
                    if let paid = trip.checkoutTotalCents {
                        LabeledContent("Paid", value: Money.display(paid))
                    }
                    if trip.missingPriceCount > 0 {
                        Text("The estimate excludes cart items without a price.")
                            .font(.footnote)
                            .foregroundStyle(.secondary)
                    }
                    Button("Edit trip", systemImage: "pencil") { present(.trip(trip)) }
                }
                itemSection("Purchased", items: trip.purchased)
                itemSection("Not purchased", items: trip.planned)
                Section {
                    Button("Add item", systemImage: "plus") { present(.addItem) }
                    Button("Delete trip", systemImage: "trash", role: .destructive) { deletion = .trip }
                }
                ErrorNote()
            }
            .cartwiseListStyle()
            .navigationTitle(trip.displayName)
            .sheet(item: $editor, onDismiss: { store.errorMessage = nil }) { editor in
                NavigationStack {
                    switch editor {
                    case .trip(let trip): EditHistoryTripView(trip: trip)
                    case .addItem: ItemEditorView(tripID: tripID, location: .history)
                    case .item(let item): ItemEditorView(tripID: tripID, item: item, location: .history)
                    }
                }
            }
            .alert(deletion?.title ?? "", isPresented: confirmsDeletion, presenting: deletion) { deletion in
                Button("Delete", role: .destructive) {
                    switch deletion {
                    case .trip:
                        if store.deleteHistory(tripID) { dismiss() }
                    case .item(let item):
                        store.removeHistoryItem(item.id, tripID: tripID)
                    }
                }
                Button("Cancel", role: .cancel) {}
            }
        }
    }

    private var confirmsDeletion: Binding<Bool> {
        Binding(get: { deletion != nil }, set: { if !$0 { deletion = nil } })
    }

    private func present(_ selection: Editor) {
        store.errorMessage = nil
        editor = selection
    }

    private func itemSection(_ title: String, items: [ShoppingItem]) -> some View {
        Section(title) {
            if items.isEmpty {
                Text("No items").foregroundStyle(.secondary)
            }
            ForEach(items) { item in
                Button {
                    present(.item(item))
                } label: {
                    HStack(alignment: .firstTextBaseline) {
                        ItemSummary(item: item)
                        Spacer(minLength: 12)
                        if let total = item.lineTotal {
                            Text(Money.display(total)).font(.subheadline.weight(.semibold)).monospacedDigit()
                        }
                        Image(systemName: "pencil").font(.footnote).foregroundStyle(.secondary)
                    }
                    .foregroundStyle(.primary)
                    .accessibilityElement(children: .combine)
                }
                .accessibilityHint("Edits the item")
                .accessibilityAction(named: "Delete item") { deletion = .item(item) }
                .swipeActions(allowsFullSwipe: false) {
                    Button("Delete item", systemImage: "trash", role: .destructive) {
                        deletion = .item(item)
                    }
                }
            }
        }
    }
}

private struct EditHistoryTripView: View {
    @Environment(ShoppingStore.self) private var store
    @Environment(\.dismiss) private var dismiss
    @Environment(\.locale) private var locale
    @State private var storeName: String
    @State private var date: Date
    @State private var budget = ""
    @State private var checkout = ""
    @State private var loadedAmounts = false
    let trip: ShoppingTrip

    init(trip: ShoppingTrip) {
        self.trip = trip
        _storeName = State(initialValue: trip.store ?? "")
        _date = State(initialValue: trip.date)
    }

    private var checkoutText: String { checkout.trimmingCharacters(in: .whitespacesAndNewlines) }
    private var checkoutAmount: Int? { Money.parse(checkoutText, locale: locale) }
    private var budgetAmount: Int? { Money.parse(budget, locale: locale).flatMap { $0 > 0 ? $0 : nil } }

    var body: some View {
        Form {
            Section("Trip details") {
                LabeledContent("Store") {
                    TextField("Optional", text: $storeName)
                        .multilineTextAlignment(.trailing)
                        .accessibilityLabel("Store name")
                }
                DatePicker("Trip date", selection: $date, displayedComponents: .date)
                LabeledContent("Budget") {
                    TextField("0.00", text: $budget)
                        .multilineTextAlignment(.trailing)
                        .moneyKeyboard()
                        .accessibilityLabel("Budget in USD")
                }
                if !budget.isEmpty, budgetAmount == nil {
                    Text("Enter a positive budget with up to two decimal places.")
                        .font(.footnote)
                        .foregroundStyle(.secondary)
                }
            }
            Section {
                TextField("Amount in USD", text: $checkout, prompt: Text("0.00")).moneyKeyboard()
            } header: {
                Text("Actual checkout total")
            } footer: {
                Text("Enter the receipt total. Leave this blank to use the estimated subtotal.")
            }
            ErrorNote()
        }
        .navigationTitle("Edit trip")
        .toolbar {
            ToolbarItem(placement: .cancellationAction) {
                Button("Cancel", role: .cancel) { dismiss() }
            }
            ToolbarItem(placement: .confirmationAction) {
                Button("Save") {
                    if let budgetAmount, store.updateHistory(
                        trip.id, store: storeName, date: date, budget: budgetAmount, checkoutTotal: checkoutAmount
                    ) { dismiss() }
                }
                .disabled(budgetAmount == nil || (!checkoutText.isEmpty && checkoutAmount == nil))
            }
        }
        .onAppear {
            guard !loadedAmounts else { return }
            budget = Money.input(trip.budgetCents, locale: locale)
            checkout = trip.checkoutTotalCents.map { Money.input($0, locale: locale) } ?? ""
            loadedAmounts = true
        }
    }
}
