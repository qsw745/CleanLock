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

/// 清理模式期间悬浮于屏幕底部的轻量化解锁提示与进度 HUD
///
/// - 平时保持极低干扰度，方便看清屏幕上的灰尘；
/// - 同时按住左右 Command 键时高亮显示 3 秒环形解锁倒计时；
/// - 连续点按 Esc 时实时显示 5× 应急逃生进度；
/// - 显示安全自动解锁剩余倒计时；若未锁鼠标，单次点击即可立即解锁。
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

        let width: CGFloat = 432
        let height: CGFloat = 114
        let originX = screen.frame.midX - width / 2
        let originY = screen.visibleFrame.minY + 46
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
        let isHolding = coordinator.isHoldingUnlockGesture
        let escCount = coordinator.emergencyEscapeTapCount
        let isEmergencyActive = escCount >= 2 && !isHolding
        let progress = isHolding
            ? coordinator.unlockProgress
            : (isEmergencyActive ? Double(escCount) / 5.0 : 0.0)
        let mouseLocked = coordinator.activeOptions?.lockMouse ?? true
        let highlighted = isHolding || isEmergencyActive

        HStack(spacing: 14) {
            ZStack {
                Circle()
                    .stroke(Color.white.opacity(0.18), lineWidth: 4)
                    .frame(width: 44, height: 44)

                Circle()
                    .trim(from: 0, to: progress)
                    .stroke(
                        LinearGradient(
                            colors: isEmergencyActive
                                ? [Color.orange, Color.yellow]
                                : [Color(red: 0.16, green: 0.68, blue: 1.0), Color(red: 0.22, green: 0.88, blue: 0.65)],
                            startPoint: .topLeading,
                            endPoint: .bottomTrailing
                        ),
                        style: StrokeStyle(lineWidth: 4, lineCap: .round)
                    )
                    .rotationEffect(.degrees(-90))
                    .frame(width: 44, height: 44)
                    .animation(.linear(duration: 0.05), value: progress)

                Image(systemName: isHolding ? "lock.open.fill" : (isEmergencyActive ? "escape" : "sparkles"))
                    .font(.system(size: 16, weight: .semibold))
                    .foregroundStyle(
                        isHolding
                            ? Color(red: 0.35, green: 0.90, blue: 0.72)
                            : (isEmergencyActive ? Color.orange : .white.opacity(0.85))
                    )
            }

            VStack(alignment: .leading, spacing: 3) {
                HStack(spacing: 8) {
                    Text(
                        isHolding
                            ? l10n.holdingUnlockProgressTitle
                            : (isEmergencyActive
                                ? l10n.emergencyEscapeProgressText(current: escCount, total: 5)
                                : l10n.cleaningActiveTitle)
                    )
                    .font(.system(size: 13.5, weight: .semibold))
                    .foregroundStyle(.white)
                    .lineLimit(1)

                    if let remaining = coordinator.autoUnlockRemainingSeconds, !highlighted {
                        Text(l10n.autoUnlockCountdownText(remaining))
                            .font(.system(size: 10.5, weight: .medium).monospacedDigit())
                            .foregroundStyle(.white.opacity(0.68))
                            .padding(.horizontal, 6)
                            .padding(.vertical, 2)
                            .background(Color.white.opacity(0.12), in: Capsule())
                    }
                }

                if isHolding {
                    Text(l10n.remainingSecondsText(coordinator.unlockRemainingSeconds))
                        .font(.system(size: 12, weight: .medium).monospacedDigit())
                        .foregroundStyle(Color(red: 0.52, green: 0.86, blue: 1.0))
                } else {
                    Text(mouseLocked ? l10n.unlockInstruction : l10n.dimOnlyEscHint)
                        .font(.system(size: 11.5))
                        .foregroundStyle(.white.opacity(0.78))
                        .lineLimit(2)

                    if mouseLocked {
                        Text(l10n.emergencyEscapeHint)
                            .font(.system(size: 10.5))
                            .foregroundStyle(.white.opacity(0.52))
                            .lineLimit(1)
                    }
                }
            }

            Spacer(minLength: 4)

            if !mouseLocked {
                Button {
                    coordinator.stopCleanup(reason: .manualButton)
                } label: {
                    Text(l10n.stopCleanupButton)
                        .font(.system(size: 12, weight: .semibold))
                        .padding(.horizontal, 12)
                        .padding(.vertical, 7)
                        .background(Color.accentColor)
                        .foregroundStyle(.white)
                        .clipShape(Capsule())
                }
                .buttonStyle(.plain)
            }
        }
        .padding(.horizontal, 18)
        .padding(.vertical, 14)
        .background(
            RoundedRectangle(cornerRadius: 20, style: .continuous)
                .fill(Color.black.opacity(highlighted ? 0.88 : 0.72))
                .overlay(
                    RoundedRectangle(cornerRadius: 20, style: .continuous)
                        .stroke(Color.white.opacity(highlighted ? 0.38 : 0.16), lineWidth: 1)
                )
        )
        .padding(8)
        .opacity(highlighted ? 1.0 : (coordinator.activeOptions?.dimDisplays == true ? 0.58 : 0.96))
        .animation(.easeInOut(duration: 0.18), value: highlighted)
    }
}
