import Foundation

enum TripSortOrder: String, CaseIterable, Identifiable {
    case newest, oldest

    var id: Self { self }

    var title: String {
        switch self {
        case .newest: "Newest first"
        case .oldest: "Oldest first"
        }
    }

    func precedes(_ first: Date, _ second: Date) -> Bool {
        self == .newest ? first > second : first < second
    }
}

struct MonthlyHistory {
    struct Day: Identifiable {
        let date: Date
        let trips: [ShoppingTrip]
        var id: Date { date }
    }

    let trips: [ShoppingTrip]
    private let calendar: Calendar

    init(trips: [ShoppingTrip], month: Date, calendar: Calendar) {
        self.trips = trips.filter { calendar.isDate($0.date, equalTo: month, toGranularity: .month) }
        self.calendar = calendar
    }

    private var estimatedTrips: [ShoppingTrip] { trips.filter { $0.checkoutTotalCents == nil } }

    var paidCents: Int { trips.compactMap(\.checkoutTotalCents).reduce(0, +) }
    var estimatedCents: Int { estimatedTrips.reduce(0) { $0 + $1.subtotal } }
    var totalCents: Int { paidCents + estimatedCents }
    var hasEstimates: Bool { trips.contains { $0.checkoutTotalCents == nil } }
    var hasIncompleteEstimates: Bool { estimatedTrips.contains { $0.missingPriceCount > 0 || $0.purchased.isEmpty } }

    func days(order: TripSortOrder) -> [Day] {
        Dictionary(grouping: trips) { calendar.startOfDay(for: $0.date) }
            .map { date, trips in
                Day(date: date, trips: trips.sorted {
                    if $0.date != $1.date { return order.precedes($0.date, $1.date) }
                    if $0.startedAt != $1.startedAt { return order.precedes($0.startedAt, $1.startedAt) }
                    return $0.id.uuidString < $1.id.uuidString
                })
            }
            .sorted { order.precedes($0.date, $1.date) }
    }

    static func availableMonths(trips: [ShoppingTrip], including dates: [Date], calendar: Calendar) -> [Date] {
        Set((trips.map(\.date) + dates).map { monthStart(for: $0, calendar: calendar) }).sorted(by: >)
    }

    static func monthStart(for date: Date, calendar: Calendar) -> Date {
        calendar.dateInterval(of: .month, for: date)?.start ?? calendar.startOfDay(for: date)
    }
}
