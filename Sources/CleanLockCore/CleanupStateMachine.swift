import Foundation

/// 清理会话结束原因
public enum CleanupStopReason: Equatable, Sendable {
    /// 用户通过长按左右 Command 键 3 秒解锁
    case unlockGesture
    /// 用户通过连续快按 5 次 Esc 紧急逃生解锁
    case emergencyEscape
    /// 到达设定的安全自动解锁时长，自动解除全部锁定
    case safetyTimeout
    /// 用户手动点击解锁按钮（如未锁定鼠标时）或菜单栏退出
    case manualButton
    /// 清理期间关闭了主窗口，出于安全原则自动解除锁定
    case windowClosed
    /// 系统即将休眠、息屏、屏保或锁屏，主动中止清理以防止唤醒后黑屏或输入锁死
    case systemSleepOrLock
    /// 主线程看门狗或事件拦截器熔断保护触发，自动放行输入以防系统假死
    case watchdogFailOpen
    /// 权限失效或事件拦截器创建失败
    case permissionOrTapFailure
    /// 应用即将退出
    case appWillTerminate
}

/// 清理状态机：作为全应用唯一的清理状态数据源
///
/// 关键约束（彻底根治参考软件的息屏残留与系统锁死 Bug）：
/// 1. 仅允许由用户显式点击「开始清理」进入 `.cleaning` 状态；
/// 2. 休眠、息屏、锁屏、唤醒、窗口重新打开等任何系统事件都绝不会自动触发清理；
/// 3. 若清理进行中发生休眠/息屏/锁屏/熔断/超时，立即转换回 `.idle` 并销毁全部拦截器与遮罩窗口。
public struct CleanupStateMachine: Equatable, Sendable {
    public enum Phase: Equatable, Sendable {
        case idle
        case cleaning(CleanupOptions)
    }

    public private(set) var phase: Phase = .idle
    public private(set) var lastStopReason: CleanupStopReason?

    public init() {}

    public var isCleaning: Bool {
        if case .cleaning = phase {
            return true
        }
        return false
    }

    public var activeOptions: CleanupOptions? {
        if case .cleaning(let options) = phase {
            return options
        }
        return nil
    }

    /// 显式开始清理；若已在清理中或未勾选任何防护项，则返回 false
    @discardableResult
    public mutating func start(with options: CleanupOptions) -> Bool {
        guard !isCleaning, options.hasAnyOptionEnabled else {
            return false
        }
        phase = .cleaning(options)
        lastStopReason = nil
        return true
    }

    /// 结束清理并回到空闲态；若当前本就处于空闲态则返回 false
    @discardableResult
    public mutating func stop(reason: CleanupStopReason) -> Bool {
        guard isCleaning else {
            return false
        }
        phase = .idle
        lastStopReason = reason
        return true
    }

    /// 系统休眠 / 息屏 / 锁屏安全处理：
    /// 若正在清理则立即退出清理，若处于空闲态则保持空闲不做任何操作
    @discardableResult
    public mutating func handleSystemSleepOrLock() -> Bool {
        stop(reason: .systemSleepOrLock)
    }

    /// 系统唤醒 / 屏幕点亮 / 重新打开窗口处理：
    /// 永远不自动启动清理，确保状态严格保持为 `.idle`
    public mutating func handleSystemWakeOrReopen() {
        // 明确不改变状态，绝不自动进入清理模式
    }
}
