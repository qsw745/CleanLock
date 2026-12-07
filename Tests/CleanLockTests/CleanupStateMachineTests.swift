import XCTest
@testable import CleanLockCore

final class CleanupStateMachineTests: XCTestCase {
    func testCannotStartWhenNoOptionsEnabled() {
        var sm = CleanupStateMachine()
        let emptyOptions = CleanupOptions(lockKeyboard: false, lockMouse: false, dimDisplays: false)

        XCTAssertFalse(sm.start(with: emptyOptions))
        XCTAssertFalse(sm.isCleaning)
        XCTAssertNil(sm.activeOptions)
    }

    func testStartAndStopWithDimDisplaysAndSleepSafety() {
        var sm = CleanupStateMachine()
        let options = CleanupOptions(lockKeyboard: true, lockMouse: true, dimDisplays: true)

        // 1. 显式开启包含调暗屏幕的清理模式
        XCTAssertTrue(sm.start(with: options))
        XCTAssertTrue(sm.isCleaning)
        XCTAssertEqual(sm.activeOptions, options)

        // 2. 用户正常解锁退出
        XCTAssertTrue(sm.stop(reason: .unlockGesture))
        XCTAssertFalse(sm.isCleaning)
        XCTAssertEqual(sm.lastStopReason, .unlockGesture)

        // 3. 回归原软件 Bug 场景：退出清理后未退出 App，随后 Mac 息屏并唤醒
        XCTAssertFalse(sm.handleSystemSleepOrLock())
        sm.handleSystemWakeOrReopen()

        // 必须严格保持空闲，绝不能自动重新进入清理或调暗状态
        XCTAssertFalse(sm.isCleaning)
        XCTAssertNil(sm.activeOptions)
    }

    func testSleepWhileCleaningImmediatelyAbortsCleanup() {
        var sm = CleanupStateMachine()
        let options = CleanupOptions(lockKeyboard: true, lockMouse: true, dimDisplays: true)

        XCTAssertTrue(sm.start(with: options))
        XCTAssertTrue(sm.isCleaning)

        // 清理进行中触发 Mac 休眠 / 息屏 / 锁屏
        XCTAssertTrue(sm.handleSystemSleepOrLock())
        XCTAssertFalse(sm.isCleaning)
        XCTAssertEqual(sm.lastStopReason, .systemSleepOrLock)

        // 唤醒后依然处于空闲态，不会锁死输入
        sm.handleSystemWakeOrReopen()
        XCTAssertFalse(sm.isCleaning)
    }

    func testEmergencyEscapeTimeoutWatchdogAndWindowCloseAllReleaseCleanly() {
        let reasons: [CleanupStopReason] = [
            .emergencyEscape,
            .safetyTimeout,
            .watchdogFailOpen,
            .windowClosed
        ]
        let options = CleanupOptions(lockKeyboard: true, lockMouse: true, dimDisplays: true, autoUnlockMinutes: 10)
        XCTAssertEqual(options.autoUnlockSeconds, 600)

        for reason in reasons {
            var sm = CleanupStateMachine()
            XCTAssertTrue(sm.start(with: options))
            XCTAssertTrue(sm.stop(reason: reason))
            XCTAssertFalse(sm.isCleaning)
            XCTAssertEqual(sm.lastStopReason, reason)
            XCTAssertNil(sm.activeOptions)
        }

        let noTimeout = CleanupOptions(lockKeyboard: true, lockMouse: false, dimDisplays: false, autoUnlockMinutes: 0)
        XCTAssertNil(noTimeout.autoUnlockSeconds)
    }
}
