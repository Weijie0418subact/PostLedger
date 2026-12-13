import Foundation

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

/// Pure, testable calculations for multi-bank & Cash wallets, total assets,
/// reconciliation deltas, and monthly / custom-quarterly transport analytics.
enum WalletBalanceService {
    static let railAndBusTicketNames: Set<String> = [
        "台鐵", "高鐵", "捷運", "輕軌", "公車／客運", "車票"
    ]

    static func primaryBankID(in wallets: [WalletAccount]) -> UUID? {
        let banks = wallets.filter { $0.walletType == .bank }
        return banks.first(where: { $0.receivesPostShortcut })?.id ?? banks.first?.id
    }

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
            return transaction.walletType == .cash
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
        return wallet.initialBalance + net
    }

    static func summary(
        for wallet: WalletAccount,
        transactions: [TransactionRecord],
        allWallets: [WalletAccount] = [],
        month referenceDate: Date = .now,
        calendar: Calendar = .current
    ) -> WalletSummary {
        let matching = transactions.filter { matches(transaction: $0, wallet: wallet, allWallets: allWallets) }
        let currentBalance = wallet.initialBalance + matching.reduce(0.0) { $0 + $1.signedImpact }

        let targetComponents = calendar.dateComponents([.year, .month], from: referenceDate)
        let monthlyRecords = matching.filter {
            let comps = calendar.dateComponents([.year, .month], from: $0.date)
            return comps.year == targetComponents.year && comps.month == targetComponents.month
        }

        let monthlyIncome = monthlyRecords
            .filter { $0.kind == .income }
            .reduce(0.0) { $0 + abs($1.amount) }

        let monthlyExpense = monthlyRecords
            .filter { $0.kind == .expense }
            .reduce(0.0) { $0 + abs($1.amount) }

        let totalReconciliation = matching
            .filter { $0.kind == .reconciliation }
            .reduce(0.0) { $0 + $1.amount }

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

        let cashWallets = wallets.filter { $0.walletType == .cash }
        let cashTotal = cashWallets.reduce(0.0) { partial, wallet in
            partial + balance(for: wallet, transactions: transactions, allWallets: wallets)
        }

        let transitTotal = transitCards.reduce(0.0) { $0 + $1.balance }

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
            guard record.kind == .expense else { return false }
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
            guard record.kind == .expense else { return false }
            guard record.isTransport || isTransportCategoryName(record.categoryName) else { return false }
            if let walletAccountIDFilter {
                if let wallet = allWallets.first(where: { $0.id == walletAccountIDFilter }) {
                    guard matches(transaction: record, wallet: wallet, allWallets: allWallets) else { return false }
                } else if record.walletAccountID != walletAccountIDFilter {
                    return false
                }
            } else if let walletFilter, record.walletType != walletFilter {
                return false
            }
            return calendar.component(.year, from: record.date) == year
        }
    }
}
