import SwiftData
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

    func testRetroactiveTransferMigrationKeepsBalanceAndOnlyCountsFee() {
        let bank = WalletAccount(walletType: .bank, name: "中華郵政", initialBalance: 10000, isVisibleOnDashboard: true, isShortcutTarget: true)
        let cash = WalletAccount(walletType: .cash, name: "現金", initialBalance: 500, isVisibleOnDashboard: true)
        let wallets = [bank, cash]
        let txDate = makeDate(year: 2026, month: 12, day: 10)

        let legacyOut = TransactionRecord(
            walletType: .bank,
            kind: .expense,
            amount: 3000,
            date: txDate,
            categoryName: "其他支出",
            categoryIcon: "arrow.up.right.circle.fill",
            note: "轉至現金：ATM 提款領現",
            merchant: "錢包互轉",
            walletAccountID: bank.id,
            walletNameSnapshot: bank.name
        )
        let legacyIn = TransactionRecord(
            walletType: .cash,
            kind: .income,
            amount: 3000,
            date: txDate,
            categoryName: "其他收入",
            categoryIcon: "arrow.down.left.circle.fill",
            note: "來自中華郵政：ATM 提款領現",
            merchant: "錢包互轉",
            walletAccountID: cash.id,
            walletNameSnapshot: cash.name
        )
        let fee = TransactionRecord(
            walletType: .bank,
            kind: .expense,
            amount: 5,
            date: txDate,
            categoryName: "手續費／稅金",
            categoryIcon: "doc.plaintext.fill",
            note: "跨行提款／轉帳手續費（轉至現金）",
            merchant: bank.name,
            walletAccountID: bank.id,
            walletNameSnapshot: bank.name
        )
        let lunch = TransactionRecord(
            walletType: .cash,
            kind: .expense,
            amount: 120,
            date: txDate,
            categoryName: "午餐費",
            walletAccountID: cash.id,
            walletNameSnapshot: cash.name
        )
        let records = [legacyOut, legacyIn, fee, lunch]

        let migratedCount = WalletBalanceService.migrateLegacyTransfersIfNeeded(records)
        XCTAssertEqual(migratedCount, 2)
        // Idempotent on second run
        XCTAssertEqual(WalletBalanceService.migrateLegacyTransfersIfNeeded(records), 0)

        // Exact balances preserved
        XCTAssertEqual(WalletBalanceService.balance(for: bank, transactions: records, allWallets: wallets), 6995, accuracy: 0.001)
        XCTAssertEqual(WalletBalanceService.balance(for: cash, transactions: records, allWallets: wallets), 3380, accuracy: 0.001)

        // Monthly income/expense no longer inflated by transfer principal; only fee & lunch count
        let bankSummary = WalletBalanceService.summary(for: bank, transactions: records, allWallets: wallets, month: txDate)
        let cashSummary = WalletBalanceService.summary(for: cash, transactions: records, allWallets: wallets, month: txDate)
        XCTAssertEqual(bankSummary.monthlyExpense, 5, accuracy: 0.001)
        XCTAssertEqual(bankSummary.monthlyIncome, 0, accuracy: 0.001)
        XCTAssertEqual(cashSummary.monthlyExpense, 120, accuracy: 0.001)
        XCTAssertEqual(cashSummary.monthlyIncome, 0, accuracy: 0.001)

        XCTAssertFalse(legacyOut.isVisibleInLedger)
        XCTAssertFalse(legacyIn.isVisibleInLedger)
        XCTAssertTrue(fee.isVisibleInLedger)
    }

    func testWeekBoundsAndTransportTicketPricing() {
        let mon = makeDate(year: 2026, month: 12, day: 14)
        let thu = makeDate(year: 2026, month: 12, day: 17)
        let sun = makeDate(year: 2026, month: 12, day: 20)

        let bMon = WalletBalanceService.weekBounds(containing: mon)
        let bThu = WalletBalanceService.weekBounds(containing: thu)
        let bSun = WalletBalanceService.weekBounds(containing: sun)

        XCTAssertTrue(Calendar.current.isDate(bMon.start, inSameDayAs: bThu.start))
        XCTAssertTrue(Calendar.current.isDate(bMon.start, inSameDayAs: bSun.start))
        XCTAssertTrue(Calendar.current.isDate(bSun.sunday, inSameDayAs: sun))

        // THSR Banqiao <-> Yunlin presets & discounts
        XCTAssertEqual(
            WalletBalanceService.computeTicketPrice(baseAmount: 900, isNonReservedSeat: false, nonReservedDeduction: 30, isDiscountEnabled: false, discountText: "88"),
            900,
            accuracy: 0.001
        )
        XCTAssertEqual(
            WalletBalanceService.computeTicketPrice(baseAmount: 900, isNonReservedSeat: true, nonReservedDeduction: 30, isDiscountEnabled: false, discountText: "88"),
            870,
            accuracy: 0.001
        )
        XCTAssertEqual(
            WalletBalanceService.computeTicketPrice(baseAmount: 900, isNonReservedSeat: false, nonReservedDeduction: 30, isDiscountEnabled: true, discountText: "88"),
            792,
            accuracy: 0.001
        )
        XCTAssertEqual(
            WalletBalanceService.computeTicketPrice(baseAmount: 900, isNonReservedSeat: false, nonReservedDeduction: 30, isDiscountEnabled: true, discountText: "65"),
            585,
            accuracy: 0.001
        )

        // Parents-paid ticket excluded from income/expense still counts in transport stats, not wallet balance
        let cash = WalletAccount(walletType: .cash, name: "現金", initialBalance: 1000, isVisibleOnDashboard: true)
        let parentsTicket = TransactionRecord(
            walletType: .cash,
            kind: .expense,
            amount: 870,
            date: thu,
            categoryName: "高鐵",
            isTransport: true,
            note: "板橋->雲林[thsr][自由座]・未計入收支",
            walletAccountID: nil,
            walletNameSnapshot: "僅計交通",
            excludeFromIncomeExpense: true
        )
        XCTAssertEqual(WalletBalanceService.balance(for: cash, transactions: [parentsTicket], allWallets: [cash]), 1000, accuracy: 0.001)
        XCTAssertFalse(parentsTicket.isVisibleInLedger)
        let qStats = WalletBalanceService.transportQuarterlyStats(transactions: [parentsTicket], year: 2026)
        let qSecondHalf = qStats.first(where: { $0.quarter == .secondHalf })
        XCTAssertEqual(qSecondHalf?.ticketTotal ?? -1, 870, accuracy: 0.001)
        let catStats = WalletBalanceService.categorySpendingStats(transactions: [parentsTicket], year: 2026)
        XCTAssertTrue(catStats.isEmpty)
    }

    func testTransitCardDisplayTitleFormat() {
        let withNickname = TransitCard(name: "悠遊卡", balance: 127, cardNickname: "TPASS")
        XCTAssertEqual(withNickname.displayTitle, "悠遊卡-TPASS")
        XCTAssertEqual(withNickname.secondaryNote, "")

        let withLegacyNote = TransitCard(name: "悠遊卡", balance: 69, cardNote: "可莉")
        XCTAssertEqual(withLegacyNote.displayTitle, "悠遊卡-可莉")
        XCTAssertEqual(withLegacyNote.secondaryNote, "")

        let withBoth = TransitCard(name: "悠遊卡", balance: 300, cardNote: "0768", cardNickname: "通勤卡")
        XCTAssertEqual(withBoth.displayTitle, "悠遊卡-通勤卡")
        XCTAssertEqual(withBoth.secondaryNote, "0768")

        let plainOnly = TransitCard(name: "悠遊卡", balance: 50)
        XCTAssertEqual(plainOnly.displayTitle, "悠遊卡")
    }

    func testSuggestedMealCategoryByTimeOfDay() {
        func dateAt(hour: Int, minute: Int = 0) -> Date {
            var comps = DateComponents()
            comps.year = 2026
            comps.month = 12
            comps.day = 18
            comps.hour = hour
            comps.minute = minute
            return Calendar.current.date(from: comps)!
        }

        XCTAssertEqual(WalletBalanceService.suggestedMealCategory(for: dateAt(hour: 7, minute: 30)), "早餐費")
        XCTAssertEqual(WalletBalanceService.suggestedMealCategory(for: dateAt(hour: 10, minute: 59)), "早餐費")
        XCTAssertEqual(WalletBalanceService.suggestedMealCategory(for: dateAt(hour: 12, minute: 0)), "午餐費")
        XCTAssertEqual(WalletBalanceService.suggestedMealCategory(for: dateAt(hour: 15, minute: 30)), "午餐費")
        XCTAssertEqual(WalletBalanceService.suggestedMealCategory(for: dateAt(hour: 18, minute: 45)), "晚餐費")
        XCTAssertEqual(WalletBalanceService.suggestedMealCategory(for: dateAt(hour: 1, minute: 15)), "晚餐費")
    }

    func testMultiCashWalletsAndLegacyCompatibility() {
        let billsPouch = WalletAccount(walletType: .cash, name: "鈔票袋", initialBalance: 2000, isVisibleOnDashboard: true, sortOrder: 0)
        let coinsPouch = WalletAccount(walletType: .cash, name: "零錢袋", initialBalance: 350, isVisibleOnDashboard: true, sortOrder: 1)
        let hiddenPouch = WalletAccount(walletType: .cash, name: "隱藏備用金", initialBalance: 5000, isVisibleOnDashboard: false, sortOrder: 2)
        let wallets = [billsPouch, coinsPouch, hiddenPouch]

        let records: [TransactionRecord] = [
            // Legacy cash transaction without walletAccountID -> falls back ONLY to primary cash wallet (鈔票袋)
            TransactionRecord(walletType: .cash, kind: .expense, amount: 100, categoryName: "早餐費"),
            TransactionRecord(walletType: .cash, kind: .expense, amount: 50, categoryName: "飲料費", walletAccountID: coinsPouch.id, walletNameSnapshot: coinsPouch.name)
        ]

        XCTAssertEqual(WalletBalanceService.balance(for: billsPouch, transactions: records, allWallets: wallets), 1900, accuracy: 0.001)
        XCTAssertEqual(WalletBalanceService.balance(for: coinsPouch, transactions: records, allWallets: wallets), 300, accuracy: 0.001)

        let assets = WalletBalanceService.totalAssets(wallets: wallets, transitCards: [], transactions: records)
        XCTAssertEqual(assets.cashTotal, 2200, accuracy: 0.001)
        XCTAssertEqual(assets.total, 2200, accuracy: 0.001)
    }

    func testOtherCategoryCustomInputAndFallback() {
        XCTAssertTrue(WalletBalanceService.isOtherCategoryName("其他項目"))
        XCTAssertTrue(WalletBalanceService.isOtherCategoryName("其他支出"))
        XCTAssertTrue(WalletBalanceService.isOtherCategoryName("其他收入"))
        XCTAssertFalse(WalletBalanceService.isOtherCategoryName("午餐費"))

        // Custom text entered -> trimmed custom name
        XCTAssertEqual(
            WalletBalanceService.resolveCategoryName(selectedCategoryName: "其他項目", customOtherInput: "  展覽門票  "),
            "展覽門票"
        )
        // Left blank or whitespace -> stays "其他項目"
        XCTAssertEqual(
            WalletBalanceService.resolveCategoryName(selectedCategoryName: "其他項目", customOtherInput: ""),
            "其他項目"
        )
        XCTAssertEqual(
            WalletBalanceService.resolveCategoryName(selectedCategoryName: "其他項目", customOtherInput: "   "),
            "其他項目"
        )
        // Legacy "其他支出"/"其他收入" also resolve cleanly
        XCTAssertEqual(
            WalletBalanceService.resolveCategoryName(selectedCategoryName: "其他收入", customOtherInput: "家教費"),
            "家教費"
        )
        XCTAssertEqual(
            WalletBalanceService.resolveCategoryName(selectedCategoryName: "其他支出", customOtherInput: ""),
            "其他項目"
        )
        // Non-other category ignores customOtherInput
        XCTAssertEqual(
            WalletBalanceService.resolveCategoryName(selectedCategoryName: "午餐費", customOtherInput: "不應覆蓋"),
            "午餐費"
        )
    }

    func testCurrencyFormatterPrecisionAndFiniteGuards() {
        XCTAssertEqual(CurrencyFormatter.format(-1e-13), "NT$ 0")
        XCTAssertEqual(CurrencyFormatter.format(-1e-13, showSign: true), "NT$ 0")
        XCTAssertEqual(CurrencyFormatter.format(.nan), "NT$ 0")
        XCTAssertEqual(CurrencyFormatter.format(.infinity), "NT$ 0")
        XCTAssertEqual(CurrencyFormatter.editableString(12.58), "12.58")
        XCTAssertEqual(CurrencyFormatter.editableString(260.0), "260")
        XCTAssertNil(CurrencyFormatter.parsePositiveAmount("inf"))
        XCTAssertNil(CurrencyFormatter.parseAmount("nan"))
    }

    @MainActor
    func testReferentialIntegrityAndBackupRestoreRoundTrip() async throws {
        let container = try AppContainer.makeInMemoryContainer()
        let context = container.mainContext

        let bank = WalletAccount(walletType: .bank, name: "中華郵政", initialBalance: 5000, isVisibleOnDashboard: true, isShortcutTarget: true)
        context.insert(bank)

        let inv = InvoiceRecord(
            invoiceNumber: "AB99887766",
            sellerName: "全家便利商店",
            amount: 95,
            status: .imported,
            importedWallet: .bank,
            importedWalletAccountID: bank.id,
            importedWalletName: bank.name
        )
        context.insert(inv)

        let linkedTx = TransactionRecord(
            walletType: .bank,
            kind: .expense,
            amount: 95,
            categoryName: "早餐費",
            linkedInvoiceNumber: inv.invoiceNumber,
            walletAccountID: bank.id,
            walletNameSnapshot: bank.name
        )
        context.insert(linkedTx)
        inv.linkedTransactionID = linkedTx.id

        // Renaming wallet updates historical snapshots
        WalletBalanceService.renameWallet(bank, to: "郵局主帳戶", in: context)
        XCTAssertEqual(linkedTx.walletNameSnapshot, "郵局主帳戶")
        XCTAssertEqual(inv.importedWalletName, "郵局主帳戶")

        // Deleting transaction resets linked invoice back to pending
        WalletBalanceService.deleteTransaction(linkedTx, in: context)
        XCTAssertEqual(inv.status, .pending)
        XCTAssertNil(inv.linkedTransactionID)

        // Transfer group deletion removes both legs AND the interbank fee record
        let groupID = UUID()
        let outLeg = TransactionRecord(walletType: .bank, kind: .transfer, amount: -1000, categoryName: "錢包互轉", walletAccountID: bank.id, transferGroupID: groupID)
        let inLeg = TransactionRecord(walletType: .cash, kind: .transfer, amount: 1000, categoryName: "錢包互轉", transferGroupID: groupID)
        let feeLeg = TransactionRecord(walletType: .bank, kind: .expense, amount: 5, categoryName: "手續費／稅金", walletAccountID: bank.id, transferGroupID: groupID)
        context.insert(outLeg)
        context.insert(inLeg)
        context.insert(feeLeg)
        try context.save()

        let beforeDelete = try context.fetch(FetchDescriptor<TransactionRecord>())
        WalletBalanceService.deleteTransferGroup(anchor: outLeg, allTransactions: beforeDelete, in: context)
        let afterDelete = try context.fetch(FetchDescriptor<TransactionRecord>())
        XCTAssertFalse(afterDelete.contains(where: { $0.transferGroupID == groupID }))

        // Backup & Restore round-trip (JSON + Merge idempotency + Overwrite + CSV)
        let sampleExpense = TransactionRecord(walletType: .bank, kind: .expense, amount: 260, categoryName: "娛樂／訂閱", merchant: "Disney+", walletAccountID: bank.id, walletNameSnapshot: bank.name)
        let transit = TransitCard(name: "悠遊卡", balance: 350, cardNickname: "TPASS")
        let sub = SubscriptionRule(name: "Disney+", amount: 260, billingDay: 16)
        context.insert(sampleExpense)
        context.insert(transit)
        context.insert(sub)
        try context.save()

        let data = try BackupService.shared.exportArchiveData(context: context)
        let decoded = try BackupService.shared.decodeArchive(from: data)
        XCTAssertEqual(decoded.metadata.schemaVersion, 3)

        // Merge into same DB adds 0 duplicates
        let mergeReport = try await BackupService.shared.restore(archive: decoded, mode: .merge, in: context, applyPreferences: false)
        XCTAssertEqual(mergeReport.transactionsAdded, 0)
        XCTAssertEqual(mergeReport.invoicesAdded, 0)

        // Overwrite into a brand-new container restores exact counts
        let destContainer = try AppContainer.makeInMemoryContainer()
        let overwriteReport = try await BackupService.shared.restore(
            archive: decoded,
            mode: .overwrite,
            in: destContainer.mainContext,
            applyPreferences: false
        )
        XCTAssertEqual(overwriteReport.transactionsAdded, 1)
        XCTAssertEqual(overwriteReport.transitCardsAdded, 1)
        XCTAssertEqual(overwriteReport.subscriptionsAdded, 1)

        let csv = BackupService.shared.exportTransactionsCSV(context: destContainer.mainContext)
        XCTAssertTrue(csv.contains("Disney+"))
    }
}
