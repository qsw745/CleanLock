import Foundation
import AppKit
import Combine
import CleanLockCore
import os

/// CleanLock 应用核心协调器
///
/// 统一管理清理状态机、全局事件拦截器、全屏调暗遮罩、实时左右 Command 键位视觉反馈、
/// 多层防锁死应急通道与系统休眠/锁屏守卫。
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

    /// 实时左/右 Command 物理按键状态（空闲预览和清理态都会实时更新，驱动界面键帽按下动画）
    @Published public private(set) var isLeftCommandPressed = false
    @Published public private(set) var isRightCommandPressed = false
    @Published public private(set) var isHoldingUnlockGesture = false
    @Published public private(set) var unlockProgress: Double = 0
    @Published public private(set) var unlockRemainingSeconds: Double = 3.0

    /// 空闲界面交互试用进度（用户点击开始前可以先实操体验 3 秒双 ⌘ 解锁）
    @Published public private(set) var isPracticeHolding = false
    @Published public private(set) var practiceProgress: Double = 0
    @Published public private(set) var practiceRemainingSeconds: Double = 3.0
    @Published public private(set) var hasCompletedPractice = false

    @Published public private(set) var emergencyEscapeTapCount: Int = 0
    @Published public private(set) var autoUnlockRemainingSeconds: TimeInterval?
    @Published public var showPermissionAlert = false
    @Published public var statusNotice: String?

    private var stateMachine = CleanupStateMachine()
    private var unlockTracker = UnlockGestureTracker(requiredDuration: 3.0)
    private var practiceTracker = UnlockGestureTracker(requiredDuration: 3.0)
    private var emergencyEscapeTracker = EmergencyEscapeTracker(requiredTapCount: 5, timeWindow: 2.5)
    private var cleanupStartedUptime: TimeInterval?
    private var displayAssertion: CleanupDisplayAssertion?
    private let logger = Logger(subsystem: "io.github.qsw745.CleanLock", category: "Cleanup")
    private var lastPolledEscapePressed = false

    private let optionsStore: CleanupOptionsStore
    private let languageStore: LanguagePreferenceStore
    private let inputBlocker = InputBlocker()
    private let displayDimmer = DisplayDimmer()
    private let unlockHUD = UnlockHUDController()

    private var unlockPollTimer: Timer?
    private var previewPollTimer: Timer?
    private var permissionPollTimer: Timer?
    private var localFlagsMonitor: Any?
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
        logger.notice("CleanLock ready, inputControl=\(self.isAccessibilityTrusted, privacy: .public)")

        configureCallbacks()
        registerSystemLifecycleObservers()
        startPermissionPollingIfNeeded()
        startIdlePreviewMonitoring()
    }

    deinit {
        unlockPollTimer?.invalidate()
        previewPollTimer?.invalidate()
        permissionPollTimer?.invalidate()
        if let localFlagsMonitor {
            NSEvent.removeMonitor(localFlagsMonitor)
        }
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
        // 获取失败时不锁输入。后续启动失败时，局部对象析构自动释放请求。
        guard let assertion = CleanupDisplayAssertion() else {
            statusNotice = l10n.displayAssertionFailedNotice
            return
        }

        // 仅在需要拦截键鼠输入时创建 CGEventTap；仅调暗屏幕时无需拦截输入，通过 HID 轮询 + 按钮解锁
        if selectedOptions.requiresAccessibilityPermission {
            let started = inputBlocker.start(
                lockKeyboard: selectedOptions.lockKeyboard,
                lockMouse: selectedOptions.lockMouse
            ) { [weak self, weak assertion] in
                // 主线程卡住时也必须立即恢复自动息屏与背光。
                guard let assertion else { return }
                assertion.end()
                DisplayDimmer.emergencyRestoreHardwareBrightness()
                Task { @MainActor in
                    guard let self, self.displayAssertion === assertion else { return }
                    self.stopCleanup(reason: .watchdogFailOpen)
                }
            }
            guard started else {
                logger.error("Cleanup start failed: event tap unavailable")
                showPermissionAlert = true
                return
            }
        }

        guard stateMachine.start(with: selectedOptions) else {
            inputBlocker.stop()
            return
        }

        displayAssertion = assertion
        stopIdlePreviewMonitoring()
        unlockTracker.reset()
        practiceTracker.reset()
        emergencyEscapeTracker.reset()
        lastPolledEscapePressed = false
        cleanupStartedUptime = ProcessInfo.processInfo.systemUptime
        logger.notice("Cleanup started, autoUnlockMinutes=\(selectedOptions.autoUnlockMinutes, privacy: .public)")
        inputBlocker.recordMainThreadHeartbeat()
        syncPublishedState()

        if selectedOptions.dimDisplays {
            displayDimmer.activate(allowPointerInteraction: !selectedOptions.lockMouse)
        }

        unlockHUD.show(coordinator: self)
        startUnlockPolling()
    }

    /// 立即结束清理模式，无条件释放所有事件拦截器、调暗遮罩、HUD 与计时器
    public func stopCleanup(reason: CleanupStopReason, systemEvent: Notification.Name? = nil) {
        let wasCleaning = stateMachine.stop(reason: reason)
        if wasCleaning {
            let elapsed = cleanupStartedUptime.map { Int(ProcessInfo.processInfo.systemUptime - $0) } ?? 0
            let event = systemEvent?.rawValue ?? "-"
            logger.notice("Cleanup stopped, reason=\(String(describing: reason), privacy: .public) event=\(event, privacy: .public) elapsedSeconds=\(elapsed, privacy: .public)")
        }

        // 无论状态机原状态如何，无条件释放全部底层资源，彻底杜绝残留锁死
        forceReleaseAllResources()

        if wasCleaning {
            switch reason {
            case .systemSleepOrLock:
                statusNotice = l10n.autoStoppedOnSleepNotice
            case .safetyTimeout:
                statusNotice = l10n.autoStoppedOnTimeoutNotice
            case .emergencyEscape:
                statusNotice = l10n.autoStoppedOnEmergencyEscapeNotice
            case .watchdogFailOpen:
                statusNotice = l10n.autoStoppedOnFailOpenNotice
            case .unlockGesture, .manualButton, .windowClosed, .permissionOrTapFailure, .appWillTerminate:
                break
            }

            if reason != .appWillTerminate && reason != .systemSleepOrLock && reason != .windowClosed {
                NSApp.activate(ignoringOtherApps: true)
            }
        }

        if reason != .appWillTerminate && NSApp.isActive {
            startIdlePreviewMonitoring()
        }
    }

    private func forceReleaseAllResources() {
        stopUnlockPolling()
        inputBlocker.stop()
        displayAssertion?.end()
        displayAssertion = nil
        displayDimmer.deactivate()
        unlockHUD.hide()
        unlockTracker.reset()
        practiceTracker.reset()
        emergencyEscapeTracker.reset()
        lastPolledEscapePressed = false
        cleanupStartedUptime = nil
        syncPublishedState()
    }

    private func configureCallbacks() {
        inputBlocker.onModifierStateChanged = { [weak self] leftDown, rightDown in
            Task { @MainActor in
                self?.evaluateUnlockGesture(overrideState: (leftDown, rightDown))
            }
        }

        inputBlocker.onKeyDownForEmergencyEscape = { [weak self] isEscapeKey in
            Task { @MainActor in
                self?.handleEmergencyKeyDown(isEscapeKey: isEscapeKey)
            }
        }
    }

    private func registerSystemLifecycleObservers() {
        let wsCenter = NSWorkspace.shared.notificationCenter

        // 1. 休眠、息屏、切换会话、关机 -> 若正在清理立刻安全退出，绝不滞留拦截器或遮罩
        let sleepNames: [NSNotification.Name] = [
            NSWorkspace.willSleepNotification,
            NSWorkspace.screensDidSleepNotification,
            NSWorkspace.sessionDidResignActiveNotification,
            NSWorkspace.willPowerOffNotification
        ]
        for name in sleepNames {
            let token = wsCenter.addObserver(forName: name, object: nil, queue: .main) { [weak self] _ in
                Task { @MainActor in
                    self?.handleSystemSleepOrLock(name)
                }
            }
            workspaceObservers.append(token)
        }

        // 2. 唤醒 / 屏幕点亮 -> 绝不自动重启清理，并执行防御性释放确保零残留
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

        // 3. 锁屏、屏保启动 -> 立即退出清理；解锁屏幕 -> 防御性检查零残留
        let lockNames = ["com.apple.screenIsLocked", "com.apple.screensaver.didstart"]
        for rawName in lockNames {
            let token = DistributedNotificationCenter.default().addObserver(
                forName: NSNotification.Name(rawName),
                object: nil,
                queue: .main
            ) { [weak self] _ in
                Task { @MainActor in
                    self?.handleSystemSleepOrLock(Notification.Name(rawName))
                }
            }
            distributedObservers.append(token)
        }

        let unlockToken = DistributedNotificationCenter.default().addObserver(
            forName: NSNotification.Name("com.apple.screenIsUnlocked"),
            object: nil,
            queue: .main
        ) { [weak self] _ in
            Task { @MainActor in
                self?.handleSystemWake()
            }
        }
        distributedObservers.append(unlockToken)

        // 4. 应用激活/失活时按需启停空闲键帽预览与权限轮询（后台 0 CPU 占用）；应用退出无条件释放全部锁
        let activeToken = NotificationCenter.default.addObserver(
            forName: NSApplication.didBecomeActiveNotification,
            object: nil,
            queue: .main
        ) { [weak self] _ in
            Task { @MainActor in
                guard let self else { return }
                self.refreshAccessibilityStatus()
                self.startPermissionPollingIfNeeded()
                if !self.stateMachine.isCleaning {
                    self.startIdlePreviewMonitoring()
                }
            }
        }
        appObservers.append(activeToken)

        let resignToken = NotificationCenter.default.addObserver(
            forName: NSApplication.didResignActiveNotification,
            object: nil,
            queue: .main
        ) { [weak self] _ in
            Task { @MainActor in
                guard let self, !self.stateMachine.isCleaning else { return }
                self.stopIdlePreviewMonitoring()
                self.stopPermissionPolling()
            }
        }
        appObservers.append(resignToken)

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

    private func handleSystemSleepOrLock(_ event: Notification.Name) {
        if stateMachine.isCleaning {
            stopCleanup(reason: .systemSleepOrLock, systemEvent: event)
        } else {
            forceReleaseAllResources()
        }
    }

    private func handleSystemWake() {
        stateMachine.handleSystemWakeOrReopen()
        if !stateMachine.isCleaning {
            forceReleaseAllResources()
        }
        refreshAccessibilityStatus()
    }

    /// 仅在前台非清理态下通过事件驱动监听左右 Command 键（空闲 0% CPU 占用；仅在按键按住时短暂启动进度定时器）
    private func startIdlePreviewMonitoring() {
        guard !stateMachine.isCleaning else { return }
        stopIdlePreviewMonitoring()

        localFlagsMonitor = NSEvent.addLocalMonitorForEvents(matching: .flagsChanged) { [weak self] event in
            Task { @MainActor in
                self?.pollIdleCommandPreview(localEvent: event)
            }
            return event
        }
    }

    private func stopIdlePreviewMonitoring() {
        previewPollTimer?.invalidate()
        previewPollTimer = nil
        if let localFlagsMonitor {
            NSEvent.removeMonitor(localFlagsMonitor)
            self.localFlagsMonitor = nil
        }
        if !stateMachine.isCleaning {
            practiceTracker.reset()
            isLeftCommandPressed = false
            isRightCommandPressed = false
            isPracticeHolding = false
            practiceProgress = 0
            practiceRemainingSeconds = 3.0
        }
    }

    private func ensurePreviewTimerRunning() {
        guard previewPollTimer == nil, !stateMachine.isCleaning else { return }
        let timer = Timer(timeInterval: 0.05, repeats: true) { [weak self] _ in
            Task { @MainActor in
                self?.pollIdleCommandPreview(localEvent: nil)
            }
        }
        timer.tolerance = 0.015
        RunLoop.main.add(timer, forMode: .common)
        previewPollTimer = timer
    }

    private func pollIdleCommandPreview(localEvent: NSEvent?) {
        guard !stateMachine.isCleaning, NSApp.isActive else { return }

        var leftDown = CGEventSource.keyState(.hidSystemState, key: InputBlocker.leftCommandKeyCode)
            || CGEventSource.keyState(.combinedSessionState, key: InputBlocker.leftCommandKeyCode)
        var rightDown = CGEventSource.keyState(.hidSystemState, key: InputBlocker.rightCommandKeyCode)
            || CGEventSource.keyState(.combinedSessionState, key: InputBlocker.rightCommandKeyCode)

        if let localEvent {
            let raw = localEvent.modifierFlags.rawValue
            let hasCmd = localEvent.modifierFlags.contains(.command)
            if hasCmd {
                if (raw & 0x0000_0008) != 0 { leftDown = true }
                if (raw & 0x0000_0010) != 0 { rightDown = true }
            }
        }

        isLeftCommandPressed = leftDown
        isRightCommandPressed = rightDown

        if leftDown || rightDown {
            ensurePreviewTimerRunning()
        } else {
            previewPollTimer?.invalidate()
            previewPollTimer = nil
        }

        let now = ProcessInfo.processInfo.systemUptime
        let completed = practiceTracker.update(leftPressed: leftDown, rightPressed: rightDown, at: now)
        isPracticeHolding = practiceTracker.isHoldingBoth
        practiceProgress = practiceTracker.progress
        practiceRemainingSeconds = practiceTracker.remainingSeconds

        if completed && !hasCompletedPractice {
            hasCompletedPractice = true
            NSHapticFeedbackManager.defaultPerformer.perform(.levelChange, performanceTime: .now)
        }
    }

    private func startUnlockPolling() {
        stopUnlockPolling()
        let timer = Timer(timeInterval: 0.05, repeats: true) { [weak self] _ in
            Task { @MainActor in
                self?.pollActiveCleanupState()
            }
        }
        RunLoop.main.add(timer, forMode: .common)
        unlockPollTimer = timer
    }

    private func stopUnlockPolling() {
        unlockPollTimer?.invalidate()
        unlockPollTimer = nil
    }

    private func startPermissionPollingIfNeeded() {
        guard !isAccessibilityTrusted else {
            stopPermissionPolling()
            return
        }
        guard permissionPollTimer == nil else { return }
        let timer = Timer(timeInterval: 1.5, repeats: true) { [weak self] _ in
            Task { @MainActor in
                guard let self else { return }
                self.refreshAccessibilityStatus()
                if self.isAccessibilityTrusted {
                    self.stopPermissionPolling()
                }
            }
        }
        timer.tolerance = 0.3
        RunLoop.main.add(timer, forMode: .common)
        permissionPollTimer = timer
    }

    private func stopPermissionPolling() {
        permissionPollTimer?.invalidate()
        permissionPollTimer = nil
    }

    private func pollActiveCleanupState() {
        guard stateMachine.isCleaning else { return }
        let now = ProcessInfo.processInfo.systemUptime

        // 1. 向后台看门狗上报主线程心跳
        inputBlocker.recordMainThreadHeartbeat(at: now)

        // 2. 检查安全自动解锁超时（Dead-Man's Switch）
        if let startedAt = cleanupStartedUptime,
           let maxDuration = stateMachine.activeOptions?.autoUnlockSeconds {
            let remaining = maxDuration - (now - startedAt)
            autoUnlockRemainingSeconds = max(0, remaining)
            if remaining <= 0 {
                stopCleanup(reason: .safetyTimeout)
                return
            }
        } else {
            autoUnlockRemainingSeconds = nil
        }

        // 3. 若未开启 CGEventTap（如仅开启调暗屏幕），通过底层 HID 上升沿同样支持 5× Esc 应急解锁
        if stateMachine.activeOptions?.requiresAccessibilityPermission == false {
            let escPressed = InputBlocker.isEscapeKeyPhysicallyPressed()
            if escPressed && !lastPolledEscapePressed {
                handleEmergencyKeyDown(isEscapeKey: true)
            }
            lastPolledEscapePressed = escPressed
        }

        // 4. 清理过期的 Esc 连击计数
        emergencyEscapeTracker.pruneExpired(at: now)
        emergencyEscapeTapCount = emergencyEscapeTracker.currentTapCount

        // 5. 评估左右 Command 3 秒解锁手势
        evaluateUnlockGesture(overrideState: nil)
    }

    private func updateDimmerInteractionState() {
        guard stateMachine.isCleaning, stateMachine.activeOptions?.dimDisplays == true else {
            return
        }
        let interacting = isLeftCommandPressed
            || isRightCommandPressed
            || isHoldingUnlockGesture
            || emergencyEscapeTapCount >= 1
        displayDimmer.setUnlockInteractionActive(interacting)
    }

    private func handleEmergencyKeyDown(isEscapeKey: Bool) {
        guard stateMachine.isCleaning else { return }
        let now = ProcessInfo.processInfo.systemUptime
        let triggered = emergencyEscapeTracker.recordKeyDown(isEscapeKey: isEscapeKey, at: now)
        emergencyEscapeTapCount = emergencyEscapeTracker.currentTapCount

        if triggered {
            stopCleanup(reason: .emergencyEscape)
        } else {
            updateDimmerInteractionState()
        }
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

        isLeftCommandPressed = leftPressed
        isRightCommandPressed = rightPressed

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
            NSHapticFeedbackManager.defaultPerformer.perform(.levelChange, performanceTime: .now)
            stopCleanup(reason: .unlockGesture)
        } else {
            updateDimmerInteractionState()
        }
    }

    private func syncPublishedState() {
        isCleaning = stateMachine.isCleaning
        activeOptions = stateMachine.activeOptions
        isLeftCommandPressed = unlockTracker.isLeftCommandPressed
        isRightCommandPressed = unlockTracker.isRightCommandPressed
        isHoldingUnlockGesture = unlockTracker.isHoldingBoth
        unlockProgress = unlockTracker.progress
        unlockRemainingSeconds = unlockTracker.remainingSeconds
        isPracticeHolding = practiceTracker.isHoldingBoth
        practiceProgress = practiceTracker.progress
        practiceRemainingSeconds = practiceTracker.remainingSeconds
        emergencyEscapeTapCount = emergencyEscapeTracker.currentTapCount
        if !stateMachine.isCleaning {
            autoUnlockRemainingSeconds = nil
        } else if let maxDuration = stateMachine.activeOptions?.autoUnlockSeconds {
            autoUnlockRemainingSeconds = maxDuration
        }
    }
}
