import Foundation

enum Money {
    static let maximumCents = 99_999_999

    static func display(_ cents: Int) -> String {
        (Decimal(cents) / 100).formatted(.currency(code: "USD").locale(Locale(identifier: "en_US")))
    }

    static func input(_ cents: Int, locale: Locale = .current) -> String {
        let fraction = cents % 100
        let separator = locale.decimalSeparator ?? "."
        return "\(cents / 100)\(separator)\(fraction < 10 ? "0" : "")\(fraction)"
    }

    static func parse(_ input: String, locale: Locale = .current) -> Int? {
        let separator = locale.decimalSeparator ?? "."
        let parts = input.trimmingCharacters(in: .whitespacesAndNewlines).components(separatedBy: separator)
        guard (1...2).contains(parts.count),
              parts.allSatisfy({ $0.allSatisfy { $0.isASCII && $0.isNumber } }),
              parts.contains(where: { !$0.isEmpty }),
              parts[0].count <= 6
        else { return nil }

        let fraction = parts.count == 2 ? parts[1] : ""
        guard fraction.count <= 2 else { return nil }
        let cents = (Int(parts[0]) ?? 0) * 100 + (Int(fraction) ?? 0) * (fraction.count == 1 ? 10 : 1)
        return cents <= maximumCents ? cents : nil
    }

    static func appending(digit: Int, to cents: Int) -> Int {
        precondition((0...9).contains(digit) && (0...maximumCents).contains(cents))
        let candidate = cents * 10 + digit
        return candidate <= maximumCents ? candidate : cents
    }
}
