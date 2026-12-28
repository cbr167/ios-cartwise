import Foundation
import Testing
@testable import CartwiseCore

@Suite struct CartwiseCoreTests {
    @Test func groceryTotalsAndUndo() throws {
        var ledger = ShoppingLedger()
        try ledger.start(budget: 10_000, store: " Costco ")
        let id = try #require(ledger.activeTrip?.id)
        var eggs = ItemDraft(inCart: true)
        eggs.name = "Eggs"
        eggs.quantity = 2
        eggs.unitPriceCents = 499
        try ledger.save(eggs, itemID: nil, tripID: id)
        var rice = ItemDraft(inCart: true)
        rice.unitPriceCents = 1_250
        try ledger.save(rice, itemID: nil, tripID: id)

        #expect(ledger.activeTrip?.displayName == "Costco")
        #expect(ledger.activeTrip?.subtotal == 2_248)
        #expect(ledger.activeTrip?.remaining == 7_752)
        let riceID = try #require(ledger.activeTrip?.items.last?.id)
        let removed = try ledger.remove(itemID: riceID, tripID: id)
        #expect(ledger.activeTrip?.subtotal == 998)
        try ledger.undo(removed)
        #expect(ledger.activeTrip?.subtotal == 2_248)
        #expect(ledger.activeTrip?.items.last?.id == riceID)
    }

    @Test func plannedItemsAndMissingPrices() throws {
        var ledger = ShoppingLedger()
        try ledger.start(budget: 6_000, store: "")
        let id = try #require(ledger.activeTrip?.id)
        var milk = ItemDraft()
        milk.name = "Milk"
        milk.notes = "Whole"
        try ledger.save(milk, itemID: nil, tripID: id)
        let itemID = try #require(ledger.activeTrip?.items.first?.id)

        try ledger.setInCart(true, itemID: itemID, tripID: id)
        #expect(ledger.activeTrip?.missingPriceCount == 1)
        #expect(ledger.activeTrip?.subtotal == 0)
        try ledger.setInCart(true, itemID: itemID, tripID: id, price: 479)
        #expect(ledger.activeTrip?.subtotal == 479)
        try ledger.setInCart(false, itemID: itemID, tripID: id)
        #expect(ledger.activeTrip?.subtotal == 0)
        #expect(ledger.activeTrip?.planned.first?.unitPriceCents == 479)
        #expect(ledger.activeTrip?.planned.first?.notes == "Whole")
    }

    @Test func checkoutRetainsEstimateAndUnpurchasedItems() throws {
        var ledger = ShoppingLedger()
        try ledger.start(budget: 3_000, store: "Walmart")
        let id = try #require(ledger.activeTrip?.id)
        #expect(throws: LedgerError.tripAlreadyActive) {
            try ledger.start(budget: 5_000, store: "Other")
        }

        var planned = ItemDraft()
        planned.name = "Apples"
        try ledger.save(planned, itemID: nil, tripID: id)
        var priced = ItemDraft(inCart: true)
        priced.unitPriceCents = 799
        try ledger.save(priced, itemID: nil, tripID: id)
        try ledger.finish(tripID: id, checkoutTotal: 850)

        #expect(ledger.activeTrip == nil)
        #expect(ledger.history.first?.subtotal == 799)
        #expect(ledger.history.first?.checkoutTotalCents == 850)
        #expect(ledger.history.first?.planned.first?.name == "Apples")
        #expect(ledger.lastBudgetCents == 3_000)
    }

    @Test @MainActor func fileRoundTripAndDeletion() throws {
        let path = temporaryURL()
        defer { try? FileManager.default.removeItem(at: path) }
        let file = LedgerFile(url: path.appending(path: "shopping.json"))
        #expect(try file.load() == ShoppingLedger())
        let store = ShoppingStore(file: file)
        store.load()
        #expect(store.isReady)
        #expect(store.start(budget: 2_500, store: "Fry’s"))
        let tripID = try #require(store.ledger.activeTrip?.id)
        var draft = ItemDraft(inCart: true)
        draft.unitPriceCents = 375
        #expect(store.save(draft, itemID: nil, tripID: tripID))

        let reopened = ShoppingStore(file: file)
        reopened.load()
        #expect(reopened.ledger == store.ledger)
        #expect(reopened.ledger.activeTrip?.subtotal == 375)
        reopened.deleteShoppingData()
        #expect(try file.load() == ShoppingLedger())
    }

    @Test @MainActor func unreadableDataIsKept() throws {
        let path = temporaryURL()
        defer { try? FileManager.default.removeItem(at: path) }
        let invalid = Data("invalid data".utf8)
        try invalid.write(to: path)
        let store = ShoppingStore(file: LedgerFile(url: path))
        store.load()
        #expect(store.loadFailed)
        #expect(!store.start(budget: 2_500, store: "Costco"))
        #expect(try Data(contentsOf: path) == invalid)
    }

    @Test @MainActor func failedWriteKeepsPreviousState() throws {
        let path = temporaryURL()
        defer { try? FileManager.default.removeItem(at: path) }
        let store = ShoppingStore(file: LedgerFile(url: path.appending(path: "shopping.json")))
        store.load()
        #expect(store.isReady)
        try Data("blocking file".utf8).write(to: path)

        #expect(!store.start(budget: 2_500, store: "Costco"))
        #expect(store.ledger.activeTrip == nil)
        #expect(store.errorMessage != nil)
    }

    @Test func budgetThresholdsAndMoneyEntry() throws {
        let us = Locale(identifier: "en_US")
        let france = Locale(identifier: "fr_FR")
        #expect(Money.parse("12.50", locale: us) == 1_250)
        #expect(Money.parse("12,50", locale: france) == 1_250)
        #expect(Money.parse("0", locale: us) == 0)
        #expect(Money.parse("1.234", locale: us) == nil)
        #expect(Money.parse("-1", locale: us) == nil)
        #expect([4, 9, 9].reduce(0) { Money.appending(digit: $1, to: $0) } == 499)

        var ledger = ShoppingLedger()
        try ledger.start(budget: 1_000, store: "")
        let id = try #require(ledger.activeTrip?.id)
        #expect(ledger.activeTrip?.budgetStatus == .onTrack)

        var draft = ItemDraft(inCart: true)
        draft.unitPriceCents = 900
        try ledger.save(draft, itemID: nil, tripID: id)
        #expect(ledger.activeTrip?.budgetStatus == .nearLimit)
        let itemID = try #require(ledger.activeTrip?.items.first?.id)
        draft.unitPriceCents = 1_000
        try ledger.save(draft, itemID: itemID, tripID: id)
        #expect(ledger.activeTrip?.budgetStatus == .atLimit)
        draft.unitPriceCents = 1_341
        try ledger.save(draft, itemID: itemID, tripID: id)
        #expect(ledger.activeTrip?.budgetStatus == .over)
        #expect(ledger.activeTrip?.remaining == -341)
    }

    private func temporaryURL() -> URL {
        FileManager.default.temporaryDirectory.appending(path: UUID().uuidString)
    }
}
