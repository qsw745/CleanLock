import XCTest
@testable import CleanLockCore

final class UnlockGestureTrackerTests: XCTestCase {
    func testUnlocksAfterHoldingBothCommandsForThreeSeconds() {
        var tracker = UnlockGestureTracker(requiredDuration: 3.0)

        XCTAssertFalse(tracker.update(leftPressed: true, rightPressed: false, at: 10.0))
        XCTAssertFalse(tracker.isHoldingBoth)
        XCTAssertEqual(tracker.progress, 0.0, accuracy: 0.001)

        // 同时按下左右 Command 开始计时
        XCTAssertFalse(tracker.update(leftPressed: true, rightPressed: true, at: 10.5))
        XCTAssertTrue(tracker.isHoldingBoth)
        XCTAssertEqual(tracker.progress, 0.0, accuracy: 0.001)

        // 1.5 秒时进度为 50%
        XCTAssertFalse(tracker.update(leftPressed: true, rightPressed: true, at: 12.0))
        XCTAssertEqual(tracker.progress, 0.5, accuracy: 0.001)
        XCTAssertEqual(tracker.remainingSeconds, 1.5, accuracy: 0.001)

        // 达到 3.0 秒触发解锁
        XCTAssertTrue(tracker.update(leftPressed: true, rightPressed: true, at: 13.5))
        XCTAssertEqual(tracker.progress, 1.0, accuracy: 0.001)
        XCTAssertEqual(tracker.remainingSeconds, 0.0, accuracy: 0.001)
    }

    func testReleasingEitherKeyResetsTimer() {
        var tracker = UnlockGestureTracker(requiredDuration: 3.0)

        XCTAssertFalse(tracker.update(leftPressed: true, rightPressed: true, at: 1.0))
        XCTAssertFalse(tracker.update(leftPressed: true, rightPressed: true, at: 3.2))
        XCTAssertGreaterThan(tracker.progress, 0.7)

        // 松开右 Command 立即归零
        XCTAssertFalse(tracker.update(leftPressed: true, rightPressed: false, at: 3.3))
        XCTAssertFalse(tracker.isHoldingBoth)
        XCTAssertEqual(tracker.progress, 0.0, accuracy: 0.001)

        // 再次按下需要重新计满 3 秒
        XCTAssertFalse(tracker.update(leftPressed: true, rightPressed: true, at: 4.0))
        XCTAssertFalse(tracker.update(leftPressed: true, rightPressed: true, at: 6.9))
        XCTAssertTrue(tracker.update(leftPressed: true, rightPressed: true, at: 7.0))
    }

    func testResetClearsAllState() {
        var tracker = UnlockGestureTracker(requiredDuration: 3.0)
        _ = tracker.update(leftPressed: true, rightPressed: true, at: 5.0)
        _ = tracker.update(leftPressed: true, rightPressed: true, at: 6.5)

        tracker.reset()
        XCTAssertFalse(tracker.isLeftCommandPressed)
        XCTAssertFalse(tracker.isRightCommandPressed)
        XCTAssertFalse(tracker.isHoldingBoth)
        XCTAssertNil(tracker.holdStartTimestamp)
        XCTAssertEqual(tracker.progress, 0.0, accuracy: 0.001)
    }
}
