import Foundation

/// Parsed Taiwan e-invoice before insertion into SwiftData.
struct ParsedInvoice: Sendable, Equatable, Identifiable {
    var id: String { invoiceNumber }
    let invoiceNumber: String
    let date: Date
    let sellerName: String
    let amount: Double
    let itemsSummary: String
}

/// Decodes Taiwan official e-invoice QR Codes (77+ chars left QR spec) and CSV exports.
struct EInvoiceParser: Sendable {

    /// Parses a Taiwan e-invoice left QR Code payload.
    /// Spec:
    /// - [0..<10]: Invoice number (e.g., AB12345678)
    /// - [10..<17]: ROC date YYYMMDD (e.g., 1151211 -> 2026-12-11)
    /// - [17..<21]: 4-char random code
    /// - [21..<29]: 8-char hex sales amount
    /// - [29..<37]: 8-char hex total amount
    static func parseQRCode(_ raw: String) -> ParsedInvoice? {
        let trimmed = raw.trimmingCharacters(in: .whitespacesAndNewlines)
        guard trimmed.count >= 77 else { return nil }

        let chars = Array(trimmed)
        let invoiceNumber = String(chars[0..<10]).uppercased()
        guard isValidInvoiceNumber(invoiceNumber) else { return nil }

        let rocDateStr = String(chars[10..<17])
        guard let date = parseROCDate(rocDateStr) else { return nil }

        let totalHex = String(chars[29..<37])
        guard let totalAmount = Int(totalHex, radix: 16), totalAmount > 0 else { return nil }

        let sellerTaxID = String(chars[45..<53])
        var sellerName = sellerTaxID == "00000000" ? "電子發票商店" : "統編 \(sellerTaxID)"
        var itemsSummary = ""

        if trimmed.count > 77 {
            let extra = String(chars[77...])
            let parts = extra.split(separator: ":", omittingEmptySubsequences: false).map(String.init)
            // Standard QR extra segment often uses colons after `**` or item blocks: item:qty:price
            if parts.count >= 4 {
                var items: [String] = []
                var idx = 0
                while idx < parts.count {
                    let token = parts[idx].trimmingCharacters(in: .whitespacesAndNewlines)
                    if token == "**" || token.isEmpty || Int(token) != nil {
                        idx += 1
                        continue
                    }
                    // Look for itemName : qty : unitPrice triplets after count fields
                    if idx + 2 < parts.count,
                       Double(parts[idx + 1]) != nil,
                       Double(parts[idx + 2]) != nil {
                        items.append("\(token) x\(parts[idx + 1])")
                        idx += 3
                    } else {
                        idx += 1
                    }
                }
                if !items.isEmpty {
                    itemsSummary = items.joined(separator: "、")
                    sellerName = "\(sellerName)（掃描匯入）"
                }
            }
        }

        return ParsedInvoice(
            invoiceNumber: invoiceNumber,
            date: date,
            sellerName: sellerName,
            amount: Double(totalAmount),
            itemsSummary: itemsSummary
        )
    }

    /// Parses Taiwan MOF / Cloud Invoice CSV files.
    static func parseCSV(_ csvText: String) -> [ParsedInvoice] {
        let cleaned = csvText.replacingOccurrences(of: "\u{FEFF}", with: "")
        let lines = cleaned
            .components(separatedBy: .newlines)
            .map { $0.trimmingCharacters(in: .whitespacesAndNewlines) }
            .filter { !$0.isEmpty }

        guard lines.count >= 2 else { return [] }

        let headers = splitCSVLine(lines[0]).map { $0.trimmingCharacters(in: .whitespacesAndNewlines) }
        guard let numberIdx = findColumnIndex(in: headers, candidates: ["發票號碼", "InvoiceNumber", "invoice_number", "號碼"]),
              let amountIdx = findColumnIndex(in: headers, candidates: ["總計金額", "消費金額", "金額", "TotalAmount", "invoice_amount", "total_amount"]) else {
            return []
        }

        let dateIdx = findColumnIndex(in: headers, candidates: ["發票日期", "消費日期", "日期", "InvoiceDate", "invoice_date"])
        let sellerIdx = findColumnIndex(in: headers, candidates: ["商店名稱", "賣方名稱", "商家", "店家", "SellerName", "seller_name"])
        let itemIdx = findColumnIndex(in: headers, candidates: ["品項明細", "商品名稱", "明細", "備註", "Items", "items"])

        var results: [ParsedInvoice] = []
        var seenNumbers = Set<String>()

        for line in lines.dropFirst() {
            let cols = splitCSVLine(line)
            guard numberIdx < cols.count, amountIdx < cols.count else { continue }

            let invNo = cols[numberIdx].trimmingCharacters(in: .whitespacesAndNewlines).uppercased()
            guard isValidInvoiceNumber(invNo), !seenNumbers.contains(invNo) else { continue }

            let rawAmount = cols[amountIdx]
                .replacingOccurrences(of: ",", with: "")
                .replacingOccurrences(of: "NT$", with: "")
                .replacingOccurrences(of: "$", with: "")
                .replacingOccurrences(of: "元", with: "")
                .trimmingCharacters(in: .whitespacesAndNewlines)
            guard let amount = Double(rawAmount), amount > 0 else { continue }

            let parsedDate: Date
            if let dateIdx, dateIdx < cols.count {
                parsedDate = parseFlexibleDate(cols[dateIdx]) ?? .now
            } else {
                parsedDate = .now
            }

            let seller = (sellerIdx.flatMap { $0 < cols.count ? cols[$0] : nil } ?? "")
                .trimmingCharacters(in: .whitespacesAndNewlines)
            let items = (itemIdx.flatMap { $0 < cols.count ? cols[$0] : nil } ?? "")
                .trimmingCharacters(in: .whitespacesAndNewlines)

            seenNumbers.insert(invNo)
            results.append(ParsedInvoice(
                invoiceNumber: invNo,
                date: parsedDate,
                sellerName: seller.isEmpty ? "載具商店" : seller,
                amount: amount,
                itemsSummary: items
            ))
        }

        return results
    }

    static func isValidInvoiceNumber(_ code: String) -> Bool {
        let chars = Array(code)
        guard chars.count == 10 else { return false }
        let letters = chars[0...1].allSatisfy { $0.isASCII && $0.isLetter }
        let digits = chars[2...9].allSatisfy { $0.isASCII && $0.isNumber }
        return letters && digits
    }

    static func parseROCDate(_ yyyMMdd: String) -> Date? {
        guard yyyMMdd.count == 7,
              let rocYear = Int(yyyMMdd.prefix(3)),
              let month = Int(yyyMMdd.dropFirst(3).prefix(2)),
              let day = Int(yyyMMdd.suffix(2)) else {
            return nil
        }
        var comps = DateComponents()
        comps.year = rocYear + 1911
        comps.month = month
        comps.day = day
        comps.hour = 12
        return Calendar.current.date(from: comps)
    }

    static func parseFlexibleDate(_ raw: String) -> Date? {
        let trimmed = raw.trimmingCharacters(in: .whitespacesAndNewlines)
        if trimmed.count == 7, trimmed.allSatisfy(\.isNumber), let roc = parseROCDate(trimmed) {
            return roc
        }
        let formats = ["yyyy/MM/dd HH:mm:ss", "yyyy/MM/dd HH:mm", "yyyy/MM/dd", "yyyy-MM-dd HH:mm:ss", "yyyy-MM-dd", "yyyyMMdd"]
        let formatter = DateFormatter()
        formatter.locale = Locale(identifier: "en_US_POSIX")
        for fmt in formats {
            formatter.dateFormat = fmt
            if let date = formatter.date(from: trimmed) {
                return date
            }
        }
        return nil
    }

    private static func findColumnIndex(in headers: [String], candidates: [String]) -> Int? {
        for candidate in candidates {
            if let idx = headers.firstIndex(where: { $0.localizedCaseInsensitiveContains(candidate) }) {
                return idx
            }
        }
        return nil
    }

    private static func splitCSVLine(_ line: String) -> [String] {
        var result: [String] = []
        var current = ""
        var insideQuotes = false

        for ch in line {
            if ch == "\"" {
                insideQuotes.toggle()
            } else if ch == "," && !insideQuotes {
                result.append(current)
                current = ""
            } else {
                current.append(ch)
            }
        }
        result.append(current)
        return result
    }
}
