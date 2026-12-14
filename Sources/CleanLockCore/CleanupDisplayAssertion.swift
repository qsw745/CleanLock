import Foundation
import IOKit.pwr_mgt
import os

/// 仅在本次清理中暂停空闲屏保与自动息屏。既不模拟输入，也不阻止手动锁屏或合盖休眠。
public final class CleanupDisplayAssertion: @unchecked Sendable {
    private static let logger = Logger(subsystem: "io.github.qsw745.CleanLock", category: "Power")
    private let lock = NSLock()
    let assertionID: IOPMAssertionID
    private var ended = false

    public init?() {
        var id: IOPMAssertionID = 0
        let result = IOPMAssertionCreateWithName(
            kIOPMAssertionTypePreventUserIdleDisplaySleep as CFString,
            IOPMAssertionLevel(kIOPMAssertionLevelOn),
            "CleanLock cleanup" as CFString,
            &id
        )
        guard result == kIOReturnSuccess else {
            Self.logger.error("Display assertion failed: \(result, privacy: .public)")
            return nil
        }
        assertionID = id
    }

    /// 看门狗可能在主线程卡住时先行释放，重复调用不影响下一次清理。
    public func end() {
        lock.lock()
        let alreadyEnded = ended
        ended = true
        lock.unlock()

        guard !alreadyEnded else { return }
        let result = IOPMAssertionRelease(assertionID)
        if result != kIOReturnSuccess {
            Self.logger.error("Display assertion release failed: \(result, privacy: .public)")
        }
    }

    deinit {
        end()
    }
}
