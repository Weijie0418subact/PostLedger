import Foundation
import SwiftData

/// A single transaction or reconciliation adjustment belonging strictly to one wallet.
/// For `.income` and `.expense`, `amount` is always non-negative.
/// For `.reconciliation`, `amount` is a signed delta (`actual - book`).
@Model
final class TransactionRecord {
    @Attribute(.unique) var id: UUID
    var walletTypeRaw: String
    var kindRaw: String
    var amount: Double
    var date: Date
    var categoryName: String
    var categoryIcon: String
    var isTransport: Bool
    var note: String
    var merchant: String
    var sourceRaw: String
    var rawNotificationText: String?
    var needsReview: Bool
    var linkedInvoiceNumber: String?
    var actualBalanceSnapshot: Double?
    var bookBalanceSnapshot: Double?

    // Optional v2 fields for multi-bank account linkage & lossless migration
    var walletAccountID: UUID?
    var walletNameSnapshot: String?

    var walletType: WalletType {
        get { WalletType(rawValue: walletTypeRaw) ?? .cash }
        set { walletTypeRaw = newValue.rawValue }
    }

    var kind: TransactionKind {
        get { TransactionKind(rawValue: kindRaw) ?? .expense }
        set { kindRaw = newValue.rawValue }
    }

    var source: TransactionSource {
        get { TransactionSource(rawValue: sourceRaw) ?? .manual }
        set { sourceRaw = newValue.rawValue }
    }

    var displayWalletBadge: String {
        if let snap = walletNameSnapshot?.trimmingCharacters(in: .whitespacesAndNewlines), !snap.isEmpty {
            return snap
        }
        return walletType.shortName
    }

    /// Signed impact on wallet balance.
    var signedImpact: Double {
        switch kind {
        case .income:
            return abs(amount)
        case .expense:
            return -abs(amount)
        case .reconciliation:
            return amount
        }
    }

    init(
        id: UUID = UUID(),
        walletType: WalletType,
        kind: TransactionKind,
        amount: Double,
        date: Date = .now,
        categoryName: String,
        categoryIcon: String = "tag.fill",
        isTransport: Bool = false,
        note: String = "",
        merchant: String = "",
        source: TransactionSource = .manual,
        rawNotificationText: String? = nil,
        needsReview: Bool = false,
        linkedInvoiceNumber: String? = nil,
        actualBalanceSnapshot: Double? = nil,
        bookBalanceSnapshot: Double? = nil,
        walletAccountID: UUID? = nil,
        walletNameSnapshot: String? = nil
    ) {
        self.id = id
        self.walletTypeRaw = walletType.rawValue
        self.kindRaw = kind.rawValue
        self.amount = kind == .reconciliation ? amount : abs(amount)
        self.date = date
        self.categoryName = categoryName
        self.categoryIcon = categoryIcon
        self.isTransport = isTransport
        self.note = note
        self.merchant = merchant
        self.sourceRaw = source.rawValue
        self.rawNotificationText = rawNotificationText
        self.needsReview = needsReview
        self.linkedInvoiceNumber = linkedInvoiceNumber
        self.actualBalanceSnapshot = actualBalanceSnapshot
        self.bookBalanceSnapshot = bookBalanceSnapshot
        self.walletAccountID = walletAccountID
        self.walletNameSnapshot = walletNameSnapshot
    }
}
