import Foundation

enum EInvoiceAPIError: LocalizedError {
    case notConfigured
    case invalidEndpoint
    case serverError(String)
    case decodingFailed

    var errorDescription: String? {
        switch self {
        case .notConfigured:
            "尚未設定載具同步 API 位址與驗證碼。因財政部官方 API 僅核發予具備營業登記與 ISO 27001 資安認證之單位，個人使用者建議直接使用 QR Code 掃描或 CSV 匯入發票。"
        case .invalidEndpoint:
            "API 網址格式不正確，請確認為 https:// 開頭。"
        case .serverError(let detail):
            "載具同步失敗：\(detail)"
        case .decodingFailed:
            "回傳資料格式不符合預期 JSON 格式。"
        }
    }
}

/// Optional JSON API client for users who operate their own authorized proxy / personal server.
struct EInvoiceAPIService: Sendable {
    private struct RemoteInvoicePayload: Decodable {
        let invNum: String
        let invDate: String
        let sellerName: String?
        let amount: Double
        let details: String?
    }

    private struct RemoteEnvelope: Decodable {
        let details: [RemoteInvoicePayload]?
        let invoices: [RemoteInvoicePayload]?
    }

    static func fetchInvoices(
        endpointURLString: String,
        cardNumber: String,
        verifyCode: String
    ) async throws -> [ParsedInvoice] {
        let trimmedURL = endpointURLString.trimmingCharacters(in: .whitespacesAndNewlines)
        guard !trimmedURL.isEmpty, !cardNumber.isEmpty else {
            throw EInvoiceAPIError.notConfigured
        }
        guard let url = URL(string: trimmedURL), url.scheme?.lowercased() == "https" else {
            throw EInvoiceAPIError.invalidEndpoint
        }

        var request = URLRequest(url: url)
        request.httpMethod = "POST"
        request.setValue("application/json", forHTTPHeaderField: "Content-Type")
        let body: [String: String] = [
            "cardNo": cardNumber,
            "cardEncrypt": verifyCode
        ]
        request.httpBody = try JSONEncoder().encode(body)

        let (data, response) = try await URLSession.shared.data(for: request)
        if let http = response as? HTTPURLResponse, !(200...299).contains(http.statusCode) {
            throw EInvoiceAPIError.serverError("HTTP \(http.statusCode)")
        }

        let decoder = JSONDecoder()
        if let list = try? decoder.decode([RemoteInvoicePayload].self, from: data) {
            return mapPayloads(list)
        }
        if let envelope = try? decoder.decode(RemoteEnvelope.self, from: data) {
            return mapPayloads(envelope.invoices ?? envelope.details ?? [])
        }
        throw EInvoiceAPIError.decodingFailed
    }

    private static func mapPayloads(_ payloads: [RemoteInvoicePayload]) -> [ParsedInvoice] {
        payloads.compactMap { item in
            guard item.amount.isFinite, item.amount > 0 else { return nil }
            let invNo = item.invNum.trimmingCharacters(in: .whitespacesAndNewlines).uppercased()
            guard EInvoiceParser.isValidInvoiceNumber(invNo) else { return nil }
            let date = EInvoiceParser.parseFlexibleDate(item.invDate) ?? .now
            return ParsedInvoice(
                invoiceNumber: invNo,
                date: date,
                sellerName: item.sellerName ?? "載具商店",
                amount: item.amount,
                itemsSummary: item.details ?? ""
            )
        }
    }
}
