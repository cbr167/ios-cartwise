import Foundation

struct ShoppingItem: Codable, Equatable, Identifiable {
    static let quickItemName = "Quick item"

    let id: UUID
    var name: String?
    var notes: String?
    var quantity: Int
    var unitPriceCents: Int?
    var isInCart: Bool

    var displayName: String { name ?? Self.quickItemName }
    var lineTotal: Int? { unitPriceCents.map { $0 * quantity } }
}

struct ShoppingTrip: Codable, Equatable, Identifiable {
    let id: UUID
    let startedAt: Date
    var store: String?
    var budgetCents: Int
    var finishedAt: Date?
    var checkoutTotalCents: Int?
    var items: [ShoppingItem]

    var hasBudget: Bool { budgetCents > 0 }
    var isReceiptOnly: Bool { finishedAt != nil && !hasBudget && items.isEmpty && checkoutTotalCents != nil }
    var displayName: String { store ?? (isReceiptOnly ? "Grocery expense" : "Grocery trip") }
    var date: Date { finishedAt ?? startedAt }
    var planned: [ShoppingItem] { items.filter { !$0.isInCart } }
    var purchased: [ShoppingItem] { items.filter(\.isInCart) }
    var subtotal: Int { purchased.reduce(0) { $0 + ($1.lineTotal ?? 0) } }
    var remaining: Int { budgetCents - subtotal }
    var missingPriceCount: Int { purchased.count { $0.unitPriceCents == nil } }
    var progress: Double { hasBudget ? min(1, Double(subtotal) / Double(budgetCents)) : 0 }

    var budgetStatus: BudgetStatus {
        guard hasBudget else { return .unbudgeted }
        if remaining < 0 { return .over }
        if remaining == 0 { return .atLimit }
        return subtotal * 10 >= budgetCents * 9 ? .nearLimit : .onTrack
    }
}

enum BudgetStatus: Equatable {
    case unbudgeted, onTrack, nearLimit, atLimit, over
}

struct ItemDraft {
    var name = ""
    var notes = ""
    var quantity = 1
    var unitPriceCents: Int?
    var isInCart: Bool

    init(item: ShoppingItem? = nil, inCart: Bool = false) {
        name = item?.name ?? ""
        notes = item?.notes ?? ""
        quantity = item?.quantity ?? 1
        unitPriceCents = item?.unitPriceCents
        isInCart = item?.isInCart ?? inCart
    }

    var canSave: Bool {
        isInCart || !name.trimmingCharacters(in: .whitespacesAndNewlines).isEmpty
    }

    func makeItem(id: UUID) throws -> ShoppingItem {
        guard canSave else { throw LedgerError.missingName }
        guard (1...99).contains(quantity),
              unitPriceCents.map({ (1...Money.maximumCents).contains($0) }) ?? true
        else { throw LedgerError.invalidAmount }

        return ShoppingItem(
            id: id,
            name: name.cleaned(maxLength: 80),
            notes: notes.cleaned(maxLength: 160),
            quantity: quantity,
            unitPriceCents: unitPriceCents,
            isInCart: isInCart
        )
    }
}

struct SavedStoreList: Codable, Equatable, Identifiable {
    let name: String
    let items: [TemplateItem]

    var id: String { Self.key(for: name) }

    init?(trip: ShoppingTrip) {
        guard let store = trip.store else { return nil }
        let items = trip.items.compactMap(TemplateItem.init)
        guard !items.isEmpty else { return nil }
        name = store
        self.items = items
    }

    static func key(for name: String) -> String {
        (name.cleaned(maxLength: 40) ?? "")
            .replacingOccurrences(of: "’", with: "'")
            .folding(options: [.caseInsensitive, .diacriticInsensitive, .widthInsensitive],
                     locale: Locale(identifier: "en_US_POSIX"))
            .split(whereSeparator: \.isWhitespace)
            .joined(separator: " ")
    }

    struct TemplateItem: Codable, Equatable {
        let name: String
        let notes: String?
        let quantity: Int

        init?(_ item: ShoppingItem) {
            guard let name = item.name?.cleaned(maxLength: 80),
                  name != ShoppingItem.quickItemName else { return nil }
            self.name = name
            notes = item.notes
            quantity = item.quantity
        }

        func makeItem() -> ShoppingItem {
            ShoppingItem(id: UUID(), name: name, notes: notes, quantity: quantity,
                         unitPriceCents: nil, isInCart: false)
        }
    }
}

struct ShoppingLedger: Codable, Equatable {
    private static let currentSchemaVersion = 2
    let schemaVersion: Int
    private(set) var activeTrip: ShoppingTrip?
    private(set) var pausedTrips: [ShoppingTrip] = []
    private(set) var history: [ShoppingTrip] = []
    private(set) var lastBudgetCents: Int?
    private var storeLists: [String: SavedStoreList] = [:]

    init() {
        schemaVersion = Self.currentSchemaVersion
    }

    private enum CodingKeys: String, CodingKey {
        case schemaVersion, activeTrip, pausedTrips, history, lastBudgetCents, storeLists
    }

    init(from decoder: any Decoder) throws {
        let values = try decoder.container(keyedBy: CodingKeys.self)
        let previousVersion = try values.decode(Int.self, forKey: .schemaVersion)
        guard (1...Self.currentSchemaVersion).contains(previousVersion) else { throw LedgerError.unsupportedData }
        schemaVersion = Self.currentSchemaVersion
        activeTrip = try values.decodeIfPresent(ShoppingTrip.self, forKey: .activeTrip)
        history = try values.decode([ShoppingTrip].self, forKey: .history)
        lastBudgetCents = try values.decodeIfPresent(Int.self, forKey: .lastBudgetCents)

        if previousVersion == 1 {
            for trip in history.sorted(by: { $0.date > $1.date }) {
                guard let savedList = SavedStoreList(trip: trip), storeLists[savedList.id] == nil else { continue }
                storeLists[savedList.id] = savedList
            }
        } else {
            pausedTrips = try values.decode([ShoppingTrip].self, forKey: .pausedTrips)
            storeLists = try values.decode([String: SavedStoreList].self, forKey: .storeLists)
        }
    }

    var savedStores: [String] {
        storeLists.values.map(\.name).sorted { $0.localizedStandardCompare($1) == .orderedAscending }
    }

    var hasShoppingData: Bool {
        activeTrip != nil || !pausedTrips.isEmpty || !history.isEmpty || lastBudgetCents != nil || !storeLists.isEmpty
    }

    func savedList(for store: String) -> SavedStoreList? { storeLists[SavedStoreList.key(for: store)] }

    mutating func start(
        budget: Int?, store: String, useSavedList: Bool = true,
        pausingActiveTrip: Bool = false, now: Date = .now
    ) throws {
        guard activeTrip == nil || pausingActiveTrip else { throw LedgerError.tripAlreadyActive }
        if let budget, !(1...Money.maximumCents).contains(budget) { throw LedgerError.invalidAmount }
        if let current = activeTrip {
            pausedTrips.insert(current, at: 0)
        }
        let items = useSavedList ? savedList(for: store)?.items.map { $0.makeItem() } ?? [] : []
        activeTrip = ShoppingTrip(
            id: UUID(), startedAt: now, store: store.cleaned(maxLength: 40), budgetCents: budget ?? 0,
            finishedAt: nil, checkoutTotalCents: nil, items: items
        )
        lastBudgetCents = budget
    }

    mutating func pause(_ tripID: UUID) throws {
        guard let trip = activeTrip, trip.id == tripID else { throw LedgerError.tripUnavailable }
        pausedTrips.insert(trip, at: 0)
        activeTrip = nil
    }

    mutating func resume(_ tripID: UUID) throws {
        guard let index = pausedTrips.firstIndex(where: { $0.id == tripID }) else {
            throw LedgerError.tripUnavailable
        }
        let trip = pausedTrips.remove(at: index)
        if let current = activeTrip {
            pausedTrips.insert(current, at: 0)
        }
        activeTrip = trip
    }

    mutating func deletePausedTrip(_ tripID: UUID) throws {
        guard let index = pausedTrips.firstIndex(where: { $0.id == tripID }) else {
            throw LedgerError.tripUnavailable
        }
        pausedTrips.remove(at: index)
    }

    mutating func save(_ draft: ItemDraft, itemID: UUID?, tripID: UUID, location: TripLocation = .active) throws {
        try editTrip(tripID, location: location) { trip in
            if let itemID {
                guard let index = trip.items.firstIndex(where: { $0.id == itemID }) else {
                    throw LedgerError.itemUnavailable
                }
                trip.items[index] = try draft.makeItem(id: itemID)
            } else {
                trip.items.append(try draft.makeItem(id: UUID()))
            }
        }
    }

    mutating func setInCart(_ inCart: Bool, itemID: UUID, tripID: UUID, price: Int? = nil) throws {
        try editTrip(tripID) { trip in
            guard let index = trip.items.firstIndex(where: { $0.id == itemID }) else {
                throw LedgerError.itemUnavailable
            }
            if let price {
                guard (1...Money.maximumCents).contains(price) else { throw LedgerError.invalidAmount }
                trip.items[index].unitPriceCents = price
            }
            if !inCart && trip.items[index].name == nil { trip.items[index].name = ShoppingItem.quickItemName }
            trip.items[index].isInCart = inCart
        }
    }

    mutating func remove(itemID: UUID, tripID: UUID, location: TripLocation = .active) throws -> RemovedItem {
        try editTrip(tripID, location: location) { trip in
            guard let index = trip.items.firstIndex(where: { $0.id == itemID }) else {
                throw LedgerError.itemUnavailable
            }
            let item = trip.items.remove(at: index)
            return RemovedItem(tripID: trip.id, item: item, index: index)
        }
    }

    mutating func undo(_ removal: RemovedItem) throws {
        try editTrip(removal.tripID) { trip in
            guard !trip.items.contains(where: { $0.id == removal.item.id }) else { return }
            trip.items.insert(removal.item, at: min(removal.index, trip.items.count))
        }
    }

    mutating func finish(tripID: UUID, checkoutTotal: Int?, rememberList: Bool = true, now: Date = .now) throws {
        guard var trip = activeTrip, trip.id == tripID else { throw LedgerError.tripUnavailable }
        if let checkoutTotal, !(0...Money.maximumCents).contains(checkoutTotal) {
            throw LedgerError.invalidAmount
        }
        if !trip.hasBudget && trip.items.isEmpty && (checkoutTotal ?? 0) <= 0 {
            throw LedgerError.invalidAmount
        }
        trip.finishedAt = max(now, trip.startedAt)
        trip.checkoutTotalCents = checkoutTotal
        history.append(trip)
        if rememberList, let savedList = SavedStoreList(trip: trip) {
            storeLists[savedList.id] = savedList
        }
        activeTrip = nil
    }

    mutating func logExpense(amount: Int, store: String, date: Date) throws {
        guard (1...Money.maximumCents).contains(amount) else { throw LedgerError.invalidAmount }
        history.append(ShoppingTrip(
            id: UUID(), startedAt: date, store: store.cleaned(maxLength: 40), budgetCents: 0,
            finishedAt: date, checkoutTotalCents: amount, items: []
        ))
    }

    mutating func updateHistory(tripID: UUID, store: String, date: Date, budget: Int, checkoutTotal: Int?) throws {
        guard (0...Money.maximumCents).contains(budget),
              checkoutTotal.map({ (0...Money.maximumCents).contains($0) }) ?? true
        else { throw LedgerError.invalidAmount }
        try editTrip(tripID, location: .history) { trip in
            if trip.isReceiptOnly && (checkoutTotal ?? 0) <= 0 { throw LedgerError.invalidAmount }
            if trip.items.isEmpty && budget == 0 && checkoutTotal == nil { throw LedgerError.invalidAmount }
            trip.store = store.cleaned(maxLength: 40)
            trip.finishedAt = date
            trip.budgetCents = budget
            trip.checkoutTotalCents = checkoutTotal
        }
    }

    mutating func deleteHistory(_ tripID: UUID) throws {
        guard let index = history.firstIndex(where: { $0.id == tripID }) else { throw LedgerError.tripUnavailable }
        history.remove(at: index)
    }

    mutating func discardTrip(_ tripID: UUID) throws {
        guard activeTrip?.id == tripID else { throw LedgerError.tripUnavailable }
        activeTrip = nil
    }

    func validate() throws {
        guard schemaVersion == Self.currentSchemaVersion else { throw LedgerError.unsupportedData }
        let openTrips = pausedTrips + (activeTrip.map { [$0] } ?? [])
        let trips = history + openTrips
        guard Set(trips.map(\.id)).count == trips.count,
              openTrips.allSatisfy({ $0.finishedAt == nil && $0.checkoutTotalCents == nil }),
              history.allSatisfy({ $0.finishedAt != nil }),
              lastBudgetCents.map({ (1...Money.maximumCents).contains($0) }) ?? true,
              storeLists.allSatisfy({ key, list in
                  !key.isEmpty && key == list.id && !list.items.isEmpty
                      && list.items.allSatisfy { !$0.name.isEmpty && (1...99).contains($0.quantity) }
              }),
              trips.allSatisfy({ trip in
                  (0...Money.maximumCents).contains(trip.budgetCents)
                      && (trip.checkoutTotalCents.map { (0...Money.maximumCents).contains($0) } ?? true)
                      && Set(trip.items.map(\.id)).count == trip.items.count
                      && trip.items.allSatisfy { item in
                          (1...99).contains(item.quantity)
                              && (item.unitPriceCents.map { (1...Money.maximumCents).contains($0) } ?? true)
                      }
              })
        else { throw LedgerError.unsupportedData }
    }

    private mutating func editTrip<Result>(
        _ id: UUID,
        location: TripLocation = .active,
        _ change: (inout ShoppingTrip) throws -> Result
    ) throws -> Result {
        switch location {
        case .active:
            guard var trip = activeTrip, trip.id == id else { throw LedgerError.tripUnavailable }
            let result = try change(&trip)
            activeTrip = trip
            return result
        case .history:
            guard let index = history.firstIndex(where: { $0.id == id }) else { throw LedgerError.tripUnavailable }
            return try change(&history[index])
        }
    }
}

enum TripLocation {
    case active, history
}

struct RemovedItem {
    let tripID: UUID
    let item: ShoppingItem
    let index: Int
}

enum LedgerError: LocalizedError, Equatable {
    case invalidAmount, missingName, tripAlreadyActive, tripUnavailable
    case itemUnavailable, unsupportedData

    var errorDescription: String? {
        switch self {
        case .invalidAmount: "Enter a valid amount or quantity."
        case .missingName: "Enter a name for the shopping list."
        case .tripAlreadyActive: "You already have an active trip."
        case .tripUnavailable: "This trip is no longer available."
        case .itemUnavailable: "This item is no longer on the list."
        case .unsupportedData: "The saved data could not be opened."
        }
    }
}

private extension String {
    func cleaned(maxLength: Int) -> String? {
        let cleaned = String(trimmingCharacters(in: .whitespacesAndNewlines).prefix(maxLength))
        return cleaned.isEmpty ? nil : cleaned
    }
}
