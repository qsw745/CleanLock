import AppKit

/// 全屏调暗遮罩管理器（支持多显示器）
///
/// 采用纯公开 AppKit 无边框黑色半透明窗口实现「调暗屏幕」，
/// 绝不修改底层硬件亮度或 Gamma LUT 表：
/// - 同时兼容 MacBook 内置屏幕与外接 HDMI / USB-C 显示器；
/// - 退出清理、系统休眠或进程终止时窗口即刻销毁，彻底杜绝息屏后画面卡死变黑的问题。
@MainActor
public final class DisplayDimmer {
    private var overlayWindows: [NSWindow] = []
    private var isActive = false
    private var screenObserver: NSObjectProtocol?

    /// 调暗遮罩透明度（0.94 既能清晰发现灰尘指纹，又能避免误判为硬件断电）
    private let targetAlpha: CGFloat = 0.94

    public init() {}

    /// 开启所有显示器的全屏调暗遮罩
    public func activate() {
        deactivate()
        isActive = true
        rebuildOverlays(animated: true)

        screenObserver = NotificationCenter.default.addObserver(
            forName: NSApplication.didChangeScreenParametersNotification,
            object: nil,
            queue: .main
        ) { [weak self] _ in
            Task { @MainActor in
                guard let self, self.isActive else { return }
                self.rebuildOverlays(animated: false)
            }
        }
    }

    /// 立即移除并销毁所有遮罩窗口
    public func deactivate() {
        isActive = false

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
            window.isOpaque = false
            window.hasShadow = false
            window.ignoresMouseEvents = false
            // 置于 screenSaver 层下方 1 级，确保解锁进度 HUD 始终清晰浮于遮罩之上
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
                NSAnimationContext.runAnimationGroup { context in
                    context.duration = 0.25
                    window.animator().alphaValue = targetAlpha
                }
            }
        }
    }
}
