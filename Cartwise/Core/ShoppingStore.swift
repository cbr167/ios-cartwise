import Foundation
import Observation

struct LedgerFile {
    let url: URL

    static let live = LedgerFile(
        url: URL.applicationSupportDirectory
            .appending(path: "Cartwise", directoryHint: .isDirectory)
            .appending(path: "shopping.json", directoryHint: .notDirectory)
    )

    func load() throws -> ShoppingLedger {
        let data: Data
        do {
            data = try Data(contentsOf: url)
        } catch CocoaError.fileReadNoSuchFile {
            return ShoppingLedger()
        }
        let ledger = try JSONDecoder().decode(ShoppingLedger.self, from: data)
        try ledger.validate()
        return ledger
    }

    func save(_ ledger: ShoppingLedger) throws {
        try FileManager.default.createDirectory(
            at: url.deletingLastPathComponent(), withIntermediateDirectories: true
        )
        try JSONEncoder().encode(ledger).write(to: url, options: .atomic)
    }
}

@MainActor
@Observable
final class ShoppingStore {
    private let file: LedgerFile
    private(set) var ledger = ShoppingLedger()
    private(set) var isReady = false
    private(set) var loadFailed = false
    private(set) var removal: RemovedItem?
    var errorMessage: String?

    init(file: LedgerFile = .live) { self.file = file }

    func load() {
        guard !isReady else { return }
        do {
            ledger = try file.load()
            loadFailed = false
            isReady = true
        } catch {
            loadFailed = true
        }
    }

    @discardableResult
    func start(budget: Int?, store: String, useSavedList: Bool = true, pausingActiveTrip: Bool = false) -> Bool {
        let saved = commit {
            try $0.start(budget: budget, store: store, useSavedList: useSavedList, pausingActiveTrip: pausingActiveTrip)
        }
        if saved { removal = nil }
        return saved
    }

    func pause(_ tripID: UUID) {
        if commit({ try $0.pause(tripID) }) { removal = nil }
    }

    @discardableResult
    func resume(_ tripID: UUID) -> Bool {
        let saved = commit { try $0.resume(tripID) }
        if saved { removal = nil }
        return saved
    }

    func deletePausedTrip(_ tripID: UUID) {
        _ = commit { try $0.deletePausedTrip(tripID) }
    }

    @discardableResult
    func save(_ draft: ItemDraft, itemID: UUID?, tripID: UUID, location: TripLocation = .active) -> Bool {
        commit { try $0.save(draft, itemID: itemID, tripID: tripID, location: location) }
    }

    @discardableResult
    func mark(_ itemID: UUID, tripID: UUID, inCart: Bool, price: Int? = nil) -> Bool {
        commit { try $0.setInCart(inCart, itemID: itemID, tripID: tripID, price: price) }
    }

    func remove(_ itemID: UUID, tripID: UUID) {
        var candidate: RemovedItem?
        if commit({ candidate = try $0.remove(itemID: itemID, tripID: tripID) }) {
            removal = candidate
        }
    }

    func undoRemoval() {
        guard let removal, commit({ try $0.undo(removal) }) else { return }
        self.removal = nil
    }

    func dismissUndo() { removal = nil }

    @discardableResult
    func finish(_ tripID: UUID, checkoutTotal: Int?, rememberList: Bool) -> Bool {
        let saved = commit { try $0.finish(tripID: tripID, checkoutTotal: checkoutTotal, rememberList: rememberList) }
        if saved { removal = nil }
        return saved
    }

    func logExpense(amount: Int, store: String, date: Date) -> Bool {
        commit { try $0.logExpense(amount: amount, store: store, date: date) }
    }

    func updateHistory(_ tripID: UUID, store: String, date: Date, budget: Int, checkoutTotal: Int?) -> Bool {
        commit { try $0.updateHistory(tripID: tripID, store: store, date: date, budget: budget, checkoutTotal: checkoutTotal) }
    }

    func deleteHistory(_ tripID: UUID) -> Bool {
        commit { try $0.deleteHistory(tripID) }
    }

    func removeHistoryItem(_ itemID: UUID, tripID: UUID) {
        _ = commit { _ = try $0.remove(itemID: itemID, tripID: tripID, location: .history) }
    }

    func discardTrip(_ tripID: UUID) {
        if commit({ try $0.discardTrip(tripID) }) { removal = nil }
    }

    func deleteShoppingData() {
        if commit({ $0 = ShoppingLedger() }) { removal = nil }
    }

    private func commit(_ change: (inout ShoppingLedger) throws -> Void) -> Bool {
        guard isReady else { return false }
        var next = ledger
        do {
            try change(&next)
            try file.save(next)
            ledger = next
            errorMessage = nil
            return true
        } catch let error as LedgerError {
            errorMessage = error.localizedDescription
            return false
        } catch {
            errorMessage = "Your changes could not be saved. Please try again."
            return false
        }
    }
}
