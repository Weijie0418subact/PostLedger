import XCTest
@testable import PostLedger

final class LedgerScrollPolicyTests: XCTestCase {
    func testCollapseRequiresDownwardMovementAndEnoughScrollableContent() {
        XCTAssertFalse(
            LedgerScrollPolicy.shouldCollapse(
                offsetY: 28,
                deltaFromAnchor: 23,
                maxScrollableY: 177,
                headerHeight: 148
            )
        )
        XCTAssertFalse(
            LedgerScrollPolicy.shouldCollapse(
                offsetY: 29,
                deltaFromAnchor: 22,
                maxScrollableY: 177,
                headerHeight: 148
            )
        )
        XCTAssertFalse(
            LedgerScrollPolicy.shouldCollapse(
                offsetY: 29,
                deltaFromAnchor: 23,
                maxScrollableY: 176,
                headerHeight: 148
            )
        )
        XCTAssertTrue(
            LedgerScrollPolicy.shouldCollapse(
                offsetY: 29,
                deltaFromAnchor: 23,
                maxScrollableY: 177,
                headerHeight: 148
            )
        )
    }

    func testCollapseUsesMinimumHeightForShortHeaders() {
        XCTAssertFalse(
            LedgerScrollPolicy.shouldCollapse(
                offsetY: 29,
                deltaFromAnchor: 23,
                maxScrollableY: 158,
                headerHeight: 100
            )
        )
        XCTAssertTrue(
            LedgerScrollPolicy.shouldCollapse(
                offsetY: 29,
                deltaFromAnchor: 23,
                maxScrollableY: 159,
                headerHeight: 100
            )
        )
    }

    func testExpandRequiresMeaningfulUpwardMovement() {
        XCTAssertTrue(LedgerScrollPolicy.shouldExpandWhileDragging(offsetY: 50, deltaFromAnchor: -35))
        XCTAssertTrue(LedgerScrollPolicy.shouldExpandWhileDragging(offsetY: 2, deltaFromAnchor: -5))
        XCTAssertFalse(LedgerScrollPolicy.shouldExpandWhileDragging(offsetY: 50, deltaFromAnchor: -34))
        XCTAssertFalse(LedgerScrollPolicy.shouldExpandWhileDragging(offsetY: 3, deltaFromAnchor: -5))
    }

    func testIdleExpansionOnlyOccursAtTopAfterCooldown() {
        XCTAssertFalse(
            LedgerScrollPolicy.shouldExpandWhenIdle(
                offsetY: 2,
                elapsedSinceToggle: LedgerScrollPolicy.toggleCooldown - 0.01
            )
        )
        XCTAssertFalse(
            LedgerScrollPolicy.shouldExpandWhenIdle(
                offsetY: 2.1,
                elapsedSinceToggle: LedgerScrollPolicy.toggleCooldown
            )
        )
        XCTAssertTrue(
            LedgerScrollPolicy.shouldExpandWhenIdle(
                offsetY: 2,
                elapsedSinceToggle: LedgerScrollPolicy.toggleCooldown
            )
        )
    }
}
