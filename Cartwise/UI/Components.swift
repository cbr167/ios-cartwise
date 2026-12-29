import SwiftUI

struct BudgetCard: View {
    let trip: ShoppingTrip

    private var statusText: String {
        switch trip.budgetStatus {
        case .unbudgeted: "No budget set"
        case .onTrack: "\(Money.display(trip.remaining)) left"
        case .nearLimit: "\(Money.display(trip.remaining)) left · Near budget"
        case .atLimit: "Budget reached · $0.00 left"
        case .over: "\(Money.display(-trip.remaining)) over budget"
        }
    }

    private var statusColor: Color {
        switch trip.budgetStatus {
        case .unbudgeted, .onTrack: .accentColor
        case .nearLimit, .atLimit: .orange
        case .over: .red
        }
    }

    var body: some View {
        VStack(alignment: .leading, spacing: 12) {
            Text("Cart subtotal · Before tax")
                .font(.subheadline)
                .foregroundStyle(.secondary)
            Text(Money.display(trip.subtotal))
                .font(.system(.largeTitle, design: .rounded, weight: .bold))
                .monospacedDigit()
            if trip.hasBudget {
                Text(statusText)
                    .font(.headline)
                    .foregroundStyle(statusColor)
                ProgressView(value: trip.progress)
                    .tint(statusColor)
                    .accessibilityLabel("Cart subtotal compared with budget")
                    .accessibilityValue(statusText)
                LabeledContent("Trip budget", value: Money.display(trip.budgetCents))
                    .font(.subheadline)
            }
            if trip.missingPriceCount > 0 {
                Label(
                    trip.missingPriceCount == 1
                        ? "1 cart item without a price"
                        : "\(trip.missingPriceCount) cart items without a price",
                    systemImage: "exclamationmark.circle"
                )
                .font(.footnote)
                .foregroundStyle(.secondary)
            }
        }
        .frame(maxWidth: .infinity, alignment: .leading)
        .padding(18)
        .background(Color.accentColor.opacity(0.10), in: RoundedRectangle(cornerRadius: 20))
    }
}

struct ItemSummary: View {
    let item: ShoppingItem

    var body: some View {
        VStack(alignment: .leading, spacing: 4) {
            Text(item.displayName).font(.headline)
            if let notes = item.notes {
                Text(notes)
                    .font(.subheadline)
                    .foregroundStyle(.secondary)
            }
            Text(priceSummary)
                .font(.caption)
                .foregroundStyle(.secondary)
        }
        .accessibilityElement(children: .combine)
    }

    private var priceSummary: String {
        guard let price = item.unitPriceCents else { return "Qty \(item.quantity) · No price" }
        return "Qty \(item.quantity) · \(Money.display(price)) each"
    }
}

struct QuantityControl: View {
    @Binding var quantity: Int

    var body: some View {
        Stepper(value: $quantity, in: 1...99) {
            LabeledContent("Quantity", value: quantity.formatted())
        }
        .accessibilityLabel("Quantity")
        .accessibilityValue(quantity.formatted())
    }
}

struct CentsKeypad: View {
    @Binding var cents: Int
    private let columns = Array(repeating: GridItem(.flexible(), spacing: 8), count: 3)
    private let keys: [Key] = (1...9).map(Key.digit) + [.spacer, .digit(0), .backspace]

    private enum Key: Hashable {
        case digit(Int), spacer, backspace
    }

    var body: some View {
        LazyVGrid(columns: columns, spacing: 8) {
            ForEach(keys, id: \.self) { key in
                switch key {
                case .digit(let digit):
                    keyButton {
                        cents = Money.appending(digit: digit, to: cents)
                    } label: {
                        Text(digit.formatted())
                    }
                case .backspace:
                    keyButton {
                        cents /= 10
                    } label: {
                        Image(systemName: "delete.left")
                    }
                    .accessibilityLabel("Delete digit")
                case .spacer:
                    Color.clear.frame(height: 46).accessibilityHidden(true)
                }
            }
        }
    }

    private func keyButton<LabelContent: View>(
        action: @escaping () -> Void,
        @ViewBuilder label: () -> LabelContent
    ) -> some View {
        Button(action: action) {
            label()
                .font(.title3.weight(.semibold))
                .frame(maxWidth: .infinity, minHeight: 46)
                .contentShape(Rectangle())
        }
        .buttonStyle(.plain)
        .background(.quaternary, in: RoundedRectangle(cornerRadius: 12))
    }
}

struct ErrorNote: View {
    @Environment(ShoppingStore.self) private var store

    var body: some View {
        if let message = store.errorMessage {
            Label(message, systemImage: "exclamationmark.circle")
                .font(.footnote)
                .foregroundStyle(.red)
        }
    }
}

extension View {
    @ViewBuilder
    func moneyKeyboard() -> some View {
        #if os(iOS)
        keyboardType(.decimalPad)
        #else
        self
        #endif
    }

    @ViewBuilder
    func cartwiseListStyle() -> some View {
        #if os(iOS)
        listStyle(.insetGrouped)
        #else
        listStyle(.inset)
        #endif
    }
}
