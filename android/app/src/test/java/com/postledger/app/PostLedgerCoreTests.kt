package com.postledger.app

import com.postledger.app.data.SupportedShortcutBank
import com.postledger.app.data.TransactionKind
import com.postledger.app.data.TransactionRecordEntity
import com.postledger.app.data.TransitCardEntity
import com.postledger.app.data.TransportQuarter
import com.postledger.app.data.WalletAccountEntity
import com.postledger.app.data.WalletType
import com.postledger.app.service.BankNotificationParser
import com.postledger.app.service.Code39Encoder
import com.postledger.app.service.EInvoiceParser
import com.postledger.app.service.LedgerCalculations
import org.junit.Assert.assertEquals
import org.junit.Assert.assertFalse
import org.junit.Assert.assertNotEquals
import org.junit.Assert.assertNotNull
import org.junit.Assert.assertTrue
import org.junit.Test
import java.time.LocalDate
import java.time.ZoneId

class PostLedgerCoreTests {

    @Test
    fun parsesPostOfficeCtbcAndSinopacNotifications() {
        val post = BankNotificationParser.parse(
            title = "行動郵局帳務異動",
            body = "您的郵局帳戶***5678於2026/12/11 14:20台灣Pay消費扣款NT$135元，特約商店：台灣中油。"
        )
        assertNotNull(post)
        assertEquals(SupportedShortcutBank.POST_OFFICE, post!!.detectedBank)
        assertEquals(TransactionKind.EXPENSE, post.kind)
        assertEquals(135.0, post.amount, 0.001)
        assertEquals("油費", post.suggestedCategory)

        val ctbc = BankNotificationParser.parse(
            title = "中國信託 Home Bank",
            body = "您尾數1234之臺幣活儲帳戶於2026/12/15 14:20轉出TWD 1,500元，帳戶餘額TWD 25,000元。"
        )
        assertNotNull(ctbc)
        assertEquals(SupportedShortcutBank.CTBC, ctbc!!.detectedBank)
        assertEquals(1500.0, ctbc.amount, 0.001)
        assertEquals("1234", ctbc.accountTail)

        val sinopac = BankNotificationParser.parse(
            title = "永豐銀行",
            body = "【永豐銀行】您帳號***5678於2026/12/15 15:30轉出TWD 2,000元，手續費0元，帳戶餘額TWD 30,000元。"
        )
        assertNotNull(sinopac)
        assertEquals(SupportedShortcutBank.SINOPAC, sinopac!!.detectedBank)
        assertEquals(2000.0, sinopac.amount, 0.001)
        assertNotEquals("手續費／稅金", sinopac.suggestedCategory)

        val dawho = BankNotificationParser.parse(
            title = "DAWHO 通知",
            body = "【DAWHO】您的臺幣帳戶末四碼9012於12/15 11:20入帳NT$15,000元。"
        )
        assertNotNull(dawho)
        assertEquals(SupportedShortcutBank.SINOPAC, dawho!!.detectedBank)
        assertEquals(TransactionKind.INCOME, dawho.kind)
        assertEquals(15000.0, dawho.amount, 0.001)
    }

    @Test
    fun transferMigrationPreservesBalanceAndOnlyCountsFee() {
        val bank = WalletAccountEntity(id = "bank1", walletTypeRaw = WalletType.BANK.rawValue, name = "中華郵政", initialBalance = 10000.0)
        val cash = WalletAccountEntity(id = "cash1", walletTypeRaw = WalletType.CASH.rawValue, name = "現金", initialBalance = 500.0)
        val wallets = listOf(bank, cash)
        val dateMillis = LocalDate.of(2026, 12, 15).atTime(12, 0).atZone(ZoneId.systemDefault()).toInstant().toEpochMilli()

        val legacyOut = TransactionRecordEntity(
            id = "out1", walletTypeRaw = WalletType.BANK.rawValue, kindRaw = TransactionKind.EXPENSE.rawValue,
            amount = 3000.0, dateMillis = dateMillis, categoryName = "其他支出",
            note = "轉至現金：ATM 提款領現", merchant = "錢包互轉", walletAccountId = bank.id, walletNameSnapshot = bank.name
        )
        val legacyIn = TransactionRecordEntity(
            id = "in1", walletTypeRaw = WalletType.CASH.rawValue, kindRaw = TransactionKind.INCOME.rawValue,
            amount = 3000.0, dateMillis = dateMillis, categoryName = "其他收入",
            note = "來自中華郵政：ATM 提款領現", merchant = "錢包互轉", walletAccountId = cash.id, walletNameSnapshot = cash.name
        )
        val fee = TransactionRecordEntity(
            id = "fee1", walletTypeRaw = WalletType.BANK.rawValue, kindRaw = TransactionKind.EXPENSE.rawValue,
            amount = 5.0, dateMillis = dateMillis, categoryName = "手續費／稅金",
            note = "跨行提款手續費", merchant = bank.name, walletAccountId = bank.id, walletNameSnapshot = bank.name
        )

        val migrated = LedgerCalculations.migrateLegacyTransfers(listOf(legacyOut, legacyIn, fee))
        assertEquals(2, migrated.size)
        val updatedList = migrated + fee

        assertEquals(6995.0, LedgerCalculations.balance(bank, updatedList, wallets), 0.001)
        assertEquals(3500.0, LedgerCalculations.balance(cash, updatedList, wallets), 0.001)
        val bankSummary = LedgerCalculations.summary(bank, updatedList, wallets, LocalDate.of(2026, 12, 15))
        assertEquals(5.0, bankSummary.monthlyExpense, 0.001)
        assertEquals(0.0, bankSummary.monthlyIncome, 0.001)
    }

    @Test
    fun ticketPricingWeekBoundsTransitTitleAndBarcode() {
        assertEquals(900.0, LedgerCalculations.computeTicketPrice(900.0, false, 30.0, false, "88"), 0.001)
        assertEquals(870.0, LedgerCalculations.computeTicketPrice(900.0, true, 30.0, false, "88"), 0.001)
        assertEquals(792.0, LedgerCalculations.computeTicketPrice(900.0, false, 30.0, true, "88"), 0.001)
        assertEquals(585.0, LedgerCalculations.computeTicketPrice(900.0, false, 30.0, true, "65"), 0.001)

        val wMon = LedgerCalculations.weekBounds(LocalDate.of(2026, 12, 14))
        val wSun = LedgerCalculations.weekBounds(LocalDate.of(2026, 12, 20))
        assertEquals(wMon.start, wSun.start)
        assertEquals(LocalDate.of(2026, 12, 20), wSun.sunday)

        val parentsTicket = TransactionRecordEntity(
            walletTypeRaw = WalletType.CASH.rawValue,
            kindRaw = TransactionKind.EXPENSE.rawValue,
            amount = 870.0,
            dateMillis = LocalDate.of(2026, 12, 17).atTime(12, 0).atZone(ZoneId.systemDefault()).toInstant().toEpochMilli(),
            categoryName = "高鐵",
            isTransport = true,
            excludeFromIncomeExpense = true
        )
        assertEquals(0.0, parentsTicket.signedImpact, 0.001)
        assertFalse(parentsTicket.isVisibleInLedger)
        val qStats = LedgerCalculations.transportQuarterlyStats(listOf(parentsTicket), 2026)
        assertEquals(870.0, qStats.first { it.quarter == TransportQuarter.SECOND_HALF }.ticketTotal, 0.001)

        val card = TransitCardEntity(name = "悠遊卡", balance = 127.0, cardNickname = "TPASS")
        assertEquals("悠遊卡-TPASS", card.displayTitle)
        assertTrue(Code39Encoder.isValidMobileCarrier("/AB12345"))
        assertTrue(EInvoiceParser.isValidInvoiceNumber("AB12345678"))
    }
}
