package com.postledger.app.service

import com.postledger.app.data.TransactionKind
import com.postledger.app.data.TransactionRecordEntity
import com.postledger.app.data.TransitCardEntity
import com.postledger.app.data.TransportQuarter
import com.postledger.app.data.WalletAccountEntity
import com.postledger.app.data.WalletType
import java.text.DecimalFormat
import java.time.DayOfWeek
import java.time.Instant
import java.time.LocalDate
import java.time.ZoneId
import java.time.temporal.TemporalAdjusters
import java.time.temporal.WeekFields
import java.util.UUID
import kotlin.math.abs
import kotlin.math.max
import kotlin.math.roundToLong

object CurrencyFormatter {
    private val wholeFormat = DecimalFormat("#,##0")
    private val decimalFormat = DecimalFormat("#,##0.##")

    fun format(amount: Double, showSign: Boolean = false): String {
        if (!amount.isFinite()) return "NT$ 0"
        val rounded = kotlin.math.round(amount * 100.0) / 100.0
        if (abs(rounded) < 0.005) return "NT$ 0"
        val absVal = abs(rounded)
        val isWhole = abs(absVal - kotlin.math.round(absVal)) < 0.0001
        val numberStr = if (isWhole) wholeFormat.format(absVal) else decimalFormat.format(absVal)
        val base = "NT$ $numberStr"
        return if (showSign) {
            if (rounded > 0) "+$base" else "-$base"
        } else {
            if (rounded < 0) "-$base" else base
        }
    }

    fun editableString(value: Double): String {
        if (!value.isFinite()) return "0"
        val rounded = kotlin.math.round(value * 100.0) / 100.0
        if (abs(rounded) < 0.005) return "0"
        return if (abs(rounded - kotlin.math.round(rounded)) < 0.0001) {
            rounded.roundToLong().toString()
        } else {
            decimalFormat.format(rounded).replace(",", "")
        }
    }

    fun parseAmount(raw: String): Double? {
        val cleaned = raw.replace(",", "").replace("NT$", "", ignoreCase = true).replace("$", "").trim()
        if (cleaned.isEmpty()) return null
        return cleaned.toDoubleOrNull()?.takeIf { it.isFinite() }
    }

    fun parsePositiveAmount(raw: String): Double? =
        parseAmount(raw)?.takeIf { it > 0.0 }
}

data class WalletSummary(
    val currentBalance: Double,
    val monthlyIncome: Double,
    val monthlyExpense: Double,
    val totalReconciliationAdjustment: Double,
    val pendingReviewCount: Int
)

data class TotalAssetsSummary(
    val total: Double,
    val bankTotal: Double,
    val cashTotal: Double,
    val transitTotal: Double
)

data class TransportSubBreakdown(
    val categoryName: String,
    val icon: String,
    val total: Double
)

data class TransportQuarterStat(
    val quarter: TransportQuarter,
    val total: Double,
    val fuelTotal: Double,
    val ticketTotal: Double,
    val otherTransportTotal: Double,
    val breakdown: List<TransportSubBreakdown>,
    val recordCount: Int
)

data class TransportMonthStat(
    val month: Int,
    val label: String,
    val total: Double,
    val fuelTotal: Double,
    val ticketTotal: Double,
    val otherTransportTotal: Double,
    val recordCount: Int
)

data class CategoryStat(
    val categoryName: String,
    val icon: String,
    val isTransport: Boolean,
    val total: Double,
    val percentage: Double,
    val count: Int
)

data class WeekBounds(
    val start: LocalDate,
    val sunday: LocalDate,
    val startMillis: Long,
    val endExclusiveMillis: Long,
    val weekOfYear: Int,
    val yearForWeekOfYear: Int
)

object LedgerCalculations {
    val railAndBusTicketNames: Set<String> = setOf(
        "台鐵", "高鐵", "捷運", "輕軌", "公車／客運", "車票"
    )

    private val otherTransportNames: Set<String> = setOf(
        "油費", "交通", "停車／過路費", "車輛保養／維修", "計程車／共享運具"
    )

    fun isTransportCategoryName(name: String): Boolean =
        name in railAndBusTicketNames || name in otherTransportNames

    fun primaryBankId(wallets: List<WalletAccountEntity>): String? {
        val banks = wallets.filter { it.walletType == WalletType.BANK }
        return banks.firstOrNull { it.isShortcutTarget }?.id ?: banks.firstOrNull()?.id
    }

    fun primaryCashId(wallets: List<WalletAccountEntity>): String? {
        val cashWallets = wallets
            .filter { it.walletType == WalletType.CASH }
            .sortedWith(compareBy<WalletAccountEntity> { it.sortOrder }.thenBy { it.createdAtMillis })
        return cashWallets.firstOrNull()?.id
    }

    fun matches(
        tx: TransactionRecordEntity,
        wallet: WalletAccountEntity,
        allWallets: List<WalletAccountEntity> = emptyList()
    ): Boolean {
        if (tx.walletAccountId != null) {
            return tx.walletAccountId == wallet.id
        }
        if (wallet.walletType == WalletType.CASH) {
            if (allWallets.isEmpty()) {
                return tx.walletType == WalletType.CASH
            }
            return tx.walletType == WalletType.CASH && wallet.id == primaryCashId(allWallets)
        }
        if (allWallets.isEmpty()) {
            return tx.walletType == WalletType.BANK
        }
        return tx.walletType == WalletType.BANK && wallet.id == primaryBankId(allWallets)
    }

    fun balance(
        wallet: WalletAccountEntity,
        transactions: List<TransactionRecordEntity>,
        allWallets: List<WalletAccountEntity> = emptyList()
    ): Double {
        val net = transactions
            .filter { matches(it, wallet, allWallets) }
            .sumOf { it.signedImpact }
        return wallet.initialBalance + net
    }

    fun summary(
        wallet: WalletAccountEntity,
        transactions: List<TransactionRecordEntity>,
        allWallets: List<WalletAccountEntity> = emptyList(),
        referenceDate: LocalDate = LocalDate.now(),
        zoneId: ZoneId = ZoneId.systemDefault()
    ): WalletSummary {
        val matching = transactions.filter { matches(it, wallet, allWallets) }
        val currentBalance = wallet.initialBalance + matching.sumOf { it.signedImpact }

        val monthly = matching.filter {
            val d = Instant.ofEpochMilli(it.dateMillis).atZone(zoneId).toLocalDate()
            d.year == referenceDate.year && d.monthValue == referenceDate.monthValue
        }

        return WalletSummary(
            currentBalance = currentBalance,
            monthlyIncome = monthly.filter { it.countsAsLedgerIncome }.sumOf { abs(it.amount) },
            monthlyExpense = monthly.filter { it.countsAsLedgerExpense }.sumOf { abs(it.amount) },
            totalReconciliationAdjustment = matching.filter { it.kind == TransactionKind.RECONCILIATION }.sumOf { it.amount },
            pendingReviewCount = matching.count { it.needsReview }
        )
    }

    fun totalAssets(
        wallets: List<WalletAccountEntity>,
        transitCards: List<TransitCardEntity>,
        transactions: List<TransactionRecordEntity>
    ): TotalAssetsSummary {
        val bankTotal = wallets
            .filter { it.walletType == WalletType.BANK && it.isVisibleOnDashboard }
            .sumOf { balance(it, transactions, wallets) }
        val cashTotal = wallets
            .filter { it.walletType == WalletType.CASH && it.isVisibleOnDashboard }
            .sumOf { balance(it, transactions, wallets) }
        val transitTotal = transitCards.sumOf { it.balance }
        return TotalAssetsSummary(
            total = bankTotal + cashTotal + transitTotal,
            bankTotal = bankTotal,
            cashTotal = cashTotal,
            transitTotal = transitTotal
        )
    }

    fun filteredTransportExpenses(
        transactions: List<TransactionRecordEntity>,
        year: Int,
        walletAccountIdFilter: String? = null,
        allWallets: List<WalletAccountEntity> = emptyList(),
        zoneId: ZoneId = ZoneId.systemDefault()
    ): List<TransactionRecordEntity> {
        return transactions.filter { tx ->
            if (tx.kind != TransactionKind.EXPENSE) return@filter false
            if (!tx.isTransport && !isTransportCategoryName(tx.categoryName)) return@filter false
            if (walletAccountIdFilter != null) {
                if (tx.excludeFromIncomeExpense) return@filter false
                val target = allWallets.firstOrNull { it.id == walletAccountIdFilter }
                if (target != null) {
                    if (!matches(tx, target, allWallets)) return@filter false
                } else if (tx.walletAccountId != walletAccountIdFilter) {
                    return@filter false
                }
            }
            val d = Instant.ofEpochMilli(tx.dateMillis).atZone(zoneId).toLocalDate()
            d.year == year
        }
    }

    fun transportQuarterlyStats(
        transactions: List<TransactionRecordEntity>,
        year: Int,
        walletAccountIdFilter: String? = null,
        allWallets: List<WalletAccountEntity> = emptyList(),
        zoneId: ZoneId = ZoneId.systemDefault()
    ): List<TransportQuarterStat> {
        val expenses = filteredTransportExpenses(transactions, year, walletAccountIdFilter, allWallets, zoneId)
        return TransportQuarter.entries.map { quarter ->
            val qRecords = expenses.filter {
                val month = Instant.ofEpochMilli(it.dateMillis).atZone(zoneId).monthValue
                month in quarter.months
            }
            val total = qRecords.sumOf { abs(it.amount) }
            val fuel = qRecords.filter { it.categoryName == "油費" }.sumOf { abs(it.amount) }
            val ticket = qRecords.filter { it.categoryName in railAndBusTicketNames }.sumOf { abs(it.amount) }
            val other = max(0.0, total - fuel - ticket)
            val breakdown = qRecords.groupBy { it.categoryName }
                .map { (name, list) ->
                    TransportSubBreakdown(
                        categoryName = name,
                        icon = list.firstOrNull()?.categoryIcon ?: "car",
                        total = list.sumOf { abs(it.amount) }
                    )
                }
                .sortedByDescending { it.total }
            TransportQuarterStat(
                quarter = quarter,
                total = total,
                fuelTotal = fuel,
                ticketTotal = ticket,
                otherTransportTotal = other,
                breakdown = breakdown,
                recordCount = qRecords.size
            )
        }
    }

    fun transportMonthlyStats(
        transactions: List<TransactionRecordEntity>,
        year: Int,
        walletAccountIdFilter: String? = null,
        allWallets: List<WalletAccountEntity> = emptyList(),
        zoneId: ZoneId = ZoneId.systemDefault()
    ): List<TransportMonthStat> {
        val expenses = filteredTransportExpenses(transactions, year, walletAccountIdFilter, allWallets, zoneId)
        return (1..12).map { month ->
            val mRecords = expenses.filter {
                Instant.ofEpochMilli(it.dateMillis).atZone(zoneId).monthValue == month
            }
            val total = mRecords.sumOf { abs(it.amount) }
            val fuel = mRecords.filter { it.categoryName == "油費" }.sumOf { abs(it.amount) }
            val ticket = mRecords.filter { it.categoryName in railAndBusTicketNames }.sumOf { abs(it.amount) }
            val other = max(0.0, total - fuel - ticket)
            TransportMonthStat(
                month = month,
                label = "${month}月",
                total = total,
                fuelTotal = fuel,
                ticketTotal = ticket,
                otherTransportTotal = other,
                recordCount = mRecords.size
            )
        }
    }

    fun transportTicketRecords(
        transactions: List<TransactionRecordEntity>,
        year: Int,
        walletAccountIdFilter: String? = null,
        allWallets: List<WalletAccountEntity> = emptyList(),
        zoneId: ZoneId = ZoneId.systemDefault()
    ): List<TransactionRecordEntity> =
        filteredTransportExpenses(transactions, year, walletAccountIdFilter, allWallets, zoneId)
            .filter { it.categoryName in railAndBusTicketNames }

    fun categorySpendingStats(
        transactions: List<TransactionRecordEntity>,
        year: Int,
        month: Int? = null,
        walletAccountIdFilter: String? = null,
        allWallets: List<WalletAccountEntity> = emptyList(),
        zoneId: ZoneId = ZoneId.systemDefault()
    ): List<CategoryStat> {
        val filtered = transactions.filter { tx ->
            if (!tx.countsAsLedgerExpense) return@filter false
            if (walletAccountIdFilter != null) {
                val target = allWallets.firstOrNull { it.id == walletAccountIdFilter }
                if (target != null) {
                    if (!matches(tx, target, allWallets)) return@filter false
                } else if (tx.walletAccountId != walletAccountIdFilter) {
                    return@filter false
                }
            }
            val d = Instant.ofEpochMilli(tx.dateMillis).atZone(zoneId).toLocalDate()
            if (d.year != year) return@filter false
            if (month != null && d.monthValue != month) return@filter false
            true
        }
        val grandTotal = filtered.sumOf { abs(it.amount) }
        if (grandTotal <= 0.0) return emptyList()
        return filtered.groupBy { it.categoryName }
            .map { (name, list) ->
                val sum = list.sumOf { abs(it.amount) }
                CategoryStat(
                    categoryName = name,
                    icon = list.firstOrNull()?.categoryIcon ?: "tag",
                    isTransport = list.any { it.isTransport } || isTransportCategoryName(name),
                    total = sum,
                    percentage = (sum / grandTotal) * 100.0,
                    count = list.size
                )
            }
            .sortedByDescending { it.total }
    }

    fun weekBounds(
        date: LocalDate,
        zoneId: ZoneId = ZoneId.systemDefault()
    ): WeekBounds {
        val monday = date.with(TemporalAdjusters.previousOrSame(DayOfWeek.MONDAY))
        val sunday = monday.plusDays(6)
        val nextMonday = monday.plusDays(7)
        val weekFields = WeekFields.ISO
        return WeekBounds(
            start = monday,
            sunday = sunday,
            startMillis = monday.atStartOfDay(zoneId).toInstant().toEpochMilli(),
            endExclusiveMillis = nextMonday.atStartOfDay(zoneId).toInstant().toEpochMilli(),
            weekOfYear = monday.get(weekFields.weekOfWeekBasedYear()),
            yearForWeekOfYear = monday.get(weekFields.weekBasedYear())
        )
    }

    fun parseTaiwanDiscountMultiplier(rawText: String): Double? {
        val cleaned = rawText
            .replace("折", "")
            .replace("%", "")
            .trim()
        val value = cleaned.toDoubleOrNull() ?: return null
        if (value <= 0.0) return null
        return when {
            value < 1.0 -> value
            value < 10.0 -> value / 10.0
            value <= 100.0 -> value / 100.0
            else -> null
        }
    }

    fun computeTicketPrice(
        baseAmount: Double,
        isNonReservedSeat: Boolean,
        nonReservedDeduction: Double,
        isDiscountEnabled: Boolean,
        discountText: String
    ): Double {
        val clampedBase = max(0.0, baseAmount)
        val afterSeat = if (isNonReservedSeat) max(0.0, clampedBase - max(0.0, nonReservedDeduction)) else clampedBase
        if (!isDiscountEnabled) return afterSeat
        val multiplier = parseTaiwanDiscountMultiplier(discountText) ?: return afterSeat
        return (afterSeat * multiplier).roundToLong().toDouble()
    }

    fun migrateLegacyTransfers(transactions: List<TransactionRecordEntity>): List<TransactionRecordEntity> {
        fun isFee(tx: TransactionRecordEntity): Boolean =
            tx.categoryName == "手續費／稅金" || tx.note.contains("手續費")

        val targets = transactions.filter { tx ->
            (tx.kind == TransactionKind.EXPENSE || tx.kind == TransactionKind.INCOME) &&
                !isFee(tx) &&
                (tx.merchant == "錢包互轉" ||
                    (tx.kind == TransactionKind.EXPENSE && tx.note.startsWith("轉至")) ||
                    (tx.kind == TransactionKind.INCOME && tx.note.startsWith("來自")))
        }
        if (targets.isEmpty()) return emptyList()

        val groupMap = mutableMapOf<String, String>()
        val outList = targets.filter { it.kind == TransactionKind.EXPENSE }
        val inMutable = targets.filter { it.kind == TransactionKind.INCOME }.toMutableList()
        for (outTx in outList) {
            val idx = inMutable.indexOfFirst { inTx ->
                abs(abs(outTx.amount) - abs(inTx.amount)) < 0.001 &&
                    abs(outTx.dateMillis - inTx.dateMillis) <= 5_000L
            }
            if (idx >= 0) {
                val gid = UUID.randomUUID().toString()
                groupMap[outTx.id] = gid
                groupMap[inMutable[idx].id] = gid
                inMutable.removeAt(idx)
            }
        }

        return targets.map { tx ->
            val signed = if (tx.kind == TransactionKind.EXPENSE) -abs(tx.amount) else abs(tx.amount)
            tx.copy(
                kindRaw = TransactionKind.TRANSFER.rawValue,
                amount = signed,
                categoryName = "錢包互轉",
                transferGroupId = tx.transferGroupId ?: groupMap[tx.id]
            )
        }
    }

    // MARK: - Meal Time Auto-Suggestion (AOS 2.0.2 parity with iOS)

    /**
     * Pre-selects Breakfast / Lunch / Dinner based on time of day:
     * - 04:00–10:59 -> 早餐費
     * - 11:00–15:59 -> 午餐費
     * - 16:00–03:59 -> 晚餐費
     */
    fun suggestedMealCategory(
        dateMillis: Long = System.currentTimeMillis(),
        zoneId: ZoneId = ZoneId.systemDefault()
    ): String {
        val hour = Instant.ofEpochMilli(dateMillis).atZone(zoneId).hour
        return suggestedMealCategoryForHour(hour)
    }

    fun suggestedMealCategoryForHour(hour: Int): String = when (hour) {
        in 4..10 -> "早餐費"
        in 11..15 -> "午餐費"
        else -> "晚餐費"
    }

    // MARK: - Custom "Other" Category Resolution (AOS 2.0.2 parity with iOS)

    fun isOtherCategoryName(name: String): Boolean {
        val trimmed = name.trim()
        return trimmed == "其他項目" || trimmed == "其他支出" || trimmed == "其他收入"
    }

    fun resolveCategoryName(
        selectedCategoryName: String,
        customOtherInput: String
    ): String {
        if (!isOtherCategoryName(selectedCategoryName)) {
            return selectedCategoryName
        }
        val trimmed = customOtherInput.trim()
        return trimmed.ifEmpty { "其他項目" }
    }
}
