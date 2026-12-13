import Foundation

enum CurrencyFormatter {
    static func format(_ amount: Double, showSign: Bool = false) -> String {
        let absValue = abs(amount)
        let isWhole = absValue.truncatingRemainder(dividingBy: 1) == 0

        let formatter = NumberFormatter()
        formatter.numberStyle = .decimal
        formatter.groupingSeparator = ","
        formatter.minimumFractionDigits = 0
        formatter.maximumFractionDigits = isWhole ? 0 : 2

        let numberString = formatter.string(from: NSNumber(value: absValue)) ?? "\(Int(absValue))"
        let base = "NT$ \(numberString)"

        if showSign {
            if amount > 0 { return "+\(base)" }
            if amount < 0 { return "-\(base)" }
            return base
        } else {
            return amount < 0 ? "-\(base)" : base
        }
    }
}
