import Foundation

/// 应用支持的语言选项
public enum AppLanguage: String, CaseIterable, Identifiable, Sendable {
    case system
    case english = "en"
    case simplifiedChinese = "zh-Hans"

    public var id: String { rawValue }

    /// 根据系统首选语言列表解析最终生效语言
    public func resolved(preferredLanguages: [String] = Locale.preferredLanguages) -> ResolvedLanguage {
        switch self {
        case .english:
            return .english
        case .simplifiedChinese:
            return .simplifiedChinese
        case .system:
            if let first = preferredLanguages.first?.lowercased(), first.hasPrefix("zh") {
                return .simplifiedChinese
            }
            return .english
        }
    }

    public var pickerTitle: String {
        switch self {
        case .system:
            return "Auto / 自动"
        case .english:
            return "English"
        case .simplifiedChinese:
            return "简体中文"
        }
    }
}

/// 实际渲染语言
public enum ResolvedLanguage: String, Equatable, Sendable {
    case english = "en"
    case simplifiedChinese = "zh-Hans"
}

/// 中英文文案集中管理，支持界面内即时切换而无需重启应用
public struct L10n: Sendable {
    public let language: ResolvedLanguage

    public init(language: ResolvedLanguage) {
        self.language = language
    }

    private func pick(en: String, zh: String) -> String {
        language == .simplifiedChinese ? zh : en
    }

    public var appName: String {
        "CleanLock"
    }

    public var settingsSectionTitle: String {
        pick(en: "Cleanup Settings", zh: "清理设置")
    }

    public var lockKeyboardTitle: String {
        pick(en: "Lock Keyboard", zh: "锁定键盘")
    }

    public var lockMouseTitle: String {
        pick(en: "Lock Mouse", zh: "锁定鼠标")
    }

    public var dimDisplaysTitle: String {
        pick(en: "Dim Displays", zh: "调暗屏幕")
    }

    public var autoUnlockTitle: String {
        pick(en: "Safety Auto-Unlock", zh: "安全自动解锁")
    }

    public func autoUnlockOptionLabel(_ minutes: Int) -> String {
        if minutes <= 0 {
            return pick(en: "Off", zh: "关闭")
        }
        return pick(en: "\(minutes) min", zh: "\(minutes) 分钟")
    }

    public var unlockInstruction: String {
        pick(
            en: "Hold both Command keys for 3s to unlock",
            zh: "同时按住左右 Command 键 3 秒解锁"
        )
    }

    public var tryHoldingPrompt: String {
        pick(
            en: "Try pressing left & right ⌘ now to test",
            zh: "现在就可以试试同时按住左右 ⌘ 键"
        )
    }

    public var holdRightCommandNext: String {
        pick(
            en: "Left ⌘ pressed — now hold Right ⌘ too!",
            zh: "已按下左 ⌘，再同时按住右 ⌘ 键！"
        )
    }

    public var holdLeftCommandNext: String {
        pick(
            en: "Right ⌘ pressed — now hold Left ⌘ too!",
            zh: "已按下右 ⌘，再同时按住左 ⌘ 键！"
        )
    }

    public var practiceHoldingTitle: String {
        pick(
            en: "Great! Keep holding both ⌘ keys…",
            zh: "很好！继续同时按住左右 ⌘ 键…"
        )
    }

    public var practiceCompletedTitle: String {
        pick(
            en: "Unlock gesture ready! You can start cleaning now.",
            zh: "已掌握解锁方式！现在可以放心开始清理。"
        )
    }

    public var leftCommandLabel: String {
        pick(en: "Left", zh: "左")
    }

    public var rightCommandLabel: String {
        pick(en: "Right", zh: "右")
    }

    public var spaceKeyLabel: String {
        pick(en: "Space", zh: "空格键")
    }

    public var hold3sBadge: String {
        pick(en: "Hold 3s", zh: "长按 3 秒")
    }

    public var emergencyEscapeHint: String {
        pick(
            en: "Backup escape: Esc 5× quickly · Touch ID lock",
            zh: "应急退出：连按 5 次 Esc · 或按 Touch ID 锁屏"
        )
    }

    public func emergencyEscapeProgressText(current: Int, total: Int) -> String {
        pick(
            en: "Emergency unlock: Esc \(current)/\(total)…",
            zh: "应急解锁：已连按 Esc \(current)/\(total)…"
        )
    }

    public var startCleanupButton: String {
        pick(en: "Start Cleanup", zh: "开始清理")
    }

    public var stopCleanupButton: String {
        pick(en: "Unlock Now", zh: "立即解锁")
    }

    public var cleaningActiveTitle: String {
        pick(en: "Cleanup Mode Active", zh: "正在清理模式中")
    }

    public var cleaningActiveSubtitle: String {
        pick(
            en: "Safe to wipe your keyboard, trackpad, and screen.",
            zh: "现在可以放心擦拭键盘、触控板和屏幕了。"
        )
    }

    public var holdingUnlockProgressTitle: String {
        pick(en: "Keep holding ⌘ + ⌘ to unlock…", zh: "继续按住左右 ⌘ 键以解锁…")
    }

    public func remainingSecondsText(_ seconds: Double) -> String {
        let formatted = String(format: "%.1f", max(0.0, seconds))
        return pick(en: "\(formatted)s left", zh: "还需 \(formatted) 秒")
    }

    public func autoUnlockCountdownText(_ seconds: TimeInterval) -> String {
        let total = max(0, Int(ceil(seconds)))
        let mins = total / 60
        let secs = total % 60
        let clock = String(format: "%02d:%02d", mins, secs)
        return pick(en: "Auto-unlock in \(clock)", zh: "\(clock) 后自动解锁")
    }

    public var noOptionSelectedHint: String {
        pick(
            en: "Enable at least one option above to start cleanup.",
            zh: "请至少开启上方任意一项后再开始清理。"
        )
    }

    public var permissionBannerTitle: String {
        if #available(macOS 27.3, *) {
            return pick(en: "Input control permission required", zh: "需要锁定键鼠权限")
        }
        return pick(
            en: "Accessibility permission required",
            zh: "需要「辅助功能」权限"
        )
    }

    public var permissionBannerBody: String {
        if #available(macOS 27.3, *) {
            return pick(
                en: "Open System & App Protection Override and add CleanLock from Applications.",
                zh: "打开「系统与App保护覆盖」，从「应用程序」添加 CleanLock。"
            )
        }
        return pick(
            en: "Enable CleanLock in Privacy & Security → Accessibility.",
            zh: "请在「隐私与安全 → 辅助功能」中开启 CleanLock。"
        )
    }

    public var openSettingsButton: String {
        pick(en: "Open Settings", zh: "前往设置")
    }

    public var permissionDeniedAlertTitle: String {
        pick(en: "Cannot Lock Input Yet", zh: "暂无法锁定输入")
    }

    public var permissionDeniedAlertMessage: String {
        if #available(macOS 27.3, *) {
            return pick(
                en: "In Privacy & Security → System & App Protection Override, check that CleanLock can control the entire Mac and all apps. If you just granted access, quit and reopen CleanLock.",
                zh: "请在「隐私与安全 → 系统与App保护覆盖」中确认 CleanLock 可以「控制整台Mac和所有App」。如果刚完成授权，请退出并重新打开 CleanLock。"
            )
        }
        return pick(
            en: "Enable CleanLock in System Settings → Privacy & Security → Accessibility. If you just granted access, quit and reopen CleanLock.",
            zh: "请在「系统设置 → 隐私与安全 → 辅助功能」中开启 CleanLock。如果刚完成授权，请退出并重新打开 CleanLock。"
        )
    }

    public var displayAssertionFailedNotice: String {
        pick(
            en: "Could not pause automatic display sleep. Cleanup did not start. Please try again.",
            zh: "无法暂停自动息屏，清理模式未启动。请重试。"
        )
    }

    public var autoStoppedOnSleepNotice: String {
        pick(
            en: "Cleanup ended automatically when your Mac went to sleep or locked.",
            zh: "检测到 Mac 息屏或锁屏，已自动安全退出清理模式。"
        )
    }

    public var autoStoppedOnTimeoutNotice: String {
        pick(
            en: "Safety timer reached — input and display were unlocked automatically.",
            zh: "已到达安全自动解锁时长，所有键鼠与屏幕保护已自动解除。"
        )
    }

    public var autoStoppedOnEmergencyEscapeNotice: String {
        pick(
            en: "Unlocked via emergency 5× Esc shortcut.",
            zh: "已通过连续 5 次 Esc 应急快捷键安全解锁。"
        )
    }

    public var autoStoppedOnFailOpenNotice: String {
        pick(
            en: "Safety fail-open triggered to prevent input lockup.",
            zh: "安全看门狗已自动熔断并解除锁定，防止系统输入卡死。"
        )
    }

    public var menuOpenWindow: String {
        pick(en: "Show CleanLock", zh: "显示主窗口")
    }

    public var menuStartCleanup: String {
        pick(en: "Start Cleanup", zh: "开始清理")
    }

    public var menuStopCleanup: String {
        pick(en: "Stop Cleanup", zh: "结束清理")
    }

    public var menuLanguage: String {
        pick(en: "Language / 语言", zh: "语言 / Language")
    }

    public var menuQuit: String {
        pick(en: "Quit CleanLock", zh: "退出 CleanLock")
    }

    public var dimOnlyEscHint: String {
        pick(
            en: "Hold left & right ⌘ for 3s, press Esc 5×, or click Unlock.",
            zh: "按住左右 ⌘ 键 3 秒、连按 5 次 Esc，或点击解锁按钮即可退出。"
        )
    }

    /// 顶部气泡轮播文案（还原参考软件轻松有趣的风格）
    public var mascotTips: [String] {
        switch language {
        case .english:
            return [
                "Lost anything lately? You might find it under those keys!",
                "Ready to wipe? Lock your keys and clean without a single typo!",
                "Dim the screen to spot every fingerprint and speck of dust.",
                "Hold both Command keys for 3s—or tap Esc 5× anytime as backup!"
            ]
        case .simplifiedChinese:
            return [
                "最近丢过什么东西吗？说不定就藏在键帽底下！",
                "准备擦拭电脑啦？锁定键鼠，放心擦拭不怕误触！",
                "开启调暗屏幕，指纹和灰尘瞬间一目了然。",
                "擦完按住左右 Command 键 3 秒解锁，或连按 5 次 Esc 应急退出！"
            ]
        }
    }
}

/// 语言偏好持久化
public final class LanguagePreferenceStore {
    private let key = "cleanlock.app.language"
    private let defaults: UserDefaults

    public init(defaults: UserDefaults = .standard) {
        self.defaults = defaults
    }

    public func load() -> AppLanguage {
        guard let raw = defaults.string(forKey: key),
              let value = AppLanguage(rawValue: raw) else {
            return .system
        }
        return value
    }

    public func save(_ language: AppLanguage) {
        defaults.set(language.rawValue, forKey: key)
    }
}
