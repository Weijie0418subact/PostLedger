import XCTest
@testable import PostLedger

final class EInvoiceParserTests: XCTestCase {
    func testParsesOfficialMOFTaiwanEInvoiceLeftQRCodeWithoutAsteriskArtifact() {
        // Official MOF Left QR Code format: 77-char header + ":**********:leftCount:totalCount:encoding(1=UTF8):item:qty:price"
        let officialQR = "AB1234567811512119999000001000000010a0000000012345678abcd1234efgh5678ijkl9012:**********:1:1:1:95無鉛汽油:1:266"
        let parsed = EInvoiceParser.parseQRCode(officialQR)

        XCTAssertNotNil(parsed)
        XCTAssertEqual(parsed?.invoiceNumber, "AB12345678")
        XCTAssertEqual(parsed?.amount, 266)
        XCTAssertEqual(parsed?.itemsSummary, "95無鉛汽油 x1")
        XCTAssertFalse(parsed?.itemsSummary.contains("**********") ?? true)

        if let date = parsed?.date {
            let comps = Calendar.current.dateComponents([.year, .month, .day], from: date)
            XCTAssertEqual(comps.year, 2026)
            XCTAssertEqual(comps.month, 12)
            XCTAssertEqual(comps.day, 11)
        }
    }

    func testParsesBase64EncodedQRItemsAndRejectsRightContinuationQR() {
        // "拿鐵" in UTF-8 Base64 = "5ouJ6ZC1"
        let base64Item = Data("拿鐵".utf8).base64EncodedString()
        let qr = "CD876543211151212888800000041000000410000000000000000abcd1234efgh5678ijkl9012:**********:1:1:2:\(base64Item):2:65"
        let parsed = EInvoiceParser.parseQRCode(qr)
        XCTAssertNotNil(parsed)
        XCTAssertEqual(parsed?.amount, 65)
        XCTAssertEqual(parsed?.itemsSummary, "拿鐵 x2")

        // Right-side continuation QR Code starting with "**" must return nil so scanner keeps waiting for Left QR
        let rightQR = "**御飯糰:1:35:美式咖啡:1:45" + String(repeating: " ", count: 70)
        XCTAssertNil(EInvoiceParser.parseQRCode(rightQR))
    }

    func testParsesLegacySimplifiedQRAndMultiLineCSV() {
        let legacyQR = "AB1234567811512119999000001000000010a0000000012345678abcd1234efgh5678ijkl9012**:1:1:95無鉛汽油:1:266"
        let legacyParsed = EInvoiceParser.parseQRCode(legacyQR)
        XCTAssertEqual(legacyParsed?.itemsSummary, "95無鉛汽油 x1")

        let csv = #"""
        發票號碼,發票日期,商店名稱,總計金額,品項明細
        CD87654321,2026/12/10,全家便利商店,95,"拿鐵
        飯糰"
        EF11223344,2026/12/11,"台灣""中油""","1,250",95無鉛汽油
        """#
        let invoices = EInvoiceParser.parseCSV(csv)
        XCTAssertEqual(invoices.count, 2)
        XCTAssertEqual(invoices[0].invoiceNumber, "CD87654321")
        XCTAssertEqual(invoices[0].amount, 95)
        XCTAssertEqual(invoices[0].itemsSummary, "拿鐵、飯糰")
        XCTAssertEqual(invoices[1].invoiceNumber, "EF11223344")
        XCTAssertEqual(invoices[1].sellerName, "台灣\"中油\"")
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
