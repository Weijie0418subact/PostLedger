import XCTest
@testable import PostLedger

final class PostNotificationParserTests: XCTestCase {
    func testParsesExpenseWithFuelCategory() {
        let parsed = PostNotificationParser.parse(
            title: "行動郵局帳務異動",
            body: "您的郵局帳戶***5678於2026/12/11 14:20台灣Pay消費扣款NT$135元，特約商店：台灣中油。"
        )
        XCTAssertNotNil(parsed)
        XCTAssertEqual(parsed?.detectedBank, .postOffice)
        XCTAssertEqual(parsed?.kind, .expense)
        XCTAssertEqual(parsed?.amount, 135)
        XCTAssertEqual(parsed?.accountTail, "5678")
        XCTAssertEqual(parsed?.suggestedCategory, "油費")
        XCTAssertEqual(parsed?.isTransport, true)
    }

    func testParsesIncomeSalaryNotificationAndIgnoresMessageCharacterFalsePositive() {
        let parsed = PostNotificationParser.parse(
            title: "行動郵局入帳通知",
            body: "您有一筆金額為新臺幣 32,500 元之轉入款項（摘要：薪資發放），帳戶末碼 1234。"
        )
        XCTAssertNotNil(parsed)
        XCTAssertEqual(parsed?.kind, .income)
        XCTAssertEqual(parsed?.amount, 32500)
        XCTAssertEqual(parsed?.accountTail, "1234")
        XCTAssertEqual(parsed?.suggestedCategory, "薪資／獎金")

        // "交易訊息" contains "息" but must NOT be misclassified as "利息／投資"
        let normalIncoming = PostNotificationParser.parse(
            title: "行動郵局交易訊息",
            body: "您的帳戶末碼 1234 轉入 NT$ 1,200 元。"
        )
        XCTAssertEqual(normalIncoming?.kind, .income)
        XCTAssertEqual(normalIncoming?.suggestedCategory, "其他項目")
    }

    func testUncommadBalanceDigitMerchantsForeignCurrencyAndInterbankTransfer() {
        // Uncomma'd balance (10580元) must be stripped completely without leaving "80元"
        let uncommadBalanceOnly = PostNotificationParser.parse(
            title: "行動郵局通知",
            body: "您的存簿儲金帳戶最新餘額 10580元。"
        )
        XCTAssertNil(uncommadBalanceOnly)

        let transferWithUncommadBalance = PostNotificationParser.parse(
            title: "永豐銀行",
            body: "您帳號***5678跨行轉出 5,000 元，手續費0元，帳戶餘額 10580元。"
        )
        XCTAssertEqual(transferWithUncommadBalance?.amount, 5000)
        // "跨行轉出" with zero fee must NOT be misclassified as "手續費／稅金"
        XCTAssertNotEqual(transferWithUncommadBalance?.suggestedCategory, "手續費／稅金")

        // Digit-prefixed store names ("50嵐", "85度C") must extract price rather than brand digits
        let drink50Lan = PostNotificationParser.parse(
            title: "中國信託消費通知",
            body: "刷卡消費：50嵐 65元"
        )
        XCTAssertEqual(drink50Lan?.amount, 65)
        XCTAssertEqual(drink50Lan?.suggestedCategory, "飲料費")

        let cafe85C = PostNotificationParser.parse(
            title: "永豐信用卡",
            body: "消費：85度C 120元"
        )
        XCTAssertEqual(cafe85C?.amount, 120)

        // Foreign currency US$ without TWD equivalent must not record 1:1 as TWD
        let foreignOnly = PostNotificationParser.parse(
            title: "中國信託消費通知",
            body: "您的信用卡於 Apple 刷卡消費 US$ 9.99。"
        )
        XCTAssertNil(foreignOnly)

        // Post Office card used at "大戶屋" must detect Post Office rather than SinoPac DAWHO
        let ootoya = PostNotificationParser.parse(
            title: "行動郵局帳務異動",
            body: "您於大戶屋刷卡消費 NT$ 380 元。"
        )
        XCTAssertEqual(ootoya?.detectedBank, .postOffice)
        XCTAssertEqual(ootoya?.amount, 380)
    }

    func testNewYearEveYearlessDateRollover() {
        var comps = DateComponents()
        comps.year = 2027
        comps.month = 1
        comps.day = 1
        comps.hour = 0
        comps.minute = 2
        let jan1 = Calendar.current.date(from: comps)!

        let parsed = PostNotificationParser.parse(
            title: "中國信託消費通知",
            body: "您尾號8899的中國信託卡於12/31 23:58在全家刷卡消費NT$120元。",
            receivedAt: jan1
        )
        XCTAssertNotNil(parsed)
        let txYear = Calendar.current.component(.year, from: parsed!.date)
        XCTAssertEqual(txYear, 2026)
    }

    func testParsesSplitRailAndLightRailTickets() {
        let hsr = PostNotificationParser.parse(
            title: "行動郵局通知",
            body: "帳戶**9012 VISA金融卡消費扣款 1,490 元（台灣高鐵）。"
        )
        XCTAssertEqual(hsr?.suggestedCategory, "高鐵")
        XCTAssertEqual(hsr?.isTransport, true)

        let tra = PostNotificationParser.parse(
            title: "行動郵局通知",
            body: "帳戶**9012 消費扣款 350 元（台鐵）。"
        )
        XCTAssertEqual(tra?.suggestedCategory, "台鐵")
        XCTAssertEqual(tra?.isTransport, true)

        let mrt = PostNotificationParser.parse(
            title: "行動郵局通知",
            body: "帳戶**9012 消費扣款 40 元（台北捷運）。"
        )
        XCTAssertEqual(mrt?.suggestedCategory, "捷運")
        XCTAssertEqual(mrt?.isTransport, true)

        let lrt = PostNotificationParser.parse(
            title: "行動郵局通知",
            body: "帳戶**9012 消費扣款 25 元（淡海輕軌）。"
        )
        XCTAssertEqual(lrt?.suggestedCategory, "輕軌")
        XCTAssertEqual(lrt?.isTransport, true)
    }

    func testReturnsNilWhenNoAmountExists() {
        let parsed = PostNotificationParser.parse(
            title: "行動郵局公告",
            body: "系統將於凌晨進行例行維護，敬請見諒。"
        )
        XCTAssertNil(parsed)
    }

    func testParsesCTBCTransferOutIgnoresAccountBalance() {
        let parsed = PostNotificationParser.parse(
            title: "中國信託 Home Bank",
            body: "您尾數1234之臺幣活儲帳戶於2026/12/15 14:20轉出TWD 1,500元，帳戶餘額TWD 25,000元。"
        )
        XCTAssertNotNil(parsed)
        XCTAssertEqual(parsed?.detectedBank, .ctbc)
        XCTAssertEqual(parsed?.kind, .expense)
        XCTAssertEqual(parsed?.amount ?? -1, 1500, accuracy: 0.001)
        XCTAssertEqual(parsed?.accountTail, "1234")
    }

    func testParsesCTBCCardPurchaseAndRefund() {
        let purchase = PostNotificationParser.parse(
            title: "中國信託消費通知",
            body: "您尾號8899的中國信託卡於12/15 18:45在台灣高鐵刷卡消費NT$900元。"
        )
        XCTAssertNotNil(purchase)
        XCTAssertEqual(purchase?.detectedBank, .ctbc)
        XCTAssertEqual(purchase?.kind, .expense)
        XCTAssertEqual(purchase?.amount ?? -1, 900, accuracy: 0.001)
        XCTAssertEqual(purchase?.accountTail, "8899")
        XCTAssertEqual(purchase?.suggestedCategory, "高鐵")
        XCTAssertEqual(purchase?.isTransport, true)

        let refund = PostNotificationParser.parse(
            title: "中國信託通知",
            body: "卡號末四碼8899消費退刷NT$320元。"
        )
        XCTAssertNotNil(refund)
        XCTAssertEqual(refund?.detectedBank, .ctbc)
        XCTAssertEqual(refund?.kind, .income)
        XCTAssertEqual(refund?.amount ?? -1, 320, accuracy: 0.001)
    }

    func testParsesSinoPacAndDAWHONotifications() {
        let transferOut = PostNotificationParser.parse(
            title: "永豐銀行",
            body: "【永豐銀行】您帳號***5678於2026/12/15 15:30轉出TWD 2,000元，手續費0元，帳戶餘額TWD 30,000元。"
        )
        XCTAssertNotNil(transferOut)
        XCTAssertEqual(transferOut?.detectedBank, .sinopac)
        XCTAssertEqual(transferOut?.kind, .expense)
        XCTAssertEqual(transferOut?.amount ?? -1, 2000, accuracy: 0.001)
        XCTAssertEqual(transferOut?.accountTail, "5678")
        XCTAssertNotEqual(transferOut?.suggestedCategory, "手續費／稅金")

        let dawhoIncome = PostNotificationParser.parse(
            title: "DAWHO 通知",
            body: "【DAWHO】您的臺幣帳戶末四碼9012於12/15 11:20入帳NT$15,000元。"
        )
        XCTAssertNotNil(dawhoIncome)
        XCTAssertEqual(dawhoIncome?.detectedBank, .sinopac)
        XCTAssertEqual(dawhoIncome?.kind, .income)
        XCTAssertEqual(dawhoIncome?.amount ?? -1, 15000, accuracy: 0.001)
        XCTAssertEqual(dawhoIncome?.accountTail, "9012")

        let cardSpend = PostNotificationParser.parse(
            title: "永豐信用卡",
            body: "卡號末四碼4321於2026/12/15 19:05在全聯福利中心刷卡消費TWD 486元。"
        )
        XCTAssertNotNil(cardSpend)
        XCTAssertEqual(cardSpend?.detectedBank, .sinopac)
        XCTAssertEqual(cardSpend?.kind, .expense)
        XCTAssertEqual(cardSpend?.amount ?? -1, 486, accuracy: 0.001)
        XCTAssertEqual(cardSpend?.merchant, "全聯福利中心")
        XCTAssertEqual(cardSpend?.suggestedCategory, "日用品")
    }

    func testMatchesSubscriptionRuleByDateAndExactAmount() {
        let disney = SubscriptionRule(
            name: "Disney+",
            amount: 260,
            billingDay: 16,
            categoryName: "娛樂／訂閱",
            isEnabled: true
        )
        let disabledNetflix = SubscriptionRule(
            name: "Netflix",
            amount: 260,
            billingDay: 16,
            categoryName: "娛樂／訂閱",
            isEnabled: false
        )
        let monthEndCloud = SubscriptionRule(
            name: "iCloud+",
            amount: 90,
            billingDay: 31,
            categoryName: "電信／網路費",
            isEnabled: true
        )
        let rules = [disabledNetflix, disney, monthEndCloud]

        let matchedTx = PostNotificationParser.parse(
            title: "中國信託消費通知",
            body: "您尾號8899的中國信託卡於2026/12/16 09:15刷卡消費扣款NT$260元。"
        )
        XCTAssertNotNil(matchedTx)
        let hit = PostNotificationParser.matchSubscription(for: matchedTx!, rules: rules)
        XCTAssertEqual(hit?.name, "Disney+")
        XCTAssertEqual(hit?.categoryName, "娛樂／訂閱")

        let wrongDay = PostNotificationParser.parse(
            title: "中國信託消費通知",
            body: "您尾號8899的中國信託卡於2026/12/15 09:15刷卡消費扣款NT$260元。"
        )!
        XCTAssertNil(PostNotificationParser.matchSubscription(for: wrongDay, rules: rules))

        let wrongAmount = PostNotificationParser.parse(
            title: "中國信託消費通知",
            body: "您尾號8899的中國信託卡於2026/12/16 09:15刷卡消費扣款NT$290元。"
        )!
        XCTAssertNil(PostNotificationParser.matchSubscription(for: wrongAmount, rules: rules))

        let income = PostNotificationParser.parse(
            title: "行動郵局入帳通知",
            body: "您有一筆金額為新臺幣260元之轉入款項，時間2026/12/16 10:00。"
        )!
        XCTAssertNil(PostNotificationParser.matchSubscription(for: income, rules: rules))

        let febEnd = PostNotificationParser.parse(
            title: "永豐信用卡",
            body: "卡號末四碼4321於2026/02/28 08:00刷卡消費扣款NT$90元。"
        )!
        XCTAssertEqual(PostNotificationParser.matchSubscription(for: febEnd, rules: rules)?.name, "iCloud+")
    }

    func testParsesROCDatesWithoutTruncatingMonthOrUsingADYear115() {
        var cal = Calendar(identifier: .gregorian)
        cal.timeZone = .current
        let dec21 = cal.date(from: DateComponents(year: 2026, month: 12, day: 21, hour: 14, minute: 25))!

        // 3-digit ROC date in December must NOT match "2/21 14:20" (Feb 21)
        let rocDec = PostNotificationParser.parse(
            title: "行動郵局帳務異動",
            body: "您的郵局帳戶***5678於115/12/21 14:20消費扣款NT$180元，特約商店：全聯福利中心。",
            receivedAt: dec21
        )
        XCTAssertNotNil(rocDec)
        let rocDecComps = cal.dateComponents([.year, .month, .day, .hour, .minute], from: rocDec!.date)
        XCTAssertEqual(rocDecComps.year, 2026)
        XCTAssertEqual(rocDecComps.month, 12)
        XCTAssertEqual(rocDecComps.day, 21)
        XCTAssertEqual(rocDecComps.hour, 14)
        XCTAssertEqual(rocDecComps.minute, 20)

        // 3-digit ROC date in November must NOT match "1/15 09:30" (Jan 15)
        let nov15 = cal.date(from: DateComponents(year: 2026, month: 11, day: 15, hour: 9, minute: 35))!
        let rocNov = PostNotificationParser.parse(
            title: "行動郵局帳務異動",
            body: "您的郵局帳戶***5678於115/11/15 09:30消費扣款NT$95元。",
            receivedAt: nov15
        )
        XCTAssertNotNil(rocNov)
        let rocNovComps = cal.dateComponents([.year, .month, .day], from: rocNov!.date)
        XCTAssertEqual(rocNovComps.year, 2026)
        XCTAssertEqual(rocNovComps.month, 11)
        XCTAssertEqual(rocNovComps.day, 15)

        // 4-digit zero-padded ROC year `0115/12/21 14:20` must convert to 2026, NOT year 0115 AD
        let paddedROC = PostNotificationParser.parse(
            title: "行動郵局通知",
            body: "帳戶***1234於0115/12/21 14:20轉出消費扣款NT$250元。",
            receivedAt: dec21
        )
        XCTAssertNotNil(paddedROC)
        let paddedComps = cal.dateComponents([.year, .month, .day], from: paddedROC!.date)
        XCTAssertEqual(paddedComps.year, 2026)
        XCTAssertEqual(paddedComps.month, 12)
        XCTAssertEqual(paddedComps.day, 21)

        // Chinese ROC format & date-only ROC format
        let chineseROC = PostNotificationParser.parse(
            title: "行動郵局通知",
            body: "您於民國115年12月21日 14:15消費扣款NT$120元。",
            receivedAt: dec21
        )
        XCTAssertNotNil(chineseROC)
        let chineseComps = cal.dateComponents([.year, .month, .day, .hour, .minute], from: chineseROC!.date)
        XCTAssertEqual(chineseComps.year, 2026)
        XCTAssertEqual(chineseComps.month, 12)
        XCTAssertEqual(chineseComps.day, 21)

        // Promotional future date-only without time must be ignored in favor of receivedAt
        let apr20 = cal.date(from: DateComponents(year: 2026, month: 4, day: 20, hour: 12, minute: 0))!
        let promo = PostNotificationParser.parse(
            title: "中國信託消費通知",
            body: "您刷卡消費NT$150元！活動至2026/12/31止。",
            receivedAt: apr20
        )
        XCTAssertNotNil(promo)
        XCTAssertEqual(cal.component(.month, from: promo!.date), 4)
        XCTAssertEqual(cal.component(.day, from: promo!.date), 20)
    }

    func testSanitizesInvalidShortcutTimestampAndRepairsCorruptedShortcutDates() {
        var cal = Calendar(identifier: .gregorian)
        cal.timeZone = .current
        let now = cal.date(from: DateComponents(year: 2026, month: 12, day: 21, hour: 15, minute: 0))!

        // Uninitialized 2001 date from Shortcuts falls back to now
        let epoch2001 = Date(timeIntervalSinceReferenceDate: 0)
        XCTAssertEqual(PostNotificationParser.sanitizeReceivedAt(epoch2001, now: now), now)

        // Previously stored AD year 0115 gets repaired to 2026-12-21
        let badYear115 = cal.date(from: DateComponents(year: 115, month: 12, day: 21, hour: 14, minute: 20))!
        let repaired115 = PostNotificationParser.repairedShortcutDate(
            currentDate: badYear115,
            rawNotificationText: "行動郵局 帳戶***1234於0115/12/21 14:20轉出消費扣款NT$250元。",
            createdAt: now,
            now: now
        )
        XCTAssertNotNil(repaired115)
        XCTAssertEqual(cal.component(.year, from: repaired115!), 2026)
        XCTAssertEqual(cal.component(.month, from: repaired115!), 12)

        // Previously misparsed Feb 21 from `115/12/21` gets repaired back to Dec 21
        let badFeb21 = cal.date(from: DateComponents(year: 2026, month: 2, day: 21, hour: 14, minute: 20))!
        let repairedFeb = PostNotificationParser.repairedShortcutDate(
            currentDate: badFeb21,
            rawNotificationText: "行動郵局 帳戶***1234於115/12/21 14:20消費扣款NT$180元。",
            createdAt: now,
            now: now
        )
        XCTAssertNotNil(repairedFeb)
        XCTAssertEqual(cal.component(.year, from: repairedFeb!), 2026)
        XCTAssertEqual(cal.component(.month, from: repairedFeb!), 12)
        XCTAssertEqual(cal.component(.day, from: repairedFeb!), 21)
    }
}
