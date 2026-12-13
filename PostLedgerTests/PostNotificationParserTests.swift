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
}
