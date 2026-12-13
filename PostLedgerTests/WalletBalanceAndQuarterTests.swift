import XCTest
@testable import PostLedger

final class WalletBalanceAndQuarterTests: XCTestCase {
    private func makeDate(year: Int, month: Int, day: Int) -> Date {
        var comps = DateComponents()
        comps.year = year
        comps.month = month
        comps.day = day
        comps.hour = 12
        return Calendar.current.date(from: comps)!
    }

    func testMultiBankCashAndTransitTotalAssets() {
        let postBank = WalletAccount(walletType: .bank, name: "銀行（郵局）", initialBalance: 10000, isVisibleOnDashboard: true, isShortcutTarget: true)
        let taishinBank = WalletAccount(walletType: .bank, name: "台新銀行", initialBalance: 5000, isVisibleOnDashboard: true, isShortcutTarget: false)
        let cash = WalletAccount(walletType: .cash, name: "現金", initialBalance: 1500, isVisibleOnDashboard: true)
        let wallets = [postBank, taishinBank, cash]

        let cards = [
            TransitCard(name: "日常悠遊卡", balance: 420),
            TransitCard(name: "聯名一卡通", balance: 180)
        ]

        let records: [TransactionRecord] = [
            // Legacy v1 bank record without walletAccountID -> falls back to primary shortcut bank (postBank)
            TransactionRecord(walletType: .bank, kind: .income, amount: 5000, categoryName: "薪資／獎金"),
            TransactionRecord(walletType: .bank, kind: .expense, amount: 300, categoryName: "電費", walletAccountID: postBank.id, walletNameSnapshot: postBank.name),
            TransactionRecord(walletType: .bank, kind: .reconciliation, amount: -50, categoryName: "校正回歸", walletAccountID: postBank.id, walletNameSnapshot: postBank.name),
            TransactionRecord(walletType: .bank, kind: .expense, amount: 1000, categoryName: "日用品", walletAccountID: taishinBank.id, walletNameSnapshot: taishinBank.name),
            TransactionRecord(walletType: .cash, kind: .expense, amount: 120, categoryName: "午餐費", walletAccountID: cash.id, walletNameSnapshot: cash.name),
            TransactionRecord(walletType: .cash, kind: .reconciliation, amount: 30, categoryName: "校正回歸", walletAccountID: cash.id, walletNameSnapshot: cash.name)
        ]

        XCTAssertEqual(WalletBalanceService.balance(for: postBank, transactions: records, allWallets: wallets), 14650, accuracy: 0.001)
        XCTAssertEqual(WalletBalanceService.balance(for: taishinBank, transactions: records, allWallets: wallets), 4000, accuracy: 0.001)
        XCTAssertEqual(WalletBalanceService.balance(for: cash, transactions: records, allWallets: wallets), 1410, accuracy: 0.001)

        let assets = WalletBalanceService.totalAssets(wallets: wallets, transitCards: cards, transactions: records)
        XCTAssertEqual(assets.bankTotal, 18650, accuracy: 0.001)
        XCTAssertEqual(assets.cashTotal, 1410, accuracy: 0.001)
        XCTAssertEqual(assets.transitTotal, 600, accuracy: 0.001)
        XCTAssertEqual(assets.total, 20660, accuracy: 0.001)
    }

    func testCustomTransportQuartersIncludeSplitAndLegacyCategories() {
        let records: [TransactionRecord] = [
            // 假1 (1-2月): 油費 + 舊版車票 + 輕軌
            TransactionRecord(walletType: .cash, kind: .expense, amount: 120, date: makeDate(year: 2026, month: 1, day: 15), categoryName: "油費", isTransport: true),
            TransactionRecord(walletType: .bank, kind: .expense, amount: 300, date: makeDate(year: 2026, month: 2, day: 10), categoryName: "車票", isTransport: true),
            TransactionRecord(walletType: .cash, kind: .expense, amount: 25, date: makeDate(year: 2026, month: 2, day: 12), categoryName: "輕軌", isTransport: true),
            // 上 (3-6月): 高鐵 + 捷運
            TransactionRecord(walletType: .bank, kind: .expense, amount: 1490, date: makeDate(year: 2026, month: 4, day: 5), categoryName: "高鐵", isTransport: true),
            TransactionRecord(walletType: .cash, kind: .expense, amount: 40, date: makeDate(year: 2026, month: 5, day: 1), categoryName: "捷運", isTransport: true),
            // 假2 (7-8月): 油費 + 舊版「交通」
            TransactionRecord(walletType: .cash, kind: .expense, amount: 250, date: makeDate(year: 2026, month: 8, day: 20), categoryName: "油費", isTransport: true),
            TransactionRecord(walletType: .cash, kind: .expense, amount: 80, date: makeDate(year: 2026, month: 8, day: 22), categoryName: "交通", isTransport: false),
            // 下 (9-12月): 台鐵 + 停車／過路費
            TransactionRecord(walletType: .bank, kind: .expense, amount: 420, date: makeDate(year: 2026, month: 10, day: 8), categoryName: "台鐵", isTransport: true),
            TransactionRecord(walletType: .bank, kind: .expense, amount: 500, date: makeDate(year: 2026, month: 11, day: 3), categoryName: "停車／過路費", isTransport: true),
            // Non-transport expense should be excluded from transport stats
            TransactionRecord(walletType: .cash, kind: .expense, amount: 90, date: makeDate(year: 2026, month: 1, day: 20), categoryName: "飲料費", isTransport: false),
            // Reconciliation should be excluded from transport stats
            TransactionRecord(walletType: .bank, kind: .reconciliation, amount: -200, date: makeDate(year: 2026, month: 1, day: 25), categoryName: "校正回歸", isTransport: false)
        ]

        let quarters = WalletBalanceService.transportQuarterlyStats(transactions: records, year: 2026)
        let byQuarter = Dictionary(uniqueKeysWithValues: quarters.map { ($0.quarter, $0) })

        XCTAssertEqual(byQuarter[.vacation1]?.total ?? -1, 445, accuracy: 0.001)
        XCTAssertEqual(byQuarter[.vacation1]?.fuelTotal ?? -1, 120, accuracy: 0.001)
        XCTAssertEqual(byQuarter[.vacation1]?.ticketTotal ?? -1, 325, accuracy: 0.001)
        XCTAssertEqual(byQuarter[.firstHalf]?.total ?? -1, 1530, accuracy: 0.001)
        XCTAssertEqual(byQuarter[.firstHalf]?.ticketTotal ?? -1, 1530, accuracy: 0.001)
        XCTAssertEqual(byQuarter[.vacation2]?.total ?? -1, 330, accuracy: 0.001)
        XCTAssertEqual(byQuarter[.secondHalf]?.total ?? -1, 920, accuracy: 0.001)
    }
}
