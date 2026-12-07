import Foundation

/// 紧急连按 Esc 解锁跟踪器（纯逻辑，支持确定性单元测试）
///
/// 当外接键盘缺少右 Command 键、Command 键硬件故障或修饰键异常时，
/// 连续快速点按 Esc 键 5 次（2.5 秒内）即可作为备用紧急逃生通道立刻解锁。
///
/// 防擦拭误触设计：
/// - 忽略长按自动重复事件（autorepeat）；
/// - 若连按期间按下了任何其他非 Esc 普通按键，计数立即清零，擦拭布扫过键盘绝不会误触发。
public struct EmergencyEscapeTracker: Equatable, Sendable {
    public let requiredTapCount: Int
    public let timeWindow: TimeInterval

    private var tapTimestamps: [TimeInterval] = []

    public init(requiredTapCount: Int = 5, timeWindow: TimeInterval = 2.5) {
        self.requiredTapCount = max(2, requiredTapCount)
        self.timeWindow = max(0.5, timeWindow)
    }

    /// 当前时间窗口内有效的连续 Esc 点击次数
    public var currentTapCount: Int {
        tapTimestamps.count
    }

    /// 记录一次非自动重复的按键按下事件
    /// - Parameters:
    ///   - isEscapeKey: 是否为 Esc 键（kVK_Escape = 53）
    ///   - timestamp: 当前单调时间戳（秒）
    /// - Returns: 若达到紧急解锁次数返回 `true`
    @discardableResult
    public mutating func recordKeyDown(isEscapeKey: Bool, at timestamp: TimeInterval) -> Bool {
        guard isEscapeKey else {
            reset()
            return false
        }

        // 仅保留时间窗口内的有效连击
        tapTimestamps = tapTimestamps.filter { timestamp - $0 <= timeWindow && timestamp >= $0 }
        tapTimestamps.append(timestamp)

        return tapTimestamps.count >= requiredTapCount
    }

    /// 清理超过时间窗口的旧连击记录（用于定期刷新 HUD 显示）
    public mutating func pruneExpired(at timestamp: TimeInterval) {
        tapTimestamps = tapTimestamps.filter { timestamp - $0 <= timeWindow && timestamp >= $0 }
    }

    public mutating func reset() {
        tapTimestamps.removeAll()
    }
}
