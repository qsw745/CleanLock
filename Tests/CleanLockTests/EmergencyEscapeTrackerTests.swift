import XCTest
@testable import CleanLockCore

final class EmergencyEscapeTrackerTests: XCTestCase {
    func testTriggersAfterFiveRapidEscapeTaps() {
        var tracker = EmergencyEscapeTracker(requiredTapCount: 5, timeWindow: 2.5)

        XCTAssertFalse(tracker.recordKeyDown(isEscapeKey: true, at: 10.0))
        XCTAssertFalse(tracker.recordKeyDown(isEscapeKey: true, at: 10.4))
        XCTAssertFalse(tracker.recordKeyDown(isEscapeKey: true, at: 10.8))
        XCTAssertFalse(tracker.recordKeyDown(isEscapeKey: true, at: 11.2))
        XCTAssertEqual(tracker.currentTapCount, 4)

        // 第 5 次连按落在 2.5 秒窗口内 -> 立即触发紧急解锁
        XCTAssertTrue(tracker.recordKeyDown(isEscapeKey: true, at: 11.6))
        XCTAssertEqual(tracker.currentTapCount, 5)
    }

    func testOtherKeyResetsCounterToPreventClothWipeFalseTrigger() {
        var tracker = EmergencyEscapeTracker(requiredTapCount: 5, timeWindow: 2.5)

        _ = tracker.recordKeyDown(isEscapeKey: true, at: 1.0)
        _ = tracker.recordKeyDown(isEscapeKey: true, at: 1.2)
        _ = tracker.recordKeyDown(isEscapeKey: true, at: 1.4)
        XCTAssertEqual(tracker.currentTapCount, 3)

        // 擦拭键盘时扫到任意其他键 -> 立即清零
        XCTAssertFalse(tracker.recordKeyDown(isEscapeKey: false, at: 1.5))
        XCTAssertEqual(tracker.currentTapCount, 0)

        XCTAssertFalse(tracker.recordKeyDown(isEscapeKey: true, at: 1.6))
        XCTAssertEqual(tracker.currentTapCount, 1)
    }

    func testSlowTapsOutsideTimeWindowDoNotTrigger() {
        var tracker = EmergencyEscapeTracker(requiredTapCount: 5, timeWindow: 2.5)

        XCTAssertFalse(tracker.recordKeyDown(isEscapeKey: true, at: 0.0))
        XCTAssertFalse(tracker.recordKeyDown(isEscapeKey: true, at: 1.0))
        XCTAssertFalse(tracker.recordKeyDown(isEscapeKey: true, at: 2.0))
        XCTAssertFalse(tracker.recordKeyDown(isEscapeKey: true, at: 3.0)) // 0.0 已过期
        XCTAssertFalse(tracker.recordKeyDown(isEscapeKey: true, at: 4.0)) // 1.0 已过期
        XCTAssertEqual(tracker.currentTapCount, 3)

        tracker.pruneExpired(at: 10.0)
        XCTAssertEqual(tracker.currentTapCount, 0)
    }
}
