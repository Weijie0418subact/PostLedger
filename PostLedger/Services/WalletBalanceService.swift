import Foundation
import SwiftData

struct WalletSummary: Sendable {
    let currentBalance: Double
    let monthlyIncome: Double
    let monthlyExpense: Double
    let totalReconciliationAdjustment: Double
    let pendingReviewCount: Int
}

struct TotalAssetsSummary: Sendable {
    let total: Double
    let bankTotal: Double
    let cashTotal: Double
    let transitTotal: Double
}

struct TransportSubBreakdown: Identifiable, Sendable {
    var id: String { categoryName }
    let categoryName: String
    let icon: String
    let total: Double
}

struct TransportQuarterStat: Identifiable, Sendable {
    var id: TransportQuarter { quarter }
    let quarter: TransportQuarter
    let total: Double
    let fuelTotal: Double
    let ticketTotal: Double
    let otherTransportTotal: Double
    let breakdown: [TransportSubBreakdown]
    let recordCount: Int
}

struct TransportMonthStat: Identifiable, Sendable {
    var id: Int { month }
    let month: Int
    let label: String
    let total: Double
    let fuelTotal: Double
    let ticketTotal: Double
    let otherTransportTotal: Double
    let recordCount: Int
}

struct CategoryStat: Identifiable, Sendable {
    var id: String { categoryName }
    let categoryName: String
    let icon: String
    let isTransport: Bool
    let total: Double
    let percentage: Double
    let count: Int
}

/// Pure, testable calculations and centralized referential-integrity mutations
/// for multi-bank & multi-cash wallets, total assets, reconciliation deltas, and transport analytics.
enum WalletBalanceService {
    static let railAndBusTicketNames: Set<String> = [
        "台鐵", "高鐵", "捷運", "輕軌", "公車／客運", "車票"
    ]

    static func primaryBankID(in wallets: [WalletAccount]) -> UUID? {
        let banks = wallets
            .filter { $0.walletType == .bank }
            .sorted { ($0.orderIndex, $0.createdAt) < ($1.orderIndex, $1.createdAt) }
        return banks.first(where: { $0.showsOnDashboard && $0.receivesPostShortcut })?.id
            ?? banks.first(where: { $0.receivesPostShortcut })?.id
            ?? banks.first(where: { $0.showsOnDashboard })?.id
            ?? banks.first?.id
    }

    static func primaryCashID(in wallets: [WalletAccount]) -> UUID? {
        let cashWallets = wallets
            .filter { $0.walletType == .cash }
            .sorted { ($0.orderIndex, $0.createdAt) < ($1.orderIndex, $1.createdAt) }
        return cashWallets.first(where: { $0.showsOnDashboard })?.id ?? cashWallets.first?.id
    }

    /// Resolves the best visible wallet for Shortcut / URL quick-add, auto-creating a default wallet if none exists
    /// so quick-add transactions never become orphaned records with `walletAccountID == nil`.
    @MainActor
    static func resolveOrCreateTargetWallet(
        for walletType: WalletType,
        in context: ModelContext
    ) -> WalletAccount {
        let wallets = (try? context.fetch(FetchDescriptor<WalletAccount>(
            sortBy: [SortDescriptor(\.createdAt)]
        ))) ?? []

        if walletType == .bank {
            let banks = wallets
                .filter { $0.walletType == .bank }
                .sorted { ($0.orderIndex, $0.createdAt) < ($1.orderIndex, $1.createdAt) }
            if let target = banks.first(where: { $0.showsOnDashboard && $0.receivesPostShortcut })
                ?? banks.first(where: { $0.showsOnDashboard })
                ?? banks.first {
                return target
            }
            let created = WalletAccount(
                walletType: .bank,
                name: "中華郵政",
                initialBalance: 0,
                isVisibleOnDashboard: true,
                isShortcutTarget: true,
                sortOrder: 0
            )
            context.insert(created)
            return created
        } else {
            let cashWallets = wallets
                .filter { $0.walletType == .cash }
                .sorted { ($0.orderIndex, $0.createdAt) < ($1.orderIndex, $1.createdAt) }
            if let target = cashWallets.first(where: { $0.showsOnDashboard }) ?? cashWallets.first {
                return target
            }
            let created = WalletAccount(
                walletType: .cash,
                name: WalletType.cash.displayName,
                initialBalance: 0,
                isVisibleOnDashboard: true,
                sortOrder: 0
            )
            context.insert(created)
            return created
        }
    }

    // MARK: - Centralized Referential Integrity Mutations

    /// Deletes a transaction while automatically resetting any linked `InvoiceRecord` back to `.pending`
    /// and cleaning up sibling transfer/fee records when applicable.
    @MainActor
    static func deleteTransaction(_ record: TransactionRecord, in context: ModelContext) {
        unlinkInvoiceIfNeeded(for: record, in: context)

        if record.kind == .transfer, let groupID = record.transferGroupID {
            let allTx = (try? context.fetch(FetchDescriptor<TransactionRecord>())) ?? []
            for item in allTx where item.transferGroupID == groupID {
                unlinkInvoiceIfNeeded(for: item, in: context)
                context.delete(item)
            }
        } else {
            context.delete(record)
        }
        try? context.save()
    }

    /// Deletes both principal legs AND any associated interbank fee record of a wallet transfer.
    @MainActor
    static func deleteTransferGroup(
        anchor: TransactionRecord,
        allTransactions: [TransactionRecord],
        in context: ModelContext
    ) {
        if let groupID = anchor.transferGroupID {
            for record in allTransactions where record.transferGroupID == groupID {
                unlinkInvoiceIfNeeded(for: record, in: context)
                context.delete(record)
            }
        } else {
            let oppositeSign: (TransactionRecord) -> Bool = { candidate in
                anchor.amount < 0 ? candidate.amount > 0 : candidate.amount < 0
            }
            if let counterpart = allTransactions.first(where: {
                $0.id != anchor.id &&
                $0.kind == .transfer &&
                oppositeSign($0) &&
                abs(abs($0.amount) - abs(anchor.amount)) < 0.001 &&
                abs($0.date.timeIntervalSince(anchor.date)) <= 5.0
            }) {
                context.delete(counterpart)
            }
            context.delete(anchor)
        }
        try? context.save()
    }

    /// Permanently deletes a wallet account and its transactions while resetting linked invoices to `.pending`.
    @MainActor
    static func permanentlyDeleteWallet(
        _ wallet: WalletAccount,
        allWallets: [WalletAccount],
        allTransactions: [TransactionRecord],
        in context: ModelContext
    ) {
        for tx in allTransactions where matches(transaction: tx, wallet: wallet, allWallets: allWallets) {
            unlinkInvoiceIfNeeded(for: tx, in: context)
            context.delete(tx)
        }
        context.delete(wallet)
        try? context.save()
    }

    /// Updates a wallet's name and synchronizes historical transaction & invoice wallet name snapshots.
    @MainActor
    static func renameWallet(
        _ wallet: WalletAccount,
        to newName: String,
        in context: ModelContext
    ) {
        let trimmed = newName.trimmingCharacters(in: .whitespacesAndNewlines)
        guard !trimmed.isEmpty else { return }
        wallet.name = trimmed

        let walletID: UUID? = wallet.id
        let txDescriptor = FetchDescriptor<TransactionRecord>(
            predicate: #Predicate<TransactionRecord> { $0.walletAccountID == walletID }
        )
        if let matchingTx = try? context.fetch(txDescriptor) {
            for tx in matchingTx where !tx.isExcludedFromIncomeExpense {
                tx.walletNameSnapshot = trimmed
            }
        }

        let invDescriptor = FetchDescriptor<InvoiceRecord>(
            predicate: #Predicate<InvoiceRecord> { $0.importedWalletAccountID == walletID }
        )
        if let matchingInv = try? context.fetch(invDescriptor) {
            for inv in matchingInv {
                inv.importedWalletName = trimmed
            }
        }
    }

    @MainActor
    private static func unlinkInvoiceIfNeeded(for record: TransactionRecord, in context: ModelContext) {
        let invoices = (try? context.fetch(FetchDescriptor<InvoiceRecord>())) ?? []
        let recordID = record.id
        let linkedNo = record.linkedInvoiceNumber
        for invoice in invoices where invoice.linkedTransactionID == recordID || (linkedNo != nil && invoice.invoiceNumber == linkedNo) {
            invoice.status = .pending
            invoice.importedWallet = nil
            invoice.importedWalletAccountID = nil
            invoice.importedWalletName = nil
            invoice.linkedTransactionID = nil
        }
    }

    // MARK: - Balance & Analytics Calculations

    static func matches(
        transaction: TransactionRecord,
        wallet: WalletAccount,
        allWallets: [WalletAccount] = []
    ) -> Bool {
        if let txWalletID = transaction.walletAccountID {
            return txWalletID == wallet.id
        }
        // Legacy v1 fallback when walletAccountID has not been backfilled
        if wallet.walletType == .cash {
            if allWallets.isEmpty {
                return transaction.walletType == .cash
            }
            let primaryID = primaryCashID(in: allWallets)
            return transaction.walletType == .cash && wallet.id == primaryID
        }
        if allWallets.isEmpty {
            return transaction.walletType == .bank
        }
        let primaryID = primaryBankID(in: allWallets)
        return transaction.walletType == .bank && wallet.id == primaryID
    }

    static func balance(
        for wallet: WalletAccount,
        transactions: [TransactionRecord],
        allWallets: [WalletAccount] = []
    ) -> Double {
        let matching = transactions.filter { matches(transaction: $0, wallet: wallet, allWallets: allWallets) }
        let net = matching.reduce(0.0) { $0 + $1.signedImpact }
        let base = wallet.initialBalance.isFinite ? wallet.initialBalance : 0
        return base + net
    }

    static func summary(
        for wallet: WalletAccount,
        transactions: [TransactionRecord],
        allWallets: [WalletAccount] = [],
        month referenceDate: Date = .now,
        calendar: Calendar = .current
    ) -> WalletSummary {
        let matching = transactions.filter { matches(transaction: $0, wallet: wallet, allWallets: allWallets) }
        let base = wallet.initialBalance.isFinite ? wallet.initialBalance : 0
        let currentBalance = base + matching.reduce(0.0) { $0 + $1.signedImpact }

        let targetComponents = calendar.dateComponents([.year, .month], from: referenceDate)
        let monthlyRecords = matching.filter {
            let comps = calendar.dateComponents([.year, .month], from: $0.date)
            return comps.year == targetComponents.year && comps.month == targetComponents.month
        }

        let monthlyIncome = monthlyRecords
            .filter(\.countsAsLedgerIncome)
            .reduce(0.0) { $0 + ($1.amount.isFinite ? abs($1.amount) : 0) }

        let monthlyExpense = monthlyRecords
            .filter(\.countsAsLedgerExpense)
            .reduce(0.0) { $0 + ($1.amount.isFinite ? abs($1.amount) : 0) }

        let totalReconciliation = matching
            .filter { $0.kind == .reconciliation }
            .reduce(0.0) { $0 + ($1.amount.isFinite ? $1.amount : 0) }

        let pendingCount = matching.filter(\.needsReview).count

        return WalletSummary(
            currentBalance: currentBalance,
            monthlyIncome: monthlyIncome,
            monthlyExpense: monthlyExpense,
            totalReconciliationAdjustment: totalReconciliation,
            pendingReviewCount: pendingCount
        )
    }

    static func totalAssets(
        wallets: [WalletAccount],
        transitCards: [TransitCard],
        transactions: [TransactionRecord]
    ) -> TotalAssetsSummary {
        let visibleBanks = wallets.filter { $0.walletType == .bank && $0.showsOnDashboard }
        let bankTotal = visibleBanks.reduce(0.0) { partial, wallet in
            partial + balance(for: wallet, transactions: transactions, allWallets: wallets)
        }

        let visibleCashWallets = wallets.filter { $0.walletType == .cash && $0.showsOnDashboard }
        let cashTotal = visibleCashWallets.reduce(0.0) { partial, wallet in
            partial + balance(for: wallet, transactions: transactions, allWallets: wallets)
        }

        let transitTotal = transitCards.reduce(0.0) { $0 + ($1.balance.isFinite ? $1.balance : 0) }

        return TotalAssetsSummary(
            total: bankTotal + cashTotal + transitTotal,
            bankTotal: bankTotal,
            cashTotal: cashTotal,
            transitTotal: transitTotal
        )
    }

    /// Computes quarterly transport totals for:
    /// 假1 (1-2月), 上 (3-6月), 假2 (7-8月), 下 (9-12月).
    static func transportQuarterlyStats(
        transactions: [TransactionRecord],
        year: Int,
        walletFilter: WalletType? = nil,
        walletAccountIDFilter: UUID? = nil,
        allWallets: [WalletAccount] = [],
        calendar: Calendar = .current
    ) -> [TransportQuarterStat] {
        let transportExpenses = filteredTransportExpenses(
            transactions: transactions,
            year: year,
            walletFilter: walletFilter,
            walletAccountIDFilter: walletAccountIDFilter,
            allWallets: allWallets,
            calendar: calendar
        )

        return TransportQuarter.allCases.map { quarter in
            let quarterRecords = transportExpenses.filter {
                let month = calendar.component(.month, from: $0.date)
                return quarter.months.contains(month)
            }

            let total = quarterRecords.reduce(0.0) { $0 + abs($1.amount) }
            let fuel = quarterRecords.filter { $0.categoryName == "油費" }.reduce(0.0) { $0 + abs($1.amount) }
            let ticket = quarterRecords.filter { railAndBusTicketNames.contains($0.categoryName) }.reduce(0.0) { $0 + abs($1.amount) }
            let other = max(0, total - fuel - ticket)

            let grouped = Dictionary(grouping: quarterRecords, by: \.categoryName)
            let breakdown = grouped.map { key, list in
                TransportSubBreakdown(
                    categoryName: key,
                    icon: list.first?.categoryIcon ?? "car.fill",
                    total: list.reduce(0.0) { $0 + abs($1.amount) }
                )
            }
            .sorted { $0.total > $1.total }

            return TransportQuarterStat(
                quarter: quarter,
                total: total,
                fuelTotal: fuel,
                ticketTotal: ticket,
                otherTransportTotal: other,
                breakdown: breakdown,
                recordCount: quarterRecords.count
            )
        }
    }

    static func transportMonthlyStats(
        transactions: [TransactionRecord],
        year: Int,
        walletFilter: WalletType? = nil,
        walletAccountIDFilter: UUID? = nil,
        allWallets: [WalletAccount] = [],
        calendar: Calendar = .current
    ) -> [TransportMonthStat] {
        let transportExpenses = filteredTransportExpenses(
            transactions: transactions,
            year: year,
            walletFilter: walletFilter,
            walletAccountIDFilter: walletAccountIDFilter,
            allWallets: allWallets,
            calendar: calendar
        )

        return (1...12).map { month in
            let monthRecords = transportExpenses.filter {
                calendar.component(.month, from: $0.date) == month
            }
            let total = monthRecords.reduce(0.0) { $0 + abs($1.amount) }
            let fuel = monthRecords.filter { $0.categoryName == "油費" }.reduce(0.0) { $0 + abs($1.amount) }
            let ticket = monthRecords.filter { railAndBusTicketNames.contains($0.categoryName) }.reduce(0.0) { $0 + abs($1.amount) }
            let other = max(0, total - fuel - ticket)

            return TransportMonthStat(
                month: month,
                label: "\(month)月",
                total: total,
                fuelTotal: fuel,
                ticketTotal: ticket,
                otherTransportTotal: other,
                recordCount: monthRecords.count
            )
        }
    }

    static func categorySpendingStats(
        transactions: [TransactionRecord],
        year: Int,
        month: Int? = nil,
        walletFilter: WalletType? = nil,
        walletAccountIDFilter: UUID? = nil,
        allWallets: [WalletAccount] = [],
        calendar: Calendar = .current
    ) -> [CategoryStat] {
        let filtered = transactions.filter { record in
            guard record.countsAsLedgerExpense, record.amount.isFinite else { return false }
            if let walletAccountIDFilter {
                if let wallet = allWallets.first(where: { $0.id == walletAccountIDFilter }) {
                    guard matches(transaction: record, wallet: wallet, allWallets: allWallets) else { return false }
                } else if record.walletAccountID != walletAccountIDFilter {
                    return false
                }
            } else if let walletFilter, record.walletType != walletFilter {
                return false
            }
            let comps = calendar.dateComponents([.year, .month], from: record.date)
            guard comps.year == year else { return false }
            if let month, comps.month != month { return false }
            return true
        }

        let grandTotal = filtered.reduce(0.0) { $0 + abs($1.amount) }
        guard grandTotal > 0 else { return [] }

        let grouped = Dictionary(grouping: filtered, by: \.categoryName)
        return grouped.map { name, list in
            let sum = list.reduce(0.0) { $0 + abs($1.amount) }
            return CategoryStat(
                categoryName: name,
                icon: list.first?.categoryIcon ?? "tag.fill",
                isTransport: list.contains(where: \.isTransport) || isTransportCategoryName(name),
                total: sum,
                percentage: (sum / grandTotal) * 100.0,
                count: list.count
            )
        }
        .sorted { $0.total > $1.total }
    }

    static func isTransportCategoryName(_ name: String) -> Bool {
        if railAndBusTicketNames.contains(name) {
            return true
        }
        let otherTransportNames: Set<String> = [
            "油費", "交通", "停車／過路費", "車輛保養／維修", "計程車／共享運具"
        ]
        return otherTransportNames.contains(name)
    }

    private static func filteredTransportExpenses(
        transactions: [TransactionRecord],
        year: Int,
        walletFilter: WalletType?,
        walletAccountIDFilter: UUID?,
        allWallets: [WalletAccount],
        calendar: Calendar
    ) -> [TransactionRecord] {
        transactions.filter { record in
            guard record.kind == .expense, record.amount.isFinite else { return false }
            guard record.isTransport || isTransportCategoryName(record.categoryName) else { return false }
            if let walletAccountIDFilter {
                // Non-ledger tickets (e.g. paid by parents) belong to overall transport stats only, not a personal wallet.
                if record.isExcludedFromIncomeExpense { return false }
                if let wallet = allWallets.first(where: { $0.id == walletAccountIDFilter }) {
                    guard matches(transaction: record, wallet: wallet, allWallets: allWallets) else { return false }
                } else if record.walletAccountID != walletAccountIDFilter {
                    return false
                }
            } else if let walletFilter {
                if record.isExcludedFromIncomeExpense { return false }
                if record.walletType != walletFilter { return false }
            }
            return calendar.component(.year, from: record.date) == year
        }
    }

    // MARK: - Retroactive Transfer Migration (v1.3.0a+)

    /// Retroactively converts historical wallet-to-wallet transfer principal records
    /// (which previously inflated income/expense ledgers as `.expense` / `.income`)
    /// into `.transfer` records with signed amounts so wallet balances stay 100% intact
    /// while ONLY interbank fee records remain in income/expense statements.
    @discardableResult
    static func migrateLegacyTransfersIfNeeded(_ transactions: [TransactionRecord]) -> Int {
        var candidatesToConvert: [TransactionRecord] = []
        var candidateIDs = Set<UUID>()

        func isFeeRecord(_ record: TransactionRecord) -> Bool {
            if record.categoryName == "手續費／稅金" {
                return true
            }
            let sanitizedNote = record.note
                .replacingOccurrences(of: "免手續費", with: "")
                .replacingOccurrences(of: "無手續費", with: "")
                .replacingOccurrences(of: "0元手續費", with: "")
                .replacingOccurrences(of: "手續費0", with: "")
            return sanitizedNote.contains("手續費")
        }

        // Pass 1: Direct signature match from WalletTransferSheet in v1.0.0–v2.0.0-beta.
        for record in transactions {
            guard record.kind == .expense || record.kind == .income else { continue }
            guard !isFeeRecord(record) else { continue }

            let isTransferOutIcon = (record.kind == .expense && record.categoryIcon == "arrow.up.right.circle.fill" && record.note.hasPrefix("轉至"))
            let isTransferInIcon = (record.kind == .income && record.categoryIcon == "arrow.down.left.circle.fill" && record.note.hasPrefix("來自"))
            let isDirectTransferMerchant = (record.merchant == "錢包互轉" && (record.note.hasPrefix("轉至") || record.note.hasPrefix("來自")))

            if isDirectTransferMerchant || isTransferOutIcon || isTransferInIcon {
                candidatesToConvert.append(record)
                candidateIDs.insert(record.id)
            }
        }

        // Pass 2: Pair fallback for any edited legacy transfer where merchant was changed
        // (same abs amount within 5 seconds, one expense "轉至..." and one income "來自..." across different wallets).
        let remainingExpenses = transactions.filter {
            $0.kind == .expense && !candidateIDs.contains($0.id) && !isFeeRecord($0) && $0.note.hasPrefix("轉至")
        }
        let remainingIncomes = transactions.filter {
            $0.kind == .income && !candidateIDs.contains($0.id) && !isFeeRecord($0) && $0.note.hasPrefix("來自")
        }
        var pairedIncomeIDs = Set<UUID>()
        for exp in remainingExpenses {
            if let match = remainingIncomes.first(where: { inc in
                guard !pairedIncomeIDs.contains(inc.id) else { return false }
                let sameAmount = abs(abs(exp.amount) - abs(inc.amount)) < 0.001
                let closeInTime = abs(exp.date.timeIntervalSince(inc.date)) <= 5.0
                let diffWallet: Bool
                if let eID = exp.walletAccountID, let iID = inc.walletAccountID {
                    diffWallet = eID != iID
                } else {
                    diffWallet = exp.walletType != inc.walletType
                }
                return sameAmount && closeInTime && diffWallet
            }) {
                candidatesToConvert.append(exp)
                candidatesToConvert.append(match)
                candidateIDs.insert(exp.id)
                candidateIDs.insert(match.id)
                pairedIncomeIDs.insert(match.id)
            }
        }

        guard !candidatesToConvert.isEmpty else { return 0 }

        // Convert each matched legacy record to `.transfer` preserving exact signed wallet impact.
        for record in candidatesToConvert {
            let wasExpense = (record.kind == .expense)
            let absAmount = abs(record.amount)
            record.kind = .transfer
            record.amount = wasExpense ? -absAmount : absAmount
            record.categoryName = "錢包互轉"
        }

        // Pair outgoing & incoming legs with a shared transferGroupID when not yet grouped.
        let ungroupedOut = candidatesToConvert.filter { $0.amount < 0 && $0.transferGroupID == nil }
        var ungroupedIn = candidatesToConvert.filter { $0.amount > 0 && $0.transferGroupID == nil }
        for outRec in ungroupedOut {
            if let idx = ungroupedIn.firstIndex(where: { inRec in
                abs(abs(outRec.amount) - abs(inRec.amount)) < 0.001 &&
                abs(outRec.date.timeIntervalSince(inRec.date)) <= 5.0
            }) {
                let groupID = UUID()
                outRec.transferGroupID = groupID
                ungroupedIn[idx].transferGroupID = groupID
                ungroupedIn.remove(at: idx)
            }
        }

        return candidatesToConvert.count
    }

    // MARK: - Weekly Ledger Helpers

    static func mondayStartCalendar(from base: Calendar = .current) -> Calendar {
        var cal = base
        cal.firstWeekday = 2 // Monday
        return cal
    }

    static func weekBounds(
        containing date: Date,
        calendar: Calendar = .current
    ) -> (start: Date, endExclusive: Date, sunday: Date, weekOfYear: Int, yearForWeekOfYear: Int) {
        let cal = mondayStartCalendar(from: calendar)
        let startOfDay = cal.startOfDay(for: date)
        let weekday = cal.component(.weekday, from: startOfDay) // 1=Sun, 2=Mon, ..., 7=Sat
        let daysFromMonday = (weekday + 5) % 7
        let start = cal.date(byAdding: .day, value: -daysFromMonday, to: startOfDay) ?? startOfDay
        let sunday = cal.date(byAdding: .day, value: 6, to: start) ?? start
        let endExclusive = cal.date(byAdding: .day, value: 7, to: start) ?? start
        let weekOfYear = cal.component(.weekOfYear, from: start)
        let yearForWeekOfYear = cal.component(.yearForWeekOfYear, from: start)
        return (start, endExclusive, sunday, weekOfYear, yearForWeekOfYear)
    }

    // MARK: - Transport Quick Ticket Helpers

    /// Parses Taiwanese discount input (e.g. "88" -> 0.88, "8.8" -> 0.88, "0.88" -> 0.88, "5" -> 0.50).
    static func parseTaiwanDiscountMultiplier(_ rawText: String) -> Double? {
        let cleaned = rawText
            .replacingOccurrences(of: "折", with: "")
            .replacingOccurrences(of: "%", with: "")
            .trimmingCharacters(in: .whitespacesAndNewlines)
        guard let value = Double(cleaned), value.isFinite, value > 0 else { return nil }
        if value < 1.0 {
            return value
        } else if value < 10.0 {
            return value / 10.0
        } else if value <= 100.0 {
            return value / 100.0
        }
        return nil
    }

    /// Calculates final ticket fare after optional THSR non-reserved deduction and optional percentage discount.
    static func computeTicketPrice(
        baseAmount: Double,
        isNonReservedSeat: Bool,
        nonReservedDeduction: Double,
        isDiscountEnabled: Bool,
        discountText: String
    ) -> Double {
        let safeBase = baseAmount.isFinite ? max(0, baseAmount) : 0
        let safeDeduction = nonReservedDeduction.isFinite ? max(0, nonReservedDeduction) : 0
        let afterSeat = isNonReservedSeat ? max(0, safeBase - safeDeduction) : safeBase
        guard isDiscountEnabled, let multiplier = parseTaiwanDiscountMultiplier(discountText) else {
            return afterSeat
        }
        return (afterSeat * multiplier).rounded()
    }

    static func transportTicketRecords(
        transactions: [TransactionRecord],
        year: Int,
        walletAccountIDFilter: UUID? = nil,
        allWallets: [WalletAccount] = [],
        calendar: Calendar = .current
    ) -> [TransactionRecord] {
        filteredTransportExpenses(
            transactions: transactions,
            year: year,
            walletFilter: nil,
            walletAccountIDFilter: walletAccountIDFilter,
            allWallets: allWallets,
            calendar: calendar
        )
        .filter { railAndBusTicketNames.contains($0.categoryName) }
    }

    // MARK: - Meal Time Auto-Suggestion

    /// Pre-selects Breakfast / Lunch / Dinner based on time of day when starting a new expense.
    /// - 04:00–10:59 -> 早餐費
    /// - 11:00–15:59 -> 午餐費
    /// - 16:00–03:59 -> 晚餐費
    static func suggestedMealCategory(for date: Date = .now, calendar: Calendar = .current) -> String {
        let hour = calendar.component(.hour, from: date)
        switch hour {
        case 4..<11:
            return "早餐費"
        case 11..<16:
            return "午餐費"
        default:
            return "晚餐費"
        }
    }

    // MARK: - Custom "Other" Category Resolution

    /// Returns true if the given category name represents the generic "其他項目" option
    /// (including legacy "其他支出" / "其他收入" names for seamless migration).
    static func isOtherCategoryName(_ name: String) -> Bool {
        let trimmed = name.trimmingCharacters(in: .whitespacesAndNewlines)
        return trimmed == "其他項目" || trimmed == "其他支出" || trimmed == "其他收入"
    }

    /// Resolves the final category name when saving a transaction.
    /// If "其他項目" is selected and the user typed a custom name, returns that trimmed name;
    /// if the user left it blank and tapped Done, keeps "其他項目".
    static func resolveCategoryName(
        selectedCategoryName: String,
        customOtherInput: String
    ) -> String {
        guard isOtherCategoryName(selectedCategoryName) else {
            return selectedCategoryName
        }
        let trimmed = customOtherInput.trimmingCharacters(in: .whitespacesAndNewlines)
        return trimmed.isEmpty ? "其他項目" : trimmed
    }
}
