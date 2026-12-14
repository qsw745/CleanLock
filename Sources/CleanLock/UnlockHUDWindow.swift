import AppKit
import SwiftUI
import CleanLockCore

/// 支持首次点击直达按钮的悬浮面板（避免未锁鼠标时点击解锁需要点两次）
private final class HUDPanel: NSPanel {
    override var canBecomeKey: Bool { true }
    override var canBecomeMain: Bool { false }
}

private final class FirstMouseHostingView<Content: View>: NSHostingView<Content> {
    override func acceptsFirstMouse(for event: NSEvent?) -> Bool {
        true
    }
}

/// 清理模式期间悬浮于屏幕底部的可视化解锁 HUD
///
/// - 内置与真实 Mac 键盘一致的左右 `⌘` 实体键帽，按压左/右 Command 时即时下沉点亮；
/// - 同时按住左右 `⌘` 时立即高亮并展示 3 秒环形与水平进度倒计时；
/// - 连续点按 Esc 时实时展示 5× 应急逃生进度；
/// - 若未锁定鼠标，单次点击即可立即解锁。
@MainActor
public final class UnlockHUDController {
    private var panel: NSPanel?

    public init() {}

    public func show(coordinator: CleanupCoordinator) {
        hide()

        guard let screen = NSScreen.main ?? NSScreen.screens.first else {
            return
        }

        let hudView = UnlockHUDView(coordinator: coordinator)
        let hostingView = FirstMouseHostingView(rootView: hudView)
        hostingView.translatesAutoresizingMaskIntoConstraints = false

        let width: CGFloat = 456
        let height: CGFloat = 158
        let originX = screen.frame.midX - width / 2
        let originY = screen.visibleFrame.minY + 42
        let frame = NSRect(x: originX, y: originY, width: width, height: height)

        let panel = HUDPanel(
            contentRect: frame,
            styleMask: [.borderless, .nonactivatingPanel],
            backing: .buffered,
            defer: false
        )
        panel.backgroundColor = .clear
        panel.isOpaque = false
        panel.hasShadow = true
        panel.level = .screenSaver
        panel.collectionBehavior = [
            .canJoinAllSpaces,
            .fullScreenAuxiliary,
            .stationary,
            .ignoresCycle
        ]
        panel.isReleasedWhenClosed = false
        panel.ignoresMouseEvents = coordinator.activeOptions?.lockMouse ?? true
        panel.contentView = hostingView
        panel.orderFrontRegardless()

        self.panel = panel
    }

    public func hide() {
        guard let panel else { return }
        panel.orderOut(nil)
        panel.close()
        self.panel = nil
    }
}

private struct UnlockHUDView: View {
    @ObservedObject var coordinator: CleanupCoordinator

    var body: some View {
        let l10n = coordinator.l10n
        let leftPressed = coordinator.isLeftCommandPressed
        let rightPressed = coordinator.isRightCommandPressed
        let isHolding = coordinator.isHoldingUnlockGesture
        let escCount = coordinator.emergencyEscapeTapCount
        let isEmergencyActive = escCount >= 2 && !isHolding
        let progress = isHolding
            ? coordinator.unlockProgress
            : (isEmergencyActive ? Double(escCount) / 5.0 : 0.0)
        let mouseLocked = coordinator.activeOptions?.lockMouse ?? true
        let anyKeyInteracting = isHolding || leftPressed || rightPressed || isEmergencyActive

        VStack(spacing: 11) {
            // 顶部状态栏：状态图标 + 实时引导文案 + 自动解锁倒计时 / 解锁按钮
            HStack(spacing: 10) {
                ZStack {
                    Circle()
                        .stroke(Color.white.opacity(0.18), lineWidth: 3)
                        .frame(width: 30, height: 30)

                    Circle()
                        .trim(from: 0, to: progress)
                        .stroke(
                            LinearGradient(
                                colors: isEmergencyActive
                                    ? [Color.orange, Color.yellow]
                                    : [Color(red: 0.16, green: 0.72, blue: 1.0), Color(red: 0.22, green: 0.90, blue: 0.66)],
                                startPoint: .topLeading,
                                endPoint: .bottomTrailing
                            ),
                            style: StrokeStyle(lineWidth: 3, lineCap: .round)
                        )
                        .rotationEffect(.degrees(-90))
                        .frame(width: 30, height: 30)
                        .animation(.linear(duration: 0.05), value: progress)

                    Image(systemName: isHolding ? "lock.open.fill" : (isEmergencyActive ? "escape" : "sparkles"))
                        .font(.system(size: 12, weight: .semibold))
                        .foregroundStyle(
                            isHolding
                                ? Color(red: 0.35, green: 0.92, blue: 0.74)
                                : (isEmergencyActive ? Color.orange : .white.opacity(0.9))
                        )
                }

                VStack(alignment: .leading, spacing: 2) {
                    Text(hudHeadline(l10n: l10n, left: leftPressed, right: rightPressed, holding: isHolding, escActive: isEmergencyActive, escCount: escCount))
                        .font(.system(size: 13, weight: .semibold))
                        .foregroundStyle(.white)
                        .lineLimit(1)

                    if isHolding {
                        Text(l10n.remainingSecondsText(coordinator.unlockRemainingSeconds))
                            .font(.system(size: 11.5, weight: .semibold).monospacedDigit())
                            .foregroundStyle(Color(red: 0.48, green: 0.88, blue: 1.0))
                    } else {
                        Text(l10n.emergencyEscapeHint)
                            .font(.system(size: 10.5))
                            .foregroundStyle(.white.opacity(0.58))
                            .lineLimit(1)
                    }
                }

                Spacer(minLength: 6)

                if !mouseLocked {
                    Button {
                        coordinator.stopCleanup(reason: .manualButton)
                    } label: {
                        Text(l10n.stopCleanupButton)
                            .font(.system(size: 11.5, weight: .semibold))
                            .padding(.horizontal, 11)
                            .padding(.vertical, 6)
                            .background(Color.accentColor)
                            .foregroundStyle(.white)
                            .clipShape(Capsule())
                    }
                    .buttonStyle(.plain)
                } else if let remaining = coordinator.autoUnlockRemainingSeconds, !isHolding {
                    Text(l10n.autoUnlockCountdownText(remaining))
                        .font(.system(size: 10.5, weight: .medium).monospacedDigit())
                        .foregroundStyle(.white.opacity(0.70))
                        .padding(.horizontal, 8)
                        .padding(.vertical, 4)
                        .background(Color.white.opacity(0.12), in: Capsule())
                }
            }

            // 中部实时交互 Mac 左右 Command 键帽：[ 左 ⌘ command ] + [ ⌘ 右 command ]
            HStack(spacing: 16) {
                MacCommandKeycapView(
                    side: .left,
                    isPressed: leftPressed,
                    isCompleted: progress >= 0.99,
                    isDarkSurface: true,
                    sideBadge: l10n.leftCommandLabel
                )

                CommandPlusConnectorView(
                    isBothHeld: isHolding,
                    isCompleted: progress >= 0.99,
                    isDarkSurface: true
                )

                MacCommandKeycapView(
                    side: .right,
                    isPressed: rightPressed,
                    isCompleted: progress >= 0.99,
                    isDarkSurface: true,
                    sideBadge: l10n.rightCommandLabel
                )
            }
            .frame(maxWidth: .infinity)

            // 底部 3 秒水平进度条（直观展示还需按住多久）
            GeometryReader { geo in
                ZStack(alignment: .leading) {
                    Capsule()
                        .fill(Color.white.opacity(0.14))

                    Capsule()
                        .fill(
                            LinearGradient(
                                colors: isEmergencyActive
                                    ? [Color.orange, Color.yellow]
                                    : [Color(red: 0.14, green: 0.70, blue: 1.0), Color(red: 0.22, green: 0.90, blue: 0.66)],
                                startPoint: .leading,
                                endPoint: .trailing
                            )
                        )
                        .frame(width: max(0, geo.size.width * progress))
                        .animation(.linear(duration: 0.05), value: progress)
                }
            }
            .frame(height: 5)
        }
        .padding(.horizontal, 18)
        .padding(.vertical, 14)
        .background(
            RoundedRectangle(cornerRadius: 20, style: .continuous)
                .fill(Color.black.opacity(anyKeyInteracting ? 0.90 : 0.76))
                .overlay(
                    RoundedRectangle(cornerRadius: 20, style: .continuous)
                        .stroke(
                            anyKeyInteracting
                                ? Color(red: 0.25, green: 0.74, blue: 1.0).opacity(0.65)
                                : Color.white.opacity(0.18),
                            lineWidth: anyKeyInteracting ? 1.5 : 1
                        )
                )
        )
        .padding(8)
        .opacity(
            anyKeyInteracting
                ? 1.0
                : (coordinator.activeOptions?.dimDisplays == true
                    ? (mouseLocked ? 0.16 : 0.55)
                    : 0.96)
        )
        .animation(.easeInOut(duration: 0.16), value: anyKeyInteracting)
    }

    private func hudHeadline(
        l10n: L10n,
        left: Bool,
        right: Bool,
        holding: Bool,
        escActive: Bool,
        escCount: Int
    ) -> String {
        if holding {
            return l10n.holdingUnlockProgressTitle
        }
        if escActive {
            return l10n.emergencyEscapeProgressText(current: escCount, total: 5)
        }
        if left && !right {
            return l10n.holdRightCommandNext
        }
        if right && !left {
            return l10n.holdLeftCommandNext
        }
        return l10n.unlockInstruction
    }
}
