import CoreFoundation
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
    /// Official MOF Left QR Spec:
    /// - [0..<10]: Invoice number (e.g., AB12345678)
    /// - [10..<17]: ROC date YYYMMDD (e.g., 1151211 -> 2026-12-11)
    /// - [17..<21]: 4-char random code
    /// - [21..<29]: 8-char hex sales amount (untaxed, may be 00000000)
    /// - [29..<37]: 8-char hex total amount (tax-included)
    /// - [37..<45]: 8-char buyer tax ID
    /// - [45..<53]: 8-char seller tax ID
    /// - [53..<77]: 24-char Base64 AES verification hash
    /// - [77...]: `:**********:leftCount:totalCount:encoding(0=Big5,1=UTF8,2=Base64):itemName:qty:unitPrice:...`
    static func parseQRCode(_ raw: String) -> ParsedInvoice? {
        let trimmed = raw.trimmingCharacters(in: .whitespacesAndNewlines)
        guard trimmed.count >= 77, !trimmed.hasPrefix("**") else { return nil }

        let chars = Array(trimmed)
        let invoiceNumber = String(chars[0..<10]).uppercased()
        guard isValidInvoiceNumber(invoiceNumber) else { return nil }

        let rocDateStr = String(chars[10..<17])
        guard let date = parseROCDate(rocDateStr) else { return nil }

        let totalHex = String(chars[29..<37])
        let salesHex = String(chars[21..<29])
        let parsedTotal = Int(totalHex, radix: 16) ?? 0
        let parsedSales = Int(salesHex, radix: 16) ?? 0
        let effectiveAmount = parsedTotal > 0 ? parsedTotal : parsedSales
        guard effectiveAmount > 0 else { return nil }

        let sellerTaxID = String(chars[45..<53])
        var sellerName = sellerTaxID == "00000000" ? "電子發票商店" : "統編 \(sellerTaxID)"
        var itemsSummary = ""

        if chars.count > 77 {
            let extra = String(chars[77...])
            let items = parseQRExtraItems(extra)
            if !items.isEmpty {
                itemsSummary = items.joined(separator: "、")
                sellerName = "\(sellerName)（掃描匯入）"
            }
        }

        return ParsedInvoice(
            invoiceNumber: invoiceNumber,
            date: date,
            sellerName: sellerName,
            amount: Double(effectiveAmount),
            itemsSummary: itemsSummary
        )
    }

    /// Deterministically parses the post-77-char item block of Taiwan MOF e-invoice left QR Codes
    /// without misinterpreting the 10-char seller self-use field (`**********`) as a product name.
    private static func parseQRExtraItems(_ extra: String) -> [String] {
        var stripped = extra.trimmingCharacters(in: .whitespacesAndNewlines)
        if stripped.hasPrefix(":") {
            stripped.removeFirst()
        }
        guard !stripped.isEmpty else { return [] }

        let tokens = stripped.split(separator: ":", omittingEmptySubsequences: false).map {
            String($0).trimmingCharacters(in: .whitespacesAndNewlines)
        }
        guard tokens.count >= 3 else { return [] }

        var encodingFlag = 1 // 0 = Big5, 1 = UTF-8, 2 = Base64
        var startIdx = 0

        // Standard MOF header: [0] = 10-char seller self-use area (e.g. "**********") or "**",
        // [1] = left QR item count, [2] = total item count, optional [3] = encoding parameter (0/1/2).
        if tokens.count >= 6, Int(tokens[1]) != nil, Int(tokens[2]) != nil {
            if tokens.count >= 7,
               let flag = Int(tokens[3]), (0...2).contains(flag),
               Double(tokens[5]) != nil,
               Double(tokens[6]) != nil {
                encodingFlag = flag
                startIdx = 4
            } else {
                startIdx = 3
            }
        } else if tokens[0].allSatisfy({ $0 == "*" }) && !tokens[0].isEmpty {
            startIdx = 1
            while startIdx < tokens.count, Int(tokens[startIdx]) != nil, (tokens.count - startIdx) % 3 != 0 {
                startIdx += 1
            }
        }

        var items: [String] = []
        var idx = startIdx
        while idx + 2 < tokens.count {
            let rawName = tokens[idx]
            let rawQty = tokens[idx + 1]
            let rawPrice = tokens[idx + 2]

            if !rawName.isEmpty,
               !rawName.allSatisfy({ $0 == "*" }),
               Double(rawQty) != nil,
               Double(rawPrice) != nil {
                let decodedName = decodeItemName(rawName, encodingFlag: encodingFlag)
                if !decodedName.isEmpty {
                    items.append("\(decodedName) x\(rawQty)")
                }
                idx += 3
            } else {
                idx += 1
            }
        }
        return items
    }

    private static func decodeItemName(_ rawName: String, encodingFlag: Int) -> String {
        if encodingFlag == 2, let data = Data(base64Encoded: rawName) {
            if let utf8 = String(data: data, encoding: .utf8)?.trimmingCharacters(in: .whitespacesAndNewlines),
               !utf8.isEmpty {
                return utf8
            }
            if let big5 = decodeBig5(data)?.trimmingCharacters(in: .whitespacesAndNewlines),
               !big5.isEmpty {
                return big5
            }
        }
        return rawName
    }

    /// Decodes CSV file bytes trying UTF-8, UTF-16, and Traditional Chinese Big5 (CP950) encodings.
    static func decodeCSVData(_ data: Data) -> String? {
        if let utf8 = String(data: data, encoding: .utf8) {
            return utf8
        }
        if let big5 = decodeBig5(data) {
            return big5
        }
        if let utf16 = String(data: data, encoding: .utf16) {
            return utf16
        }
        return nil
    }

    private static func decodeBig5(_ data: Data) -> String? {
        let cfEncodings: [CFStringEncodings] = [.big5_HKSCS_1999, .big5, .dosChineseTrad]
        for enc in cfEncodings {
            let nsEnc = CFStringConvertEncodingToNSStringEncoding(CFStringEncoding(enc.rawValue))
            if let decoded = String(data: data, encoding: String.Encoding(rawValue: nsEnc)) {
                return decoded
            }
        }
        return nil
    }

    /// Parses Taiwan MOF / Cloud Invoice CSV files (RFC 4180 quote-aware, supporting multi-line cells & escaped quotes).
    static func parseCSV(_ csvText: String) -> [ParsedInvoice] {
        let cleaned = csvText.replacingOccurrences(of: "\u{FEFF}", with: "")
        let rows = parseCSVRows(cleaned).filter { row in
            row.contains { !$0.trimmingCharacters(in: .whitespacesAndNewlines).isEmpty }
        }

        guard rows.count >= 2 else { return [] }

        // Support both standard header-based CSVs and MOF official M/D multi-row carrier CSVs.
        let firstRow = rows[0].map { $0.trimmingCharacters(in: .whitespacesAndNewlines) }
        if firstRow.first == "M" || rows.contains(where: { $0.first?.trimmingCharacters(in: .whitespaces) == "M" && $0.count >= 7 }) {
            let mofParsed = parseOfficialMOFMasterDetailRows(rows)
            if !mofParsed.isEmpty {
                return mofParsed
            }
        }

        let headers = firstRow
        guard let numberIdx = findColumnIndex(in: headers, candidates: ["發票號碼", "發票字軌號碼", "InvoiceNumber", "invoice_number", "號碼"]),
              let amountIdx = findColumnIndex(in: headers, candidates: ["總計金額", "消費金額", "發票金額", "總金額", "金額", "TotalAmount", "invoice_amount", "total_amount"]) else {
            return []
        }

        let dateIdx = findColumnIndex(in: headers, candidates: ["發票日期", "消費日期", "日期", "InvoiceDate", "invoice_date"])
        let sellerIdx = findColumnIndex(in: headers, candidates: ["商店名稱", "賣方名稱", "商家", "店家", "SellerName", "seller_name"])
        let itemIdx = findColumnIndex(in: headers, candidates: ["品項明細", "商品名稱", "明細", "備註", "Items", "items"])

        var results: [ParsedInvoice] = []
        var seenNumbers = Set<String>()

        for cols in rows.dropFirst() {
            guard numberIdx < cols.count, amountIdx < cols.count else { continue }

            let invNo = cols[numberIdx]
                .replacingOccurrences(of: "-", with: "")
                .trimmingCharacters(in: .whitespacesAndNewlines)
                .uppercased()
            guard isValidInvoiceNumber(invNo), !seenNumbers.contains(invNo) else { continue }

            let rawAmount = cols[amountIdx]
                .replacingOccurrences(of: ",", with: "")
                .replacingOccurrences(of: "NT$", with: "")
                .replacingOccurrences(of: "$", with: "")
                .replacingOccurrences(of: "元", with: "")
                .trimmingCharacters(in: .whitespacesAndNewlines)
            guard let amount = Double(rawAmount), amount.isFinite, amount > 0 else { continue }

            let parsedDate: Date
            if let dateIdx, dateIdx < cols.count {
                parsedDate = parseFlexibleDate(cols[dateIdx]) ?? .now
            } else {
                parsedDate = .now
            }

            let seller = (sellerIdx.flatMap { $0 < cols.count ? cols[$0] : nil } ?? "")
                .trimmingCharacters(in: .whitespacesAndNewlines)
            let items = (itemIdx.flatMap { $0 < cols.count ? cols[$0] : nil } ?? "")
                .replacingOccurrences(of: "\r\n", with: "、")
                .replacingOccurrences(of: "\n", with: "、")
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

    /// Parses Taiwan MOF official M/D CSV format (`M|載具名稱|載具號碼|發票日期|商店統編|商店名稱|發票號碼|總金額|狀態`, `D|發票號碼|小計|品名`).
    private static func parseOfficialMOFMasterDetailRows(_ rows: [[String]]) -> [ParsedInvoice] {
        struct MasterDraft {
            let invoiceNumber: String
            let date: Date
            let sellerName: String
            let amount: Double
            var items: [String]
        }

        var drafts: [MasterDraft] = []
        var indexByNumber: [String: Int] = [:]

        for cols in rows {
            let tag = cols.first?.trimmingCharacters(in: .whitespacesAndNewlines).uppercased() ?? ""
            if tag == "M", cols.count >= 8 {
                let invNo = cols[6].replacingOccurrences(of: "-", with: "").trimmingCharacters(in: .whitespacesAndNewlines).uppercased()
                guard isValidInvoiceNumber(invNo), indexByNumber[invNo] == nil else { continue }
                guard let amount = CurrencyFormatter.parsePositiveAmount(cols[7]) else { continue }
                let date = parseFlexibleDate(cols[3]) ?? .now
                let seller = cols[5].trimmingCharacters(in: .whitespacesAndNewlines)
                indexByNumber[invNo] = drafts.count
                drafts.append(MasterDraft(
                    invoiceNumber: invNo,
                    date: date,
                    sellerName: seller.isEmpty ? "載具商店" : seller,
                    amount: amount,
                    items: []
                ))
            } else if tag == "D", cols.count >= 4 {
                let invNo = cols[1].replacingOccurrences(of: "-", with: "").trimmingCharacters(in: .whitespacesAndNewlines).uppercased()
                let itemName = cols[3].trimmingCharacters(in: .whitespacesAndNewlines)
                if let idx = indexByNumber[invNo], !itemName.isEmpty {
                    drafts[idx].items.append(itemName)
                }
            }
        }

        return drafts.map {
            ParsedInvoice(
                invoiceNumber: $0.invoiceNumber,
                date: $0.date,
                sellerName: $0.sellerName,
                amount: $0.amount,
                itemsSummary: $0.items.joined(separator: "、")
            )
        }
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
              (1...12).contains(month),
              let day = Int(yyyMMdd.suffix(2)),
              (1...31).contains(day) else {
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
            if let idx = headers.firstIndex(where: { $0.caseInsensitiveCompare(candidate) == .orderedSame }) {
                return idx
            }
            if let idx = headers.firstIndex(where: { $0.localizedCaseInsensitiveContains(candidate) }) {
                return idx
            }
        }
        return nil
    }

    /// RFC 4180 compliant CSV row & field tokenizer supporting multi-line quoted cells, `""` escaped quotes, and `|` MOF delimiters.
    private static func parseCSVRows(_ text: String) -> [[String]] {
        let firstLine = text.prefix(while: { $0 != "\n" && $0 != "\r" })
        let delimiter: Character = (!firstLine.contains(",") && firstLine.contains("|")) ? "|" : ","

        var rows: [[String]] = []
        var currentRow: [String] = []
        var currentField = ""
        var insideQuotes = false
        let chars = Array(text)
        var i = 0

        while i < chars.count {
            let ch = chars[i]
            if insideQuotes {
                if ch == "\"" {
                    if i + 1 < chars.count && chars[i + 1] == "\"" {
                        currentField.append("\"")
                        i += 2
                        continue
                    } else {
                        insideQuotes = false
                    }
                } else {
                    currentField.append(ch)
                }
            } else {
                if ch == "\"" {
                    insideQuotes = true
                } else if ch == delimiter {
                    currentRow.append(currentField)
                    currentField = ""
                } else if ch == "\r" {
                    currentRow.append(currentField)
                    currentField = ""
                    rows.append(currentRow)
                    currentRow = []
                    if i + 1 < chars.count && chars[i + 1] == "\n" {
                        i += 1
                    }
                } else if ch == "\n" {
                    currentRow.append(currentField)
                    currentField = ""
                    rows.append(currentRow)
                    currentRow = []
                } else {
                    currentField.append(ch)
                }
            }
            i += 1
        }

        if !currentField.isEmpty || !currentRow.isEmpty {
            currentRow.append(currentField)
            rows.append(currentRow)
        }
        return rows
    }
}
