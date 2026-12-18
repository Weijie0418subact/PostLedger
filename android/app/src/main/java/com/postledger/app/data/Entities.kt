package com.postledger.app.data

import androidx.room.Entity
import androidx.room.PrimaryKey
import java.util.UUID
import kotlin.math.abs

@Entity(tableName = "wallet_accounts")
data class WalletAccountEntity(
    @PrimaryKey val id: String = UUID.randomUUID().toString(),
    val walletTypeRaw: String,
    val name: String,
    val initialBalance: Double = 0.0,
    val createdAtMillis: Long = System.currentTimeMillis(),
    val lastReconciledAtMillis: Long? = null,
    val isVisibleOnDashboard: Boolean = true,
    val isShortcutTarget: Boolean = false,
    val sortOrder: Int = 0
) {
    val walletType: WalletType get() = WalletType.fromRaw(walletTypeRaw)
}

@Entity(tableName = "categories")
data class CategoryItemEntity(
    @PrimaryKey val id: String = UUID.randomUUID().toString(),
    val name: String,
    val iconKey: String,
    val colorHex: String = "#157F63",
    val isIncome: Boolean = false,
    val isTransport: Boolean = false,
    val sortOrder: Int = 0,
    val isSystemDefault: Boolean = true,
    val isArchived: Boolean = false
)

@Entity(tableName = "transactions")
data class TransactionRecordEntity(
    @PrimaryKey val id: String = UUID.randomUUID().toString(),
    val walletTypeRaw: String,
    val kindRaw: String,
    val amount: Double,
    val dateMillis: Long = System.currentTimeMillis(),
    val categoryName: String,
    val categoryIcon: String = "tag",
    val isTransport: Boolean = false,
    val note: String = "",
    val merchant: String = "",
    val sourceRaw: String = TransactionSource.MANUAL.rawValue,
    val rawNotificationText: String? = null,
    val needsReview: Boolean = false,
    val linkedInvoiceNumber: String? = null,
    val actualBalanceSnapshot: Double? = null,
    val bookBalanceSnapshot: Double? = null,
    val walletAccountId: String? = null,
    val walletNameSnapshot: String? = null,
    val transferGroupId: String? = null,
    val excludeFromIncomeExpense: Boolean = false
) {
    val walletType: WalletType get() = WalletType.fromRaw(walletTypeRaw)
    val kind: TransactionKind get() = TransactionKind.fromRaw(kindRaw)
    val source: TransactionSource get() = TransactionSource.fromRaw(sourceRaw)

    val isVisibleInLedger: Boolean
        get() = kind != TransactionKind.TRANSFER && !excludeFromIncomeExpense

    val countsAsLedgerExpense: Boolean
        get() = kind == TransactionKind.EXPENSE && !excludeFromIncomeExpense

    val countsAsLedgerIncome: Boolean
        get() = kind == TransactionKind.INCOME && !excludeFromIncomeExpense

    val displayWalletBadge: String
        get() {
            if (excludeFromIncomeExpense) return "僅計交通"
            val snap = walletNameSnapshot?.trim().orEmpty()
            return snap.ifEmpty { walletType.shortName }
        }

    val signedImpact: Double
        get() {
            if (excludeFromIncomeExpense) return 0.0
            return when (kind) {
                TransactionKind.INCOME -> abs(amount)
                TransactionKind.EXPENSE -> -abs(amount)
                TransactionKind.RECONCILIATION, TransactionKind.TRANSFER -> amount
            }
        }
}

@Entity(tableName = "transit_cards")
data class TransitCardEntity(
    @PrimaryKey val id: String = UUID.randomUUID().toString(),
    val name: String,
    val balance: Double = 0.0,
    val cardNote: String = "",
    val cardNickname: String? = null,
    val customImagePath: String? = null,
    val presetStyleRaw: String = TransitCardPresetStyle.OCEAN_METRO.rawValue,
    val sortOrder: Int = 0,
    val createdAtMillis: Long = System.currentTimeMillis(),
    val updatedAtMillis: Long = System.currentTimeMillis()
) {
    val presetStyle: TransitCardPresetStyle get() = TransitCardPresetStyle.fromRaw(presetStyleRaw)

    val displayTitle: String
        get() {
            val base = name.trim()
            val nick = cardNickname?.trim().orEmpty()
            if (nick.isNotEmpty()) {
                return if (base.isEmpty()) nick else "$base-$nick"
            }
            val note = cardNote.trim()
            if (note.isNotEmpty()) {
                return if (base.isEmpty()) note else "$base-$note"
            }
            return base
        }

    val secondaryNote: String
        get() {
            val nick = cardNickname?.trim().orEmpty()
            val note = cardNote.trim()
            return if (nick.isNotEmpty() && note.isNotEmpty()) note else ""
        }
}

@Entity(tableName = "invoices")
data class InvoiceRecordEntity(
    @PrimaryKey val id: String = UUID.randomUUID().toString(),
    val invoiceNumber: String,
    val dateMillis: Long = System.currentTimeMillis(),
    val sellerName: String,
    val amount: Double,
    val itemsSummary: String = "",
    val statusRaw: String = InvoiceStatus.PENDING.rawValue,
    val ignoreReason: String = "",
    val importedWalletRaw: String? = null,
    val importedWalletAccountId: String? = null,
    val importedWalletName: String? = null,
    val linkedTransactionId: String? = null
) {
    val status: InvoiceStatus get() = InvoiceStatus.fromRaw(statusRaw)
}

@Entity(tableName = "subscription_rules")
data class SubscriptionRuleEntity(
    @PrimaryKey val id: String = UUID.randomUUID().toString(),
    val name: String,
    val amount: Double,
    val billingDay: Int,
    val categoryName: String = "娛樂／訂閱",
    val note: String = "",
    val isEnabled: Boolean = true,
    val createdAtMillis: Long = System.currentTimeMillis()
)
