import AppKit
import SwiftUI
import CleanLockCore

/// 清理模式期间悬浮于屏幕底部的轻量化解锁提示与进度 HUD
///
/// - 平时保持极低干扰度，方便看清屏幕上的灰尘；
/// - 一旦用户同时按住左右 Command 键，立即高亮显示环形 3 秒解锁倒计时；
/// - 若用户未勾选「锁定鼠标」，同时提供可直接点击的「立即解锁」按钮。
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
        let hostingView = NSHostingView(rootView: hudView)
        hostingView.translatesAutoresizingMaskIntoConstraints = false

        let width: CGFloat = 390
        let height: CGFloat = 104
        let originX = screen.frame.midX - width / 2
        let originY = screen.visibleFrame.minY + 46
        let frame = NSRect(x: originX, y: originY, width: width, height: height)

        let panel = NSPanel(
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
        let progress = coordinator.unlockProgress
        let mouseLocked = coordinator.activeOptions?.lockMouse ?? true

        HStack(spacing: 14) {
            ZStack {
                Circle()
                    .stroke(Color.white.opacity(0.18), lineWidth: 4)
                    .frame(width: 44, height: 44)

                Circle()
                    .trim(from: 0, to: isHolding ? progress : 0)
                    .stroke(
                        LinearGradient(
                            colors: [Color(red: 0.16, green: 0.68, blue: 1.0), Color(red: 0.22, green: 0.88, blue: 0.65)],
                            startPoint: .topLeading,
                            endPoint: .bottomTrailing
                        ),
                        style: StrokeStyle(lineWidth: 4, lineCap: .round)
                    )
                    .rotationEffect(.degrees(-90))
                    .frame(width: 44, height: 44)
                    .animation(.linear(duration: 0.05), value: progress)

                Image(systemName: isHolding ? "lock.open.fill" : "sparkles")
                    .font(.system(size: 16, weight: .semibold))
                    .foregroundStyle(isHolding ? Color(red: 0.35, green: 0.90, blue: 0.72) : .white.opacity(0.85))
            }

            VStack(alignment: .leading, spacing: 3) {
                Text(isHolding ? l10n.holdingUnlockProgressTitle : l10n.cleaningActiveTitle)
                    .font(.system(size: 13.5, weight: .semibold))
                    .foregroundStyle(.white)

                if isHolding {
                    Text(l10n.remainingSecondsText(coordinator.unlockRemainingSeconds))
                        .font(.system(size: 12, weight: .medium).monospacedDigit())
                        .foregroundStyle(Color(red: 0.52, green: 0.86, blue: 1.0))
                } else {
                    Text(mouseLocked ? l10n.unlockInstruction : l10n.dimOnlyEscHint)
                        .font(.system(size: 11.5))
                        .foregroundStyle(.white.opacity(0.75))
                        .lineLimit(2)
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
                .fill(Color.black.opacity(isHolding ? 0.86 : 0.72))
                .overlay(
                    RoundedRectangle(cornerRadius: 20, style: .continuous)
                        .stroke(Color.white.opacity(isHolding ? 0.35 : 0.16), lineWidth: 1)
                )
        )
        .padding(8)
        .opacity(isHolding ? 1.0 : (coordinator.activeOptions?.dimDisplays == true ? 0.55 : 0.96))
        .animation(.easeInOut(duration: 0.18), value: isHolding)
    }
}
