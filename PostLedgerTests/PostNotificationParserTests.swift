import XCTest
@testable import PostLedger

final class PostNotificationParserTests: XCTestCase {
    func testParsesExpenseWithFuelCategory() {
        let parsed = PostNotificationParser.parse(
            title: "行動郵局帳務異動",
            body: "您的郵局帳戶***5678於2026/12/11 14:20台灣Pay消費扣款NT$135元，特約商店：台灣中油。"
        )
        XCTAssertNotNil(parsed)
        XCTAssertEqual(parsed?.kind, .expense)
        XCTAssertEqual(parsed?.amount, 135)
        XCTAssertEqual(parsed?.accountTail, "5678")
        XCTAssertEqual(parsed?.suggestedCategory, "油費")
        XCTAssertEqual(parsed?.isTransport, true)
    }

    func testParsesIncomeSalaryNotification() {
        let parsed = PostNotificationParser.parse(
            title: "行動郵局入帳通知",
            body: "您有一筆金額為新臺幣 32,500 元之轉入款項（摘要：薪資發放），帳戶末碼 1234。"
        )
        XCTAssertNotNil(parsed)
        XCTAssertEqual(parsed?.kind, .income)
        XCTAssertEqual(parsed?.amount, 32500)
        XCTAssertEqual(parsed?.accountTail, "1234")
        XCTAssertEqual(parsed?.suggestedCategory, "薪資／獎金")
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

        // Exact day (12/16) and amount (260) matches Disney+
        let matchedTx = PostNotificationParser.parse(
            title: "中國信託消費通知",
            body: "您尾號8899的中國信託卡於2026/12/16 09:15刷卡消費扣款NT$260元。"
        )
        XCTAssertNotNil(matchedTx)
        let hit = PostNotificationParser.matchSubscription(for: matchedTx!, rules: rules)
        XCTAssertEqual(hit?.name, "Disney+")
        XCTAssertEqual(hit?.categoryName, "娛樂／訂閱")

        // Wrong day -> nil
        let wrongDay = PostNotificationParser.parse(
            title: "中國信託消費通知",
            body: "您尾號8899的中國信託卡於2026/12/15 09:15刷卡消費扣款NT$260元。"
        )!
        XCTAssertNil(PostNotificationParser.matchSubscription(for: wrongDay, rules: rules))

        // Wrong amount -> nil
        let wrongAmount = PostNotificationParser.parse(
            title: "中國信託消費通知",
            body: "您尾號8899的中國信託卡於2026/12/16 09:15刷卡消費扣款NT$290元。"
        )!
        XCTAssertNil(PostNotificationParser.matchSubscription(for: wrongAmount, rules: rules))

        // Income on same day & amount -> nil
        let income = PostNotificationParser.parse(
            title: "行動郵局入帳通知",
            body: "您有一筆金額為新臺幣260元之轉入款項，時間2026/12/16 10:00。"
        )!
        XCTAssertNil(PostNotificationParser.matchSubscription(for: income, rules: rules))

        // Day 31 clamps cleanly to Feb 28 in non-leap year 2026
        let febEnd = PostNotificationParser.parse(
            title: "永豐信用卡",
            body: "卡號末四碼4321於2026/02/28 08:00刷卡消費扣款NT$90元。"
        )!
        XCTAssertEqual(PostNotificationParser.matchSubscription(for: febEnd, rules: rules)?.name, "iCloud+")
    }
}
