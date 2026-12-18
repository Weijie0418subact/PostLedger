import Foundation

enum CurrencyFormatter {
    nonisolated(unsafe) private static let wholeFormatter: NumberFormatter = {
        let f = NumberFormatter()
        f.locale = Locale(identifier: "en_US_POSIX")
        f.numberStyle = .decimal
        f.groupingSeparator = ","
        f.minimumFractionDigits = 0
        f.maximumFractionDigits = 0
        return f
    }()

    nonisolated(unsafe) private static let fractionalFormatter: NumberFormatter = {
        let f = NumberFormatter()
        f.locale = Locale(identifier: "en_US_POSIX")
        f.numberStyle = .decimal
        f.groupingSeparator = ","
        f.minimumFractionDigits = 0
        f.maximumFractionDigits = 2
        return f
    }()

    nonisolated(unsafe) private static let editableFormatter: NumberFormatter = {
        let f = NumberFormatter()
        f.locale = Locale(identifier: "en_US_POSIX")
        f.numberStyle = .decimal
        f.usesGroupingSeparator = false
        f.minimumFractionDigits = 0
        f.maximumFractionDigits = 2
        return f
    }()

    private static let lock = NSLock()

    /// Formats a currency value safely as `NT$ X,XXX`, avoiding `-NT$ 0` floating-point drift and `NaN`/`Infinity` crashes.
    static func format(_ amount: Double, showSign: Bool = false) -> String {
        guard amount.isFinite else { return "NT$ 0" }
        let rounded = (amount * 100).rounded() / 100
        if abs(rounded) < 0.005 {
            return "NT$ 0"
        }

        let absValue = abs(rounded)
        let isWhole = abs(absValue - absValue.rounded()) < 0.0001

        lock.lock()
        let numberString = (isWhole ? wholeFormatter : fractionalFormatter)
            .string(from: NSNumber(value: absValue)) ?? String(format: isWhole ? "%.0f" : "%.2f", absValue)
        lock.unlock()

        let base = "NT$ \(numberString)"
        if showSign {
            return rounded > 0 ? "+\(base)" : "-\(base)"
        } else {
            return rounded < 0 ? "-\(base)" : base
        }
    }

    /// Formats an existing numeric value for text-field editing without stripping legitimate decimal cents.
    static func editableString(_ value: Double) -> String {
        guard value.isFinite else { return "0" }
        let rounded = (value * 100).rounded() / 100
        if abs(rounded) < 0.005 {
            return "0"
        }
        lock.lock()
        let result = editableFormatter.string(from: NSNumber(value: rounded)) ?? String(rounded)
        lock.unlock()
        return result
    }

    /// Parses user-entered currency text, rejecting `NaN` and `Infinity`.
    static func parseAmount(_ raw: String) -> Double? {
        let cleaned = raw
            .replacingOccurrences(of: ",", with: "")
            .replacingOccurrences(of: "NT$", with: "")
            .replacingOccurrences(of: "$", with: "")
            .trimmingCharacters(in: .whitespacesAndNewlines)
        guard !cleaned.isEmpty, let value = Double(cleaned), value.isFinite else {
            return nil
        }
        return value
    }

    /// Parses a strictly positive finite currency amount.
    static func parsePositiveAmount(_ raw: String) -> Double? {
        guard let value = parseAmount(raw), value > 0 else { return nil }
        return value
    }
}
