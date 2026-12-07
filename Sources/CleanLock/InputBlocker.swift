import Foundation
import CoreGraphics
import AppKit

/// 全局键鼠事件拦截器（基于 macOS CGEventTap）
///
/// 设计要点：
/// 1. 使用线程安全锁维护运行态与左右 Command 修饰键状态；
/// 2. 停止时先置 `isActive = false`，再停用并销毁 MachPort 与 RunLoopSource，避免回调竞态重启；
/// 3. 同时读取设备级左右 Command 掩码（0x08 / 0x10）与底层 HID 按键状态（55 / 54），
///    杜绝外接键盘、改键或系统状态切换导致的双 Command 解锁失效问题。
public final class InputBlocker: @unchecked Sendable {
    /// macOS 设备级左 Command 掩码 (NX_DEVICELCMDKEYMASK)
    private static let leftCommandMask: UInt64 = 0x0000_0008
    /// macOS 设备级右 Command 掩码 (NX_DEVICERCMDKEYMASK)
    private static let rightCommandMask: UInt64 = 0x0000_0010
    /// 物理左 Command 键码 (kVK_Command)
    private static let leftCommandKeyCode: CGKeyCode = 55
    /// 物理右 Command 键码 (kVK_RightCommand)
    private static let rightCommandKeyCode: CGKeyCode = 54

    private let lock = NSLock()
    private var isActive = false
    private var lockKeyboard = false
    private var lockMouse = false
    private var tapLeftCommandPressed = false
    private var tapRightCommandPressed = false

    private var eventTap: CFMachPort?
    private var runLoopSource: CFRunLoopSource?
    private var retainedSelf: Unmanaged<InputBlocker>?

    public var onModifierStateChanged: ((_ leftPressed: Bool, _ rightPressed: Bool) -> Void)?

    public init() {}

    deinit {
        stop()
    }

    /// 启动全局事件拦截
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

        lock.lock()
        self.isActive = true
        self.lockKeyboard = lockKeyboard
        self.lockMouse = lockMouse
        self.tapLeftCommandPressed = false
        self.tapRightCommandPressed = false
        self.eventTap = tap
        self.runLoopSource = source
        self.retainedSelf = unmanagedSelf
        lock.unlock()

        CFRunLoopAddSource(CFRunLoopGetMain(), source, .commonModes)
        CGEvent.tapEnable(tap: tap, enable: true)
        return true
    }

    /// 彻底停止并释放全局事件拦截器
    public func stop() {
        lock.lock()
        let wasActive = isActive
        isActive = false
        lockKeyboard = false
        lockMouse = false
        tapLeftCommandPressed = false
        tapRightCommandPressed = false

        let tap = eventTap
        let source = runLoopSource
        let retained = retainedSelf
        eventTap = nil
        runLoopSource = nil
        retainedSelf = nil
        lock.unlock()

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

        lock.lock()
        let tapActive = isActive
        let tapLeft = tapLeftCommandPressed
        let tapRight = tapRightCommandPressed
        lock.unlock()

        if tapActive {
            return (left: hidLeft || tapLeft, right: hidRight || tapRight)
        }
        return (left: hidLeft, right: hidRight)
    }

    private static func buildEventMask(lockKeyboard: Bool, lockMouse: Bool) -> CGEventMask {
        var mask: CGEventMask = 0
        // 始终监听 flagsChanged，以精确捕捉左右 Command 解锁手势
        mask |= (1 << CGEventType.flagsChanged.rawValue)

        if lockKeyboard {
            mask |= (1 << CGEventType.keyDown.rawValue)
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
            // 触控板手势事件（NSEventTypeGesture=29, Magnify=30, Swipe=31, Rotate=18, SmartMagnify=32）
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

        // 系统因超时或输入过载临时禁用 Tap 时，仅在确认仍处于清理态时恢复
        if type == .tapDisabledByTimeout || type == .tapDisabledByUserInput {
            if let tap {
                CGEvent.tapEnable(tap: tap, enable: true)
            }
            return Unmanaged.passUnretained(event)
        }

        if type == .flagsChanged {
            let rawFlags = event.flags.rawValue
            let leftDown = (rawFlags & Self.leftCommandMask) != 0
            let rightDown = (rawFlags & Self.rightCommandMask) != 0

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
