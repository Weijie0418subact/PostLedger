import Foundation
import SwiftData

/// A Taiwan e-invoice record imported via QR Code, CSV, API, or manual entry.
/// Users can confirm into Bank/Cash, mark as ignored (e.g., paid by family), or delete.
@Model
final class InvoiceRecord {
    @Attribute(.unique) var id: UUID
    var invoiceNumber: String
    var date: Date
    var sellerName: String
    var amount: Double
    var itemsSummary: String
    var statusRaw: String
    var ignoreReason: String
    var importedWalletRaw: String?
    var linkedTransactionID: UUID?
    var createdAt: Date

    // Optional v2 fields for multi-bank account linkage
    var importedWalletAccountID: UUID?
    var importedWalletName: String?

    var status: InvoiceStatus {
        get { InvoiceStatus(rawValue: statusRaw) ?? .pending }
        set { statusRaw = newValue.rawValue }
    }

    var importedWallet: WalletType? {
        get { importedWalletRaw.flatMap(WalletType.init(rawValue:)) }
        set { importedWalletRaw = newValue?.rawValue }
    }

    init(
        id: UUID = UUID(),
        invoiceNumber: String,
        date: Date = .now,
        sellerName: String,
        amount: Double,
        itemsSummary: String = "",
        status: InvoiceStatus = .pending,
        ignoreReason: String = "",
        importedWallet: WalletType? = nil,
        linkedTransactionID: UUID? = nil,
        createdAt: Date = .now,
        importedWalletAccountID: UUID? = nil,
        importedWalletName: String? = nil
    ) {
        self.id = id
        self.invoiceNumber = invoiceNumber
        self.date = date
        self.sellerName = sellerName
        self.amount = abs(amount)
        self.itemsSummary = itemsSummary
        self.statusRaw = status.rawValue
        self.ignoreReason = ignoreReason
        self.importedWalletRaw = importedWallet?.rawValue
        self.linkedTransactionID = linkedTransactionID
        self.createdAt = createdAt
        self.importedWalletAccountID = importedWalletAccountID
        self.importedWalletName = importedWalletName
    }
}
