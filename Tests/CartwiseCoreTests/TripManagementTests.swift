import Foundation
import Testing
@testable import CartwiseCore

@Suite struct TripManagementTests {
    @Test func receiptPreservesCartsAndCountsOnceInThePaidMonth() throws {
        var ledger = ShoppingLedger()
        try ledger.start(budget: 5_000, store: "Market")
        try ledger.start(budget: nil, store: "Costco", pausingActiveTrip: true)
        let active = try #require(ledger.activeTrip)
        let paused = ledger.pausedTrips
        #expect(active.budgetStatus == .unbudgeted)
        #expect(active.progress == 0)
        #expect(ledger.lastBudgetCents == nil)

        let calendar = Calendar(identifier: .gregorian)
        let may = try #require(calendar.date(from: DateComponents(year: 2025, month: 5, day: 15)))
        let june = try #require(calendar.date(from: DateComponents(year: 2025, month: 6, day: 1)))
        try ledger.logExpense(amount: 4_275, store: " Costco ", date: may)
        ledger = try JSONDecoder().decode(ShoppingLedger.self, from: JSONEncoder().encode(ledger))
        try ledger.validate()
        #expect(ledger.activeTrip == active)
        #expect(ledger.pausedTrips == paused)
        #expect(ledger.history.count == 1)
        let receipt = try #require(ledger.history.first)
        #expect(receipt.isReceiptOnly)
        #expect(receipt.store == "Costco")
        #expect(ledger.savedList(for: "Costco") == nil)
        #expect(MonthlyHistory(trips: ledger.history, month: may, calendar: calendar).paidCents == 4_275)
        try ledger.updateHistory(tripID: receipt.id, store: "", date: june, budget: 0, checkoutTotal: 4_050)
        #expect(MonthlyHistory(trips: ledger.history, month: may, calendar: calendar).totalCents == 0)
        #expect(MonthlyHistory(trips: ledger.history, month: june, calendar: calendar).totalCents == 4_050)
        try ledger.deleteHistory(receipt.id)
        #expect(ledger.history.isEmpty)
        #expect(ledger.activeTrip == active)
    }

    @Test func unbudgetedCheckoutAndReceiptValidation() throws {
        var ledger = ShoppingLedger()
        for amount in [-1, 0, Money.maximumCents + 1] {
            #expect(throws: LedgerError.invalidAmount) {
                try ledger.logExpense(amount: amount, store: "", date: .now)
            }
        }
        try ledger.start(budget: nil, store: "")
        let id = try #require(ledger.activeTrip?.id)
        #expect(throws: LedgerError.invalidAmount) {
            try ledger.finish(tripID: id, checkoutTotal: nil)
        }
        try ledger.finish(tripID: id, checkoutTotal: 1_875)
        #expect(ledger.history.count == 1)
        #expect(ledger.history.first?.checkoutTotalCents == 1_875)
        #expect(throws: LedgerError.invalidAmount) {
            try ledger.updateHistory(tripID: id, store: "", date: .now, budget: 0, checkoutTotal: nil)
        }
        #expect(ledger.history.first?.checkoutTotalCents == 1_875)
    }

    @Test func savedListIsSpecificToStoreAndKeepsOnlyReusableDetails() throws {
        var ledger = ShoppingLedger()
        try ledger.start(budget: 5_000, store: "Fry’s")
        let first = try #require(ledger.activeTrip?.id)
        var milk = ItemDraft(inCart: true)
        milk.name = "Milk"
        milk.notes = "Whole"
        milk.quantity = 2
        milk.unitPriceCents = 499
        try ledger.save(milk, itemID: nil, tripID: first)
        var bread = ItemDraft()
        bread.name = "Bread"
        try ledger.save(bread, itemID: nil, tripID: first)
        let quick = ItemDraft(inCart: true)
        try ledger.save(quick, itemID: nil, tripID: first)
        let quickID = try #require(ledger.activeTrip?.items.last?.id)
        try ledger.setInCart(false, itemID: quickID, tripID: first)
        try ledger.finish(tripID: first, checkoutTotal: 1_100)

        try ledger.start(budget: 2_000, store: "Costco")
        let otherStore = try #require(ledger.activeTrip?.id)
        #expect(ledger.activeTrip?.items.isEmpty == true)
        try ledger.finish(tripID: otherStore, checkoutTotal: 0)

        try ledger.start(budget: 5_000, store: "FRY'S", useSavedList: false)
        let skippedReuse = try #require(ledger.activeTrip?.id)
        #expect(ledger.activeTrip?.items.isEmpty == true)
        try ledger.save(bread, itemID: nil, tripID: skippedReuse)
        try ledger.finish(tripID: skippedReuse, checkoutTotal: 0, rememberList: false)
        try ledger.start(budget: 5_000, store: " fry's ")

        let items = try #require(ledger.activeTrip?.items)
        #expect(ledger.savedStores == ["Fry’s"])
        #expect(items.compactMap(\.name) == ["Milk", "Bread"])
        #expect(items.first?.notes == "Whole")
        #expect(items.first?.quantity == 2)
        #expect(items.allSatisfy { !$0.isInCart && $0.unitPriceCents == nil })
        #expect(items.first?.id != ledger.history.first?.items.first?.id)
    }

    @Test func legacyHistorySeedsLatestStoreListsAndKeepsCurrentTrip() throws {
        let legacy = Data("""
        {
          "schemaVersion": 1,
          "lastBudgetCents": 6000,
          "activeTrip": {
            "id": "013A49D8-DFCE-4623-A8A2-78683F3FDC72", "store": "Costco",
            "startedAt": 100, "budgetCents": 6000, "items": []
          },
          "history": [
            {
              "id": "35A0D08E-8D5C-4533-B1E6-0FD0B40DEAE3", "store": "Fry’s",
              "startedAt": 0, "finishedAt": 1, "budgetCents": 5000, "checkoutTotalCents": 800,
              "items": [
                {"id": "B2F81021-5D63-44D1-934A-FF4A083373DD", "name": "Bread", "quantity": 1, "isInCart": true}
              ]
            },
            {
              "id": "040A314B-41D3-4B8B-8735-D30B1C1002FC", "store": "Fry's",
              "startedAt": 10, "finishedAt": 11, "budgetCents": 5000, "checkoutTotalCents": 1200,
              "items": [
                {"id": "36806DED-06B3-4412-8283-F62D141A20C2", "name": "Eggs", "quantity": 1, "isInCart": true}
              ]
            }
          ]
        }
        """.utf8)
        let ledger = try JSONDecoder().decode(ShoppingLedger.self, from: legacy)
        try ledger.validate()
        #expect(ledger.activeTrip?.store == "Costco")
        #expect(ledger.lastBudgetCents == 6_000)
        #expect(ledger.history.compactMap(\.checkoutTotalCents) == [800, 1_200])
        #expect(ledger.savedList(for: "Fry’s")?.items.map(\.name) == ["Eggs"])
        #expect(ledger.pausedTrips.isEmpty)
        let migrated = try JSONEncoder().encode(ledger)
        #expect(try JSONDecoder().decode(ShoppingLedger.self, from: migrated) == ledger)
    }

    @Test func pausingAndSwitchingPreserveTripContentsAndKeepDraftsOutOfHistory() throws {
        var ledger = ShoppingLedger()
        try ledger.start(budget: 7_000, store: "Fry’s")
        let id = try #require(ledger.activeTrip?.id)
        var item = ItemDraft(inCart: true)
        item.unitPriceCents = 799
        try ledger.save(item, itemID: nil, tripID: id)
        let first = try #require(ledger.activeTrip)
        #expect(throws: LedgerError.invalidAmount) {
            try ledger.start(budget: 0, store: "Costco", pausingActiveTrip: true)
        }
        #expect(ledger.activeTrip == first)
        #expect(ledger.pausedTrips.isEmpty)

        try ledger.start(budget: 8_000, store: "Costco", pausingActiveTrip: true)
        let second = try #require(ledger.activeTrip)
        #expect(ledger.pausedTrips == [first])
        try ledger.resume(first.id)
        #expect(ledger.activeTrip == first)
        #expect(ledger.pausedTrips == [second])
        try ledger.pause(first.id)
        #expect(ledger.activeTrip == nil)
        #expect(ledger.pausedTrips == [first, second])
        try ledger.deletePausedTrip(second.id)
        try ledger.validate()
        #expect(ledger.history.isEmpty)
        #expect(ledger.pausedTrips == [first])
        let persisted = try JSONEncoder().encode(ledger)
        #expect(try JSONDecoder().decode(ShoppingLedger.self, from: persisted) == ledger)
        try ledger.resume(first.id)
        try ledger.discardTrip(first.id)
        #expect(ledger.activeTrip == nil)
        #expect(ledger.history.isEmpty)
    }

    @Test func monthlyHistoryGroupsLocalDatesAndRecalculatesAfterEditsAndDeletes() throws {
        let formatter = ISO8601DateFormatter()
        let may31 = try #require(formatter.date(from: "2026-06-01T04:00:00Z"))
        let june1Morning = try #require(formatter.date(from: "2026-06-01T16:00:00Z"))
        let june1Evening = try #require(formatter.date(from: "2026-06-02T01:00:00Z"))
        let june2 = try #require(formatter.date(from: "2026-06-02T15:00:00Z"))
        var calendar = Calendar(identifier: .gregorian)
        calendar.timeZone = try #require(TimeZone(identifier: "America/Phoenix"))
        var ledger = ShoppingLedger()

        try ledger.start(budget: 2_000, store: "Costco", now: may31)
        let may = try #require(ledger.activeTrip?.id)
        try ledger.finish(tripID: may, checkoutTotal: 900, now: may31)

        try ledger.start(budget: 2_000, store: "Fry’s", now: june1Morning)
        let morning = try #require(ledger.activeTrip?.id)
        var item = ItemDraft(inCart: true)
        item.name = "Milk"
        item.unitPriceCents = 799
        try ledger.save(item, itemID: nil, tripID: morning)
        let itemID = try #require(ledger.activeTrip?.items.first?.id)
        try ledger.save(ItemDraft(inCart: true), itemID: nil, tripID: morning)
        try ledger.finish(tripID: morning, checkoutTotal: nil, now: june1Morning)

        try ledger.start(budget: 3_000, store: "Costco", now: june1Evening)
        let evening = try #require(ledger.activeTrip?.id)
        try ledger.finish(tripID: evening, checkoutTotal: 1_100, now: june1Evening)
        try ledger.start(budget: 4_000, store: "Walmart", now: june2)
        let nextDay = try #require(ledger.activeTrip?.id)
        try ledger.finish(tripID: nextDay, checkoutTotal: 500, now: june2)

        let summary = MonthlyHistory(trips: ledger.history, month: june1Morning, calendar: calendar)
        #expect(summary.paidCents == 1_600)
        #expect(summary.estimatedCents == 799)
        #expect(summary.totalCents == 2_399)
        #expect(summary.hasIncompleteEstimates)
        #expect(summary.days(order: .newest).map { $0.trips.map(\.id) } == [[nextDay], [evening, morning]])
        #expect(summary.days(order: .oldest).map { $0.trips.map(\.id) } == [[morning, evening], [nextDay]])
        #expect(MonthlyHistory.availableMonths(trips: ledger.history, including: [june2], calendar: calendar).count == 2)

        item.unitPriceCents = 899
        try ledger.save(item, itemID: itemID, tripID: morning, location: .history)
        #expect(MonthlyHistory(trips: ledger.history, month: june2, calendar: calendar).estimatedCents == 899)
        _ = try ledger.remove(itemID: itemID, tripID: morning, location: .history)
        try ledger.updateHistory(tripID: morning, store: "Fry’s", date: may31, budget: 2_000, checkoutTotal: 1_050)
        try ledger.deleteHistory(evening)

        let june = MonthlyHistory(trips: ledger.history, month: june2, calendar: calendar)
        #expect(june.totalCents == 500)
        #expect(!june.hasEstimates)
        let revisedMay = MonthlyHistory(trips: ledger.history, month: may31, calendar: calendar)
        #expect(revisedMay.totalCents == 1_950)
        #expect(revisedMay.trips.first(where: { $0.id == morning })?.items.count == 1)
    }
}
