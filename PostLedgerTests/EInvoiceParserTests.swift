import XCTest
@testable import PostLedger

final class EInvoiceParserTests: XCTestCase {
    func testParsesTaiwanEInvoiceQRCode() {
        // 0x10a = 266 TWD, ROC 1151211 -> 2026-12-11
        let qr = "AB1234567811512119999000001000000010a0000000012345678abcd1234efgh5678ijkl9012**:1:1:95無鉛汽油:1:266"
        let parsed = EInvoiceParser.parseQRCode(qr)

        XCTAssertNotNil(parsed)
        XCTAssertEqual(parsed?.invoiceNumber, "AB12345678")
        XCTAssertEqual(parsed?.amount, 266)
        XCTAssertTrue(parsed?.itemsSummary.contains("95無鉛汽油") ?? false)

        if let date = parsed?.date {
            let comps = Calendar.current.dateComponents([.year, .month, .day], from: date)
            XCTAssertEqual(comps.year, 2026)
            XCTAssertEqual(comps.month, 12)
            XCTAssertEqual(comps.day, 11)
        }
    }

    func testParsesCSVInvoices() {
        let csv = """
        發票號碼,發票日期,商店名稱,總計金額,品項明細
        CD87654321,2026/12/10,全家便利商店,95,拿鐵與飯糰
        EF11223344,2026/12/11,台灣中油,"1,250",95無鉛汽油
        """
        let invoices = EInvoiceParser.parseCSV(csv)
        XCTAssertEqual(invoices.count, 2)
        XCTAssertEqual(invoices[0].invoiceNumber, "CD87654321")
        XCTAssertEqual(invoices[0].amount, 95)
        XCTAssertEqual(invoices[1].invoiceNumber, "EF11223344")
        XCTAssertEqual(invoices[1].amount, 1250)
    }

    func testMobileCarrierValidationAndCode39Encoding() {
        XCTAssertTrue(Code39Encoder.isValidMobileCarrier("/AB12345"))
        XCTAssertTrue(Code39Encoder.isValidMobileCarrier("/A+B-C.1"))
        XCTAssertFalse(Code39Encoder.isValidMobileCarrier("AB12345"))
        XCTAssertFalse(Code39Encoder.isValidMobileCarrier("/123"))

        let segments = Code39Encoder.encode("/AB12345")
        XCTAssertNotNil(segments)
        XCTAssertFalse(segments?.isEmpty ?? true)
    }
}
