import Foundation
import SwiftData

/// A single transaction, transfer leg, or reconciliation adjustment belonging strictly to one wallet.
/// For `.income` and `.expense`, `amount` is always non-negative.
/// For `.reconciliation` and `.transfer`, `amount` is a signed delta (`actual - book`, or `-` out / `+` in).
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

    // Optional v1.3 fields (kept Optional for lossless SwiftData lightweight migration)
    var transferGroupID: UUID?
    var excludeFromIncomeExpense: Bool?

    // Optional v3.0 field for wall-clock creation timestamp (accurate duplicate push detection)
    var createdAt: Date?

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

    /// True when this record is tracked ONLY for transport ticket totals (e.g. paid by parents)
    /// and excluded from personal wallet balances, 收支明細, and general income/expense stats.
    var isExcludedFromIncomeExpense: Bool {
        get { excludeFromIncomeExpense ?? false }
        set { excludeFromIncomeExpense = newValue }
    }

    /// True when this record should appear in 收支明細 and Today's ledger section.
    var isVisibleInLedger: Bool {
        kind != .transfer && !isExcludedFromIncomeExpense
    }

    /// True when this record counts toward monthly/weekly/category expense totals.
    var countsAsLedgerExpense: Bool {
        kind == .expense && !isExcludedFromIncomeExpense
    }

    /// True when this record counts toward monthly/weekly income totals.
    var countsAsLedgerIncome: Bool {
        kind == .income && !isExcludedFromIncomeExpense
    }

    var displayWalletBadge: String {
        if isExcludedFromIncomeExpense {
            return "僅計交通"
        }
        if let snap = walletNameSnapshot?.trimmingCharacters(in: .whitespacesAndNewlines), !snap.isEmpty {
            return snap
        }
        return walletType.shortName
    }

    /// Signed impact on wallet balance.
    var signedImpact: Double {
        guard amount.isFinite else { return 0 }
        if isExcludedFromIncomeExpense {
            return 0
        }
        switch kind {
        case .income:
            return abs(amount)
        case .expense:
            return -abs(amount)
        case .reconciliation, .transfer:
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
        walletNameSnapshot: String? = nil,
        transferGroupID: UUID? = nil,
        excludeFromIncomeExpense: Bool? = nil,
        createdAt: Date? = .now
    ) {
        let safeAmount = amount.isFinite ? amount : 0
        self.id = id
        self.walletTypeRaw = walletType.rawValue
        self.kindRaw = kind.rawValue
        self.amount = (kind == .reconciliation || kind == .transfer) ? safeAmount : abs(safeAmount)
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
        self.transferGroupID = transferGroupID
        self.excludeFromIncomeExpense = excludeFromIncomeExpense
        self.createdAt = createdAt
    }
}
