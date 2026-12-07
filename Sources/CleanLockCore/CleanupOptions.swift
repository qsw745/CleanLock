import Foundation

/// 清理模式配置项，对应主界面中的三个开关
public struct CleanupOptions: Equatable, Sendable, Codable {
    /// 是否锁定键盘与媒体功能键
    public var lockKeyboard: Bool
    /// 是否锁定鼠标点击、移动、滚轮与触控板手势
    public var lockMouse: Bool
    /// 是否调暗全部显示器（采用全屏深色遮罩，不改动底层硬件 Gamma/亮度，杜绝息屏后黑屏残留）
    public var dimDisplays: Bool

    public init(
        lockKeyboard: Bool = true,
        lockMouse: Bool = true,
        dimDisplays: Bool = false
    ) {
        self.lockKeyboard = lockKeyboard
        self.lockMouse = lockMouse
        self.dimDisplays = dimDisplays
    }

    /// 至少开启了一项清理防护时才允许开始清理
    public var hasAnyOptionEnabled: Bool {
        lockKeyboard || lockMouse || dimDisplays
    }

    /// 是否需要 macOS 辅助功能（Accessibility）权限来拦截全局键鼠输入
    public var requiresAccessibilityPermission: Bool {
        lockKeyboard || lockMouse
    }
}

/// 清理配置的持久化存取
public final class CleanupOptionsStore {
    private enum Keys {
        static let lockKeyboard = "cleanlock.option.lockKeyboard"
        static let lockMouse = "cleanlock.option.lockMouse"
        static let dimDisplays = "cleanlock.option.dimDisplays"
    }

    private let defaults: UserDefaults

    public init(defaults: UserDefaults = .standard) {
        self.defaults = defaults
    }

    public func load() -> CleanupOptions {
        let lockKeyboard = defaults.object(forKey: Keys.lockKeyboard) as? Bool ?? true
        let lockMouse = defaults.object(forKey: Keys.lockMouse) as? Bool ?? true
        let dimDisplays = defaults.object(forKey: Keys.dimDisplays) as? Bool ?? false
        return CleanupOptions(
            lockKeyboard: lockKeyboard,
            lockMouse: lockMouse,
            dimDisplays: dimDisplays
        )
    }

    public func save(_ options: CleanupOptions) {
        defaults.set(options.lockKeyboard, forKey: Keys.lockKeyboard)
        defaults.set(options.lockMouse, forKey: Keys.lockMouse)
        defaults.set(options.dimDisplays, forKey: Keys.dimDisplays)
    }
}
