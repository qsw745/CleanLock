import Foundation
import AppKit
import Combine
import CleanLockCore

/// CleanLock 应用核心协调器
///
/// 统一管理清理状态机、全局事件拦截器、全屏调暗遮罩、解锁手势轮询与系统休眠/锁屏监听，
/// 确保所有资源严格绑定在清理生命周期内，离开清理态或系统息屏后 100% 彻底释放。
@MainActor
public final class CleanupCoordinator: ObservableObject {
    @Published public var options: CleanupOptions {
        didSet {
            optionsStore.save(options)
        }
    }

    @Published public var languagePreference: AppLanguage {
        didSet {
            languageStore.save(languagePreference)
        }
    }

    @Published public private(set) var isCleaning = false
    @Published public private(set) var activeOptions: CleanupOptions?
    @Published public private(set) var isAccessibilityTrusted = false
    @Published public private(set) var isHoldingUnlockGesture = false
    @Published public private(set) var unlockProgress: Double = 0
    @Published public private(set) var unlockRemainingSeconds: Double = 3.0
    @Published public var showPermissionAlert = false
    @Published public var statusNotice: String?

    private var stateMachine = CleanupStateMachine()
    private var unlockTracker = UnlockGestureTracker(requiredDuration: 3.0)

    private let optionsStore: CleanupOptionsStore
    private let languageStore: LanguagePreferenceStore
    private let inputBlocker = InputBlocker()
    private let displayDimmer = DisplayDimmer()
    private let unlockHUD = UnlockHUDController()

    private var unlockPollTimer: Timer?
    private var permissionPollTimer: Timer?
    private var workspaceObservers: [NSObjectProtocol] = []
    private var distributedObservers: [NSObjectProtocol] = []
    private var appObservers: [NSObjectProtocol] = []

    public var resolvedLanguage: ResolvedLanguage {
        languagePreference.resolved()
    }

    public var l10n: L10n {
        L10n(language: resolvedLanguage)
    }

    public init(
        optionsStore: CleanupOptionsStore = CleanupOptionsStore(),
        languageStore: LanguagePreferenceStore = LanguagePreferenceStore()
    ) {
        self.optionsStore = optionsStore
        self.languageStore = languageStore
        self.options = optionsStore.load()
        self.languagePreference = languageStore.load()
        self.isAccessibilityTrusted = AccessibilityChecker.isTrusted(prompt: false)

        configureCallbacks()
        registerSystemLifecycleObservers()
        startPermissionPolling()
    }

    deinit {
        unlockPollTimer?.invalidate()
        permissionPollTimer?.invalidate()
        for observer in workspaceObservers {
            NSWorkspace.shared.notificationCenter.removeObserver(observer)
        }
        for observer in distributedObservers {
            DistributedNotificationCenter.default().removeObserver(observer)
        }
        for observer in appObservers {
            NotificationCenter.default.removeObserver(observer)
        }
    }

    /// 刷新当前辅助功能权限状态
    public func refreshAccessibilityStatus() {
        isAccessibilityTrusted = AccessibilityChecker.isTrusted(prompt: false)
    }

    /// 打开系统设置并弹出系统辅助功能授权提示
    public func requestAccessibilityPermission() {
        _ = AccessibilityChecker.isTrusted(prompt: true)
        AccessibilityChecker.openAccessibilitySettings()
        refreshAccessibilityStatus()
    }

    /// 显式开始清理模式
    public func startCleanup() {
        guard !stateMachine.isCleaning, options.hasAnyOptionEnabled else {
            return
        }

        statusNotice = nil
        refreshAccessibilityStatus()

        // 锁定键盘或鼠标需要辅助功能权限，先校验再进入清理态，避免半锁死状态
        if options.requiresAccessibilityPermission && !isAccessibilityTrusted {
            _ = AccessibilityChecker.isTrusted(prompt: true)
            refreshAccessibilityStatus()
            if !isAccessibilityTrusted {
                showPermissionAlert = true
                return
            }
        }

        let selectedOptions = options

        // 仅在需要拦截键鼠输入时创建 CGEventTap；仅调暗屏幕时无需拦截输入，通过 HID 轮询 + 按钮解锁
        if selectedOptions.requiresAccessibilityPermission {
            let started = inputBlocker.start(
                lockKeyboard: selectedOptions.lockKeyboard,
                lockMouse: selectedOptions.lockMouse
            )
            guard started else {
                showPermissionAlert = true
                return
            }
        }

        guard stateMachine.start(with: selectedOptions) else {
            inputBlocker.stop()
            return
        }

        unlockTracker.reset()
        syncPublishedState()

        if selectedOptions.dimDisplays {
            displayDimmer.activate()
        }

        unlockHUD.show(coordinator: self)
        startUnlockPolling()
    }

    /// 立即结束清理模式，释放所有事件拦截器、调暗遮罩、HUD 与计时器
    public func stopCleanup(reason: CleanupStopReason) {
        let wasCleaning = stateMachine.stop(reason: reason)

        // 无论状态机原状态如何，防御性释放全部底层资源，彻底杜绝残留
        stopUnlockPolling()
        inputBlocker.stop()
        displayDimmer.deactivate()
        unlockHUD.hide()
        unlockTracker.reset()
        syncPublishedState()

        if wasCleaning && reason == .systemSleepOrLock {
            statusNotice = l10n.autoStoppedOnSleepNotice
        }

        if wasCleaning && reason != .appWillTerminate && reason != .systemSleepOrLock {
            NSApp.activate(ignoringOtherApps: true)
        }
    }

    private func configureCallbacks() {
        inputBlocker.onModifierStateChanged = { [weak self] leftDown, rightDown in
            Task { @MainActor in
                self?.evaluateUnlockGesture(overrideState: (leftDown, rightDown))
            }
        }
    }

    private func registerSystemLifecycleObservers() {
        let wsCenter = NSWorkspace.shared.notificationCenter

        // 1. 系统即将休眠、屏幕即将息屏、切换用户会话 -> 若正在清理则立刻安全退出
        let sleepNames: [NSNotification.Name] = [
            NSWorkspace.willSleepNotification,
            NSWorkspace.screensDidSleepNotification,
            NSWorkspace.sessionDidResignActiveNotification
        ]
        for name in sleepNames {
            let token = wsCenter.addObserver(forName: name, object: nil, queue: .main) { [weak self] _ in
                Task { @MainActor in
                    self?.handleSystemSleepOrLock()
                }
            }
            workspaceObservers.append(token)
        }

        // 2. 系统唤醒 / 屏幕点亮 -> 绝不自动重启清理，反而执行防御性清理确保无残留遮罩或 Tap
        let wakeNames: [NSNotification.Name] = [
            NSWorkspace.didWakeNotification,
            NSWorkspace.screensDidWakeNotification
        ]
        for name in wakeNames {
            let token = wsCenter.addObserver(forName: name, object: nil, queue: .main) { [weak self] _ in
                Task { @MainActor in
                    self?.handleSystemWake()
                }
            }
            workspaceObservers.append(token)
        }

        // 3. 锁屏通知（com.apple.screenIsLocked）
        let lockToken = DistributedNotificationCenter.default().addObserver(
            forName: NSNotification.Name("com.apple.screenIsLocked"),
            object: nil,
            queue: .main
        ) { [weak self] _ in
            Task { @MainActor in
                self?.handleSystemSleepOrLock()
            }
        }
        distributedObservers.append(lockToken)

        // 4. 应用激活时刷新权限状态；应用退出时彻底释放资源
        let activeToken = NotificationCenter.default.addObserver(
            forName: NSApplication.didBecomeActiveNotification,
            object: nil,
            queue: .main
        ) { [weak self] _ in
            Task { @MainActor in
                self?.refreshAccessibilityStatus()
            }
        }
        appObservers.append(activeToken)

        let terminateToken = NotificationCenter.default.addObserver(
            forName: NSApplication.willTerminateNotification,
            object: nil,
            queue: .main
        ) { [weak self] _ in
            Task { @MainActor in
                self?.stopCleanup(reason: .appWillTerminate)
            }
        }
        appObservers.append(terminateToken)
    }

    private func handleSystemSleepOrLock() {
        if stateMachine.isCleaning {
            stopCleanup(reason: .systemSleepOrLock)
        } else {
            // 即使原本处于空闲态，也保证底层零残留
            inputBlocker.stop()
            displayDimmer.deactivate()
            unlockHUD.hide()
        }
    }

    private func handleSystemWake() {
        stateMachine.handleSystemWakeOrReopen()
        if !stateMachine.isCleaning {
            inputBlocker.stop()
            displayDimmer.deactivate()
            unlockHUD.hide()
        }
        refreshAccessibilityStatus()
    }

    private func startUnlockPolling() {
        stopUnlockPolling()
        let timer = Timer(timeInterval: 0.05, repeats: true) { [weak self] _ in
            Task { @MainActor in
                self?.evaluateUnlockGesture(overrideState: nil)
            }
        }
        RunLoop.main.add(timer, forMode: .common)
        unlockPollTimer = timer
    }

    private func stopUnlockPolling() {
        unlockPollTimer?.invalidate()
        unlockPollTimer = nil
    }

    private func startPermissionPolling() {
        permissionPollTimer?.invalidate()
        let timer = Timer(timeInterval: 1.5, repeats: true) { [weak self] _ in
            Task { @MainActor in
                guard let self, !self.isAccessibilityTrusted else { return }
                self.refreshAccessibilityStatus()
            }
        }
        RunLoop.main.add(timer, forMode: .common)
        permissionPollTimer = timer
    }

    private func evaluateUnlockGesture(overrideState: (Bool, Bool)?) {
        guard stateMachine.isCleaning else { return }

        let polled = inputBlocker.currentCommandKeysState()
        let leftPressed: Bool
        let rightPressed: Bool
        if let overrideState {
            leftPressed = overrideState.0 || polled.left
            rightPressed = overrideState.1 || polled.right
        } else {
            leftPressed = polled.left
            rightPressed = polled.right
        }

        let now = ProcessInfo.processInfo.systemUptime
        let shouldUnlock = unlockTracker.update(
            leftPressed: leftPressed,
            rightPressed: rightPressed,
            at: now
        )

        isHoldingUnlockGesture = unlockTracker.isHoldingBoth
        unlockProgress = unlockTracker.progress
        unlockRemainingSeconds = unlockTracker.remainingSeconds

        if shouldUnlock {
            stopCleanup(reason: .unlockGesture)
        }
    }

    private func syncPublishedState() {
        isCleaning = stateMachine.isCleaning
        activeOptions = stateMachine.activeOptions
        isHoldingUnlockGesture = unlockTracker.isHoldingBoth
        unlockProgress = unlockTracker.progress
        unlockRemainingSeconds = unlockTracker.remainingSeconds
    }
}
