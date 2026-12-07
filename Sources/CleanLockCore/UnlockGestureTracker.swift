import Foundation

/// 左右 Command 键同时长按解锁跟踪器（纯逻辑，支持确定性单元测试）
///
/// 通过同时跟踪左/右 Command 物理按键状态与按住起始时间，
/// 避免仅依赖单次 flagsChanged 事件在息屏、锁屏或焦点切换后出现状态错乱。
public struct UnlockGestureTracker: Equatable, Sendable {
    /// 默认需要同时按住左右 Command 键的秒数
    public let requiredDuration: TimeInterval

    /// 左 Command 键当前是否处于按下状态
    public private(set) var isLeftCommandPressed: Bool = false

    /// 右 Command 键当前是否处于按下状态
    public private(set) var isRightCommandPressed: Bool = false

    /// 双 Command 同时按下的起始时刻（单调时间戳，单位秒）
    public private(set) var holdStartTimestamp: TimeInterval?

    /// 当前已按住时长（秒）
    public private(set) var elapsedDuration: TimeInterval = 0

    public init(requiredDuration: TimeInterval = 3.0) {
        self.requiredDuration = max(0.5, requiredDuration)
    }

    /// 是否正处于双 Command 同时按住的状态
    public var isHoldingBoth: Bool {
        isLeftCommandPressed && isRightCommandPressed && holdStartTimestamp != nil
    }

    /// 当前解锁进度（0.0 ~ 1.0）
    public var progress: Double {
        guard isHoldingBoth else { return 0.0 }
        return min(1.0, max(0.0, elapsedDuration / requiredDuration))
    }

    /// 剩余需要按住的秒数
    public var remainingSeconds: TimeInterval {
        max(0.0, requiredDuration - elapsedDuration)
    }

    /// 更新当前左右 Command 键状态并返回是否已达到解锁时长
    /// - Parameters:
    ///   - leftPressed: 左 Command（keyCode 55 / NX_DEVICELCMDKEYMASK）是否按下
    ///   - rightPressed: 右 Command（keyCode 54 / NX_DEVICERCMDKEYMASK）是否按下
    ///   - timestamp: 当前单调递增时间戳（如 `ProcessInfo.processInfo.systemUptime`）
    /// - Returns: 若本次更新达到了解锁条件，返回 `true`
    @discardableResult
    public mutating func update(
        leftPressed: Bool,
        rightPressed: Bool,
        at timestamp: TimeInterval
    ) -> Bool {
        isLeftCommandPressed = leftPressed
        isRightCommandPressed = rightPressed

        if leftPressed && rightPressed {
            if let start = holdStartTimestamp {
                elapsedDuration = max(0.0, timestamp - start)
            } else {
                holdStartTimestamp = timestamp
                elapsedDuration = 0.0
            }
            return elapsedDuration >= requiredDuration
        } else {
            holdStartTimestamp = nil
            elapsedDuration = 0.0
            return false
        }
    }

    /// 清理所有按键与计时状态（退出清理模式或系统休眠时调用）
    public mutating func reset() {
        isLeftCommandPressed = false
        isRightCommandPressed = false
        holdStartTimestamp = nil
        elapsedDuration = 0.0
    }
}
