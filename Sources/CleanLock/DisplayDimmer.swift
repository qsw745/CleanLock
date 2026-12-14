import AppKit
import CoreGraphics
import Foundation

/// 动态加载 DisplayServices.framework 控制 MacBook 内置显示器背光亮度
///
/// 设计原则：
/// - 仅通过 `dlopen` / `dlsym` 运行时按需加载，不强依赖私有框架符号；若系统不提供则自动退回纯黑窗口遮罩；
/// - 仅调节 MacBook 内置屏幕（`CGDisplayIsBuiltin != 0`），外接显示器统一使用 100% 纯黑遮罩；
/// - 内置进程级 `atexit` 兜底与线程安全快照表，确保退出清理、系统休眠、看门狗熔断或进程终止时必恢复原亮度。
private final class BuiltinBrightnessBridge: @unchecked Sendable {
    typealias GetBrightnessFn = @convention(c) (CGDirectDisplayID, UnsafeMutablePointer<Float>) -> Int32
    typealias SetBrightnessFn = @convention(c) (CGDirectDisplayID, Float) -> Int32

    static let shared = BuiltinBrightnessBridge()

    private let lock = NSLock()
    private let getBrightnessFn: GetBrightnessFn?
    private let setBrightnessFn: SetBrightnessFn?
    private var savedBrightnessByDisplay: [CGDirectDisplayID: Float] = [:]

    private init() {
        let path = "/System/Library/PrivateFrameworks/DisplayServices.framework/DisplayServices"
        if let handle = dlopen(path, RTLD_LAZY) {
            if let getSym = dlsym(handle, "DisplayServicesGetBrightness") {
                self.getBrightnessFn = unsafeBitCast(getSym, to: GetBrightnessFn.self)
            } else {
                self.getBrightnessFn = nil
            }
            if let setSym = dlsym(handle, "DisplayServicesSetBrightness") {
                self.setBrightnessFn = unsafeBitCast(setSym, to: SetBrightnessFn.self)
            } else {
                self.setBrightnessFn = nil
            }
        } else {
            self.getBrightnessFn = nil
            self.setBrightnessFn = nil
        }

        atexit {
            BuiltinBrightnessBridge.shared.restoreAll()
        }
    }

    /// 将所有内置显示器背光压暗至目标值（0.0 = 彻底熄灭背光），并保存原始亮度
    func dimBuiltinDisplays(to targetBrightness: Float) {
        guard let getFn = getBrightnessFn, let setFn = setBrightnessFn else {
            return
        }

        let clampedTarget = max(0.0, min(1.0, targetBrightness))
        let displayIDs = activeBuiltinDisplayIDs()
        guard !displayIDs.isEmpty else { return }

        lock.lock()
        for id in displayIDs {
            if savedBrightnessByDisplay[id] == nil {
                var current: Float = 0
                if getFn(id, &current) == 0 {
                    savedBrightnessByDisplay[id] = max(0.0, min(1.0, current))
                }
            }
            if let original = savedBrightnessByDisplay[id], original > clampedTarget {
                _ = setFn(id, clampedTarget)
            }
        }
        lock.unlock()
    }

    /// 交互预览态：用户按下 Command / Esc 准备解锁时临时微亮背光，松开后恢复极暗
    func setInteractionPreviewVisible(_ visible: Bool, dimmedTarget: Float) {
        guard let setFn = setBrightnessFn else { return }
        let clampedDimmed = max(0.0, min(1.0, dimmedTarget))

        lock.lock()
        let snapshot = savedBrightnessByDisplay
        lock.unlock()

        guard !snapshot.isEmpty else { return }

        for (id, original) in snapshot {
            if visible {
                // 临时点亮至刚好清晰可见解锁进度条的舒适亮度（绝不超过用户原始亮度）
                let previewBrightness = min(original, max(0.24, original * 0.48))
                _ = setFn(id, previewBrightness)
            } else if original > clampedDimmed {
                _ = setFn(id, clampedDimmed)
            }
        }
    }

    /// 无条件恢复所有内置显示器至调暗前的原始亮度（线程安全，可在后台看门狗或 atexit 中调用）
    func restoreAll() {
        lock.lock()
        let snapshot = savedBrightnessByDisplay
        savedBrightnessByDisplay.removeAll()
        lock.unlock()

        guard let setFn = setBrightnessFn, !snapshot.isEmpty else { return }
        for (id, original) in snapshot {
            _ = setFn(id, original)
        }
    }

    private func activeBuiltinDisplayIDs() -> [CGDirectDisplayID] {
        var count: UInt32 = 0
        guard CGGetActiveDisplayList(0, nil, &count) == .success, count > 0 else {
            return []
        }
        var displays = [CGDirectDisplayID](repeating: 0, count: Int(count))
        guard CGGetActiveDisplayList(count, &displays, &count) == .success else {
            return []
        }
        return displays.prefix(Int(count)).filter { CGDisplayIsBuiltin($0) != 0 }
    }
}

/// 全屏彻底黑屏与背光管理器（支持多显示器）
///
/// 结合两层方案让清理屏幕时灰尘与指纹一览无余：
/// 1. 在所有显示器（含外接屏）上覆盖 100% 不透明纯黑窗口（`alpha = 1.0`），杜绝底层浅色窗口透光干扰；
/// 2. 对 MacBook 内置屏幕安全压低硬件背光（锁鼠标时彻底关闭背光至 `0.0`，未锁鼠标时降至极暗 `0.03`）；
///    按住左/右 Command 或按 Esc 时立刻临时微亮背光展示解锁进度，退出、息屏、崩溃或熔断时无条件恢复原亮度。
@MainActor
public final class DisplayDimmer {
    private var overlayWindows: [NSWindow] = []
    private var isActive = false
    private var allowPointerInteraction = false
    private var isInteractionPreviewActive = false
    private var cursorHidden = false
    private var screenObserver: NSObjectProtocol?
    private var backlightFadeTask: Task<Void, Never>?

    /// 100% 纯黑遮罩，彻底隔绝底层窗口与文字亮光
    private let targetAlpha: CGFloat = 1.0

    /// 锁鼠标场景直接关闭内置屏背光（0.0），未锁鼠标时保留极微弱背光（0.03）以便看到解锁按钮
    private var targetBuiltinBrightness: Float {
        allowPointerInteraction ? 0.03 : 0.0
    }

    public init() {}

    /// 线程安全的紧急背光恢复入口（供后台看门狗 Fail-Open 直接调用）
    public nonisolated static func emergencyRestoreHardwareBrightness() {
        BuiltinBrightnessBridge.shared.restoreAll()
    }

    /// 开启所有显示器的彻底纯黑遮罩与内置屏背光压暗
    /// - Parameter allowPointerInteraction: 若未锁定鼠标，保持指针可见并保留极低背光以便点击“立即解锁”按钮
    public func activate(allowPointerInteraction: Bool = false) {
        deactivate()
        self.isActive = true
        self.allowPointerInteraction = allowPointerInteraction
        self.isInteractionPreviewActive = false

        rebuildOverlays(animated: true)

        if !allowPointerInteraction && !cursorHidden {
            NSCursor.hide()
            cursorHidden = true
        }

        // 先让纯黑窗口快速淡入覆盖画面，再彻底压暗内置屏硬件背光，过渡自然无闪烁
        let targetBrightness = targetBuiltinBrightness
        backlightFadeTask = Task { @MainActor [weak self] in
            try? await Task.sleep(nanoseconds: 180_000_000)
            guard let self, self.isActive, !Task.isCancelled else { return }
            BuiltinBrightnessBridge.shared.dimBuiltinDisplays(to: targetBrightness)
            if self.isInteractionPreviewActive {
                BuiltinBrightnessBridge.shared.setInteractionPreviewVisible(true, dimmedTarget: targetBrightness)
            }
        }

        screenObserver = NotificationCenter.default.addObserver(
            forName: NSApplication.didChangeScreenParametersNotification,
            object: nil,
            queue: .main
        ) { [weak self] _ in
            Task { @MainActor in
                guard let self, self.isActive else { return }
                self.rebuildOverlays(animated: false)
                if !self.isInteractionPreviewActive {
                    BuiltinBrightnessBridge.shared.dimBuiltinDisplays(to: self.targetBuiltinBrightness)
                }
            }
        }
    }

    /// 当用户按下左/右 Command 或 Esc 准备解锁时，临时点亮内置屏微弱背光以清晰展示 HUD 进度
    public func setUnlockInteractionActive(_ interacting: Bool) {
        guard isActive, interacting != isInteractionPreviewActive else { return }
        isInteractionPreviewActive = interacting
        BuiltinBrightnessBridge.shared.setInteractionPreviewVisible(
            interacting,
            dimmedTarget: targetBuiltinBrightness
        )
    }

    /// 立即移除并销毁所有遮罩窗口，并无条件恢复硬件背光与鼠标指针
    public func deactivate() {
        isActive = false
        isInteractionPreviewActive = false
        backlightFadeTask?.cancel()
        backlightFadeTask = nil

        BuiltinBrightnessBridge.shared.restoreAll()

        if cursorHidden {
            NSCursor.unhide()
            cursorHidden = false
        }

        if let observer = screenObserver {
            NotificationCenter.default.removeObserver(observer)
            screenObserver = nil
        }

        let windowsToClose = overlayWindows
        overlayWindows.removeAll()

        for window in windowsToClose {
            window.alphaValue = 0
            window.orderOut(nil)
            window.close()
        }
    }

    private func rebuildOverlays(animated: Bool) {
        for window in overlayWindows {
            window.orderOut(nil)
            window.close()
        }
        overlayWindows.removeAll()

        for screen in NSScreen.screens {
            let window = NSWindow(
                contentRect: screen.frame,
                styleMask: [.borderless],
                backing: .buffered,
                defer: false,
                screen: screen
            )
            window.backgroundColor = .black
            window.isOpaque = !animated
            window.hasShadow = false
            window.ignoresMouseEvents = false
            // 置于 screenSaver 层下方 1 级，确保覆盖菜单栏与 Dock，同时解锁进度 HUD 浮于其上
            window.level = NSWindow.Level(rawValue: NSWindow.Level.screenSaver.rawValue - 1)
            window.collectionBehavior = [
                .canJoinAllSpaces,
                .fullScreenAuxiliary,
                .stationary,
                .ignoresCycle
            ]
            window.isReleasedWhenClosed = false
            window.alphaValue = animated ? 0.0 : targetAlpha
            window.setFrame(screen.frame, display: true)
            window.orderFrontRegardless()

            overlayWindows.append(window)

            if animated {
                NSAnimationContext.runAnimationGroup({ context in
                    context.duration = 0.22
                    window.animator().alphaValue = targetAlpha
                }, completionHandler: { [weak window] in
                    Task { @MainActor in
                        window?.isOpaque = true
                    }
                })
            }
        }
    }
}
