import Foundation
import CoreGraphics
import AppKit

/// 全局键鼠事件拦截器（基于 macOS CGEventTap，内置多层防锁死保险丝）
///
/// 防锁死安全机制：
/// 1. 独立后台看门狗（Watchdog）：在独立并发队列每秒检查主线程心跳，若主线程卡顿超过 3.5 秒，
///    直接从后台线程安全停用并销毁 CGEventTap，确保键盘鼠标绝不会因界面卡死而永久失灵；
/// 2. Tap 超时熔断器（Circuit Breaker）：若 3 秒内发生 ≥ 5 次 `tapDisabledByTimeout`，
///    立即触发 Fail-Open 放行并退出清理，绝不与系统死磕；
/// 3. 双重左右 Command 识别 + Esc 应急连按上报：同时结合设备级修饰掩码、键码与底层 HID 状态。
public final class InputBlocker: @unchecked Sendable {
    /// macOS 设备级左 Command 掩码 (NX_DEVICELCMDKEYMASK)
    private static let leftCommandMask: UInt64 = 0x0000_0008
    /// macOS 设备级右 Command 掩码 (NX_DEVICERCMDKEYMASK)
    private static let rightCommandMask: UInt64 = 0x0000_0010
    /// 物理左 Command 键码 (kVK_Command)
    public static let leftCommandKeyCode: CGKeyCode = 55
    /// 物理右 Command 键码 (kVK_RightCommand)
    public static let rightCommandKeyCode: CGKeyCode = 54
    /// 物理 Esc 键码 (kVK_Escape)
    public static let escapeKeyCode: CGKeyCode = 53

    /// 看门狗判定主线程假死的超时阈值（秒）
    private static let watchdogTimeoutSeconds: TimeInterval = 3.5
    /// Tap 超时熔断阈值：3 秒内达到 5 次则强制放行
    private static let tapTimeoutWindowSeconds: TimeInterval = 3.0
    private static let tapTimeoutMaxBurst: Int = 5

    private let lock = NSLock()
    private let watchdogQueue = DispatchQueue(label: "io.github.qsw745.CleanLock.watchdog", qos: .userInteractive)

    private var isActive = false
    private var lockKeyboard = false
    private var lockMouse = false
    private var tapLeftCommandPressed = false
    private var tapRightCommandPressed = false
    private var lastMainHeartbeatUptime: TimeInterval = 0
    private var recentTapTimeoutTimestamps: [TimeInterval] = []

    private var eventTap: CFMachPort?
    private var runLoopSource: CFRunLoopSource?
    private var retainedSelf: Unmanaged<InputBlocker>?
    private var watchdogTimer: DispatchSourceTimer?

    public var onModifierStateChanged: ((_ leftPressed: Bool, _ rightPressed: Bool) -> Void)?
    public var onKeyDownForEmergencyEscape: ((_ isEscapeKey: Bool) -> Void)?
    public var onFailOpenTriggered: (() -> Void)?

    public init() {}

    deinit {
        stop()
    }

    /// 由主线程定期调用，向后台看门狗上报健康心跳
    public func recordMainThreadHeartbeat(at uptime: TimeInterval = ProcessInfo.processInfo.systemUptime) {
        lock.lock()
        lastMainHeartbeatUptime = uptime
        lock.unlock()
    }

    /// 启动全局事件拦截与后台看门狗
    /// - Returns: 若成功创建并挂载 CGEventTap 返回 `true`；若缺少辅助功能权限或系统拒绝则返回 `false`
    @discardableResult
    public func start(lockKeyboard: Bool, lockMouse: Bool) -> Bool {
        stop()

        let mask = Self.buildEventMask(lockKeyboard: lockKeyboard, lockMouse: lockMouse)
        let unmanagedSelf = Unmanaged.passRetained(self)

        guard let tap = CGEvent.tapCreate(
            tap: .cgSessionEventTap,
            place: .headInsertEventTap,
            options: .defaultTap,
            eventsOfInterest: mask,
            callback: Self.eventTapCallback,
            userInfo: unmanagedSelf.toOpaque()
        ) else {
            unmanagedSelf.release()
            return false
        }

        let source = CFMachPortCreateRunLoopSource(kCFAllocatorDefault, tap, 0)
        guard let source else {
            CFMachPortInvalidate(tap)
            unmanagedSelf.release()
            return false
        }

        let now = ProcessInfo.processInfo.systemUptime
        lock.lock()
        self.isActive = true
        self.lockKeyboard = lockKeyboard
        self.lockMouse = lockMouse
        self.tapLeftCommandPressed = false
        self.tapRightCommandPressed = false
        self.lastMainHeartbeatUptime = now
        self.recentTapTimeoutTimestamps.removeAll()
        self.eventTap = tap
        self.runLoopSource = source
        self.retainedSelf = unmanagedSelf
        lock.unlock()

        CFRunLoopAddSource(CFRunLoopGetMain(), source, .commonModes)
        CGEvent.tapEnable(tap: tap, enable: true)
        startWatchdog()
        return true
    }

    /// 彻底停止并释放全局事件拦截器与后台看门狗（线程安全，可从后台看门狗直接调用）
    public func stop() {
        lock.lock()
        let wasActive = isActive
        isActive = false
        lockKeyboard = false
        lockMouse = false
        tapLeftCommandPressed = false
        tapRightCommandPressed = false
        recentTapTimeoutTimestamps.removeAll()

        let tap = eventTap
        let source = runLoopSource
        let retained = retainedSelf
        let timer = watchdogTimer
        eventTap = nil
        runLoopSource = nil
        retainedSelf = nil
        watchdogTimer = nil
        lock.unlock()

        timer?.cancel()

        if let tap {
            CGEvent.tapEnable(tap: tap, enable: false)
            if let source {
                CFRunLoopRemoveSource(CFRunLoopGetMain(), source, .commonModes)
            }
            CFMachPortInvalidate(tap)
        }

        if wasActive || retained != nil {
            retained?.release()
        }
    }

    /// 查询当前左右 Command 键的综合状态（结合底层 HID 硬件状态与事件拦截器修饰键位）
    public func currentCommandKeysState() -> (left: Bool, right: Bool) {
        let hidLeft = CGEventSource.keyState(.hidSystemState, key: Self.leftCommandKeyCode)
        let hidRight = CGEventSource.keyState(.hidSystemState, key: Self.rightCommandKeyCode)
        let combinedLeft = CGEventSource.keyState(.combinedSessionState, key: Self.leftCommandKeyCode)
        let combinedRight = CGEventSource.keyState(.combinedSessionState, key: Self.rightCommandKeyCode)

        lock.lock()
        let tapActive = isActive
        let tapLeft = tapLeftCommandPressed
        let tapRight = tapRightCommandPressed
        lock.unlock()

        if tapActive {
            return (
                left: hidLeft || combinedLeft || tapLeft,
                right: hidRight || combinedRight || tapRight
            )
        }
        return (left: hidLeft || combinedLeft, right: hidRight || combinedRight)
    }

    /// 查询底层 Esc 键是否处于按下状态（用于未启用 CGEventTap 的纯调暗模式）
    public static func isEscapeKeyPhysicallyPressed() -> Bool {
        CGEventSource.keyState(.hidSystemState, key: escapeKeyCode)
            || CGEventSource.keyState(.combinedSessionState, key: escapeKeyCode)
    }

    private func startWatchdog() {
        let timer = DispatchSource.makeTimerSource(queue: watchdogQueue)
        timer.schedule(deadline: .now() + 1.0, repeating: 1.0)
        timer.setEventHandler { [weak self] in
            guard let self else { return }
            let now = ProcessInfo.processInfo.systemUptime

            self.lock.lock()
            let active = self.isActive
            let elapsed = now - self.lastMainHeartbeatUptime
            let failOpen = self.onFailOpenTriggered
            self.lock.unlock()

            guard active, elapsed > Self.watchdogTimeoutSeconds else {
                return
            }

            // 主线程失去响应：立即从后台线程直接释放事件拦截器，绝不让用户锁死
            self.stop()
            if let failOpen {
                DispatchQueue.main.async {
                    failOpen()
                }
            }
        }

        lock.lock()
        if isActive {
            watchdogTimer = timer
            lock.unlock()
            timer.resume()
        } else {
            lock.unlock()
            timer.cancel()
        }
    }

    private static func buildEventMask(lockKeyboard: Bool, lockMouse: Bool) -> CGEventMask {
        var mask: CGEventMask = 0
        // 始终监听 flagsChanged 与 keyDown（若未锁键盘会直接透传），以捕捉双 Command 与 5× Esc 紧急解锁
        mask |= (1 << CGEventType.flagsChanged.rawValue)
        mask |= (1 << CGEventType.keyDown.rawValue)

        if lockKeyboard {
            mask |= (1 << CGEventType.keyUp.rawValue)
            // NX_SYSDEFINED (14)：拦截音量、亮度、媒体播放等系统功能键
            mask |= (1 << 14)
        }

        if lockMouse {
            let mouseTypes: [CGEventType] = [
                .leftMouseDown, .leftMouseUp,
                .rightMouseDown, .rightMouseUp,
                .otherMouseDown, .otherMouseUp,
                .mouseMoved,
                .leftMouseDragged, .rightMouseDragged, .otherMouseDragged,
                .scrollWheel
            ]
            for type in mouseTypes {
                mask |= (1 << type.rawValue)
            }
            // 触控板手势事件（Rotate=18, Gesture=29, Magnify=30, Swipe=31, SmartMagnify=32）
            for raw: UInt32 in [18, 29, 30, 31, 32] {
                mask |= (1 << raw)
            }
        }

        return mask
    }

    private static let eventTapCallback: CGEventTapCallBack = { _, type, event, userInfo in
        guard let userInfo else {
            return Unmanaged.passUnretained(event)
        }
        let blocker = Unmanaged<InputBlocker>.fromOpaque(userInfo).takeUnretainedValue()
        return blocker.handleEvent(type: type, event: event)
    }

    private func handleEvent(type: CGEventType, event: CGEvent) -> Unmanaged<CGEvent>? {
        lock.lock()
        let active = isActive
        let shouldLockKeyboard = lockKeyboard
        let shouldLockMouse = lockMouse
        let tap = eventTap
        lock.unlock()

        // 若已处于非清理态，绝不拦截任何事件，也绝不重新启用 Tap
        guard active else {
            return Unmanaged.passUnretained(event)
        }

        // 系统因超时或输入异常禁用 Tap：加入熔断计数，连续异常则直接 Fail-Open 解除锁定
        if type == .tapDisabledByTimeout || type == .tapDisabledByUserInput {
            let now = ProcessInfo.processInfo.systemUptime
            lock.lock()
            recentTapTimeoutTimestamps = recentTapTimeoutTimestamps.filter {
                now - $0 <= Self.tapTimeoutWindowSeconds
            }
            recentTapTimeoutTimestamps.append(now)
            let burstCount = recentTapTimeoutTimestamps.count
            let failOpen = onFailOpenTriggered
            lock.unlock()

            if burstCount >= Self.tapTimeoutMaxBurst {
                stop()
                if let failOpen {
                    DispatchQueue.main.async {
                        failOpen()
                    }
                }
                return Unmanaged.passUnretained(event)
            }

            if let tap {
                CGEvent.tapEnable(tap: tap, enable: true)
            }
            return Unmanaged.passUnretained(event)
        }

        if type == .flagsChanged {
            let rawFlags = event.flags.rawValue
            let hasAnyCommand = event.flags.contains(.maskCommand)
            var leftDown = hasAnyCommand && ((rawFlags & Self.leftCommandMask) != 0)
            var rightDown = hasAnyCommand && ((rawFlags & Self.rightCommandMask) != 0)

            // 兼容部分未设置设备级左右掩码的第三方外接键盘：按物理键码兜底判断
            if hasAnyCommand && !leftDown && !rightDown {
                let keyCode = CGKeyCode(event.getIntegerValueField(.keyboardEventKeycode))
                if keyCode == Self.leftCommandKeyCode {
                    leftDown = true
                } else if keyCode == Self.rightCommandKeyCode {
                    rightDown = true
                }
            }

            lock.lock()
            tapLeftCommandPressed = leftDown
            tapRightCommandPressed = rightDown
            let callback = onModifierStateChanged
            lock.unlock()

            if let callback {
                DispatchQueue.main.async {
                    callback(leftDown, rightDown)
                }
            }

            return shouldLockKeyboard ? nil : Unmanaged.passUnretained(event)
        }

        if type == .keyDown {
            let isAutorepeat = event.getIntegerValueField(.keyboardEventAutorepeat) != 0
            if !isAutorepeat {
                let keyCode = CGKeyCode(event.getIntegerValueField(.keyboardEventKeycode))
                let isEsc = (keyCode == Self.escapeKeyCode)
                lock.lock()
                let escapeCallback = onKeyDownForEmergencyEscape
                lock.unlock()
                if let escapeCallback {
                    DispatchQueue.main.async {
                        escapeCallback(isEsc)
                    }
                }
            }
            return shouldLockKeyboard ? nil : Unmanaged.passUnretained(event)
        }

        if shouldLockKeyboard && isKeyboardEvent(type) {
            return nil
        }

        if shouldLockMouse && isMouseOrGestureEvent(type) {
            return nil
        }

        return Unmanaged.passUnretained(event)
    }

    private func isKeyboardEvent(_ type: CGEventType) -> Bool {
        switch type {
        case .keyDown, .keyUp:
            return true
        default:
            // NX_SYSDEFINED (14)：系统媒体功能键
            return type.rawValue == 14
        }
    }

    private func isMouseOrGestureEvent(_ type: CGEventType) -> Bool {
        switch type {
        case .leftMouseDown, .leftMouseUp,
             .rightMouseDown, .rightMouseUp,
             .otherMouseDown, .otherMouseUp,
             .mouseMoved,
             .leftMouseDragged, .rightMouseDragged, .otherMouseDragged,
             .scrollWheel:
            return true
        default:
            return [18, 29, 30, 31, 32].contains(type.rawValue)
        }
    }
}
