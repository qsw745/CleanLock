import SwiftUI
import CleanLockCore

/// 单个实体感 Mac 键盘 Command 键帽，支持按下时下沉、发光与颜色反馈
struct MacCommandKeycapView: View {
    enum Side {
        case left
        case right
    }

    let side: Side
    let isPressed: Bool
    let isCompleted: Bool
    let isDarkSurface: Bool
    let sideBadge: String

    private var activeGradient: LinearGradient {
        if isCompleted {
            return LinearGradient(
                colors: [
                    Color(red: 0.16, green: 0.80, blue: 0.56),
                    Color(red: 0.08, green: 0.66, blue: 0.45)
                ],
                startPoint: .top,
                endPoint: .bottom
            )
        }
        return LinearGradient(
            colors: [
                Color(red: 0.10, green: 0.62, blue: 1.0),
                Color(red: 0.0, green: 0.45, blue: 0.96)
            ],
            startPoint: .top,
            endPoint: .bottom
        )
    }

    private var idleTopFill: Color {
        isDarkSurface ? Color.white.opacity(0.14) : Color(nsColor: .controlBackgroundColor)
    }

    private var idleBaseFill: Color {
        isDarkSurface ? Color.black.opacity(0.55) : Color.primary.opacity(0.14)
    }

    private var idleBorder: Color {
        isDarkSurface ? Color.white.opacity(0.24) : Color.primary.opacity(0.16)
    }

    var body: some View {
        let pressDepth: CGFloat = isPressed ? 2.5 : 0.0
        let baseOffset: CGFloat = isPressed ? 0.5 : 3.2

        ZStack {
            // 底部 3D 键帽厚度阴影底座
            RoundedRectangle(cornerRadius: 10, style: .continuous)
                .fill(isPressed ? Color(red: 0.0, green: 0.30, blue: 0.72) : idleBaseFill)
                .offset(y: baseOffset)

            // 键帽顶面
            ZStack {
                RoundedRectangle(cornerRadius: 10, style: .continuous)
                    .fill(
                        isPressed
                            ? AnyShapeStyle(activeGradient)
                            : AnyShapeStyle(idleTopFill)
                    )
                    .overlay(
                        RoundedRectangle(cornerRadius: 10, style: .continuous)
                            .stroke(
                                isPressed ? Color.white.opacity(0.55) : idleBorder,
                                lineWidth: isPressed ? 1.3 : 1
                            )
                    )

                VStack(spacing: 2) {
                    HStack {
                        if side == .left {
                            Text(sideBadge)
                                .font(.system(size: 10, weight: .semibold))
                                .foregroundStyle(isPressed ? Color.white.opacity(0.88) : secondaryLabelColor)
                            Spacer(minLength: 4)
                            Text("⌘")
                                .font(.system(size: 16, weight: .semibold, design: .rounded))
                                .foregroundStyle(isPressed ? .white : primaryLabelColor)
                        } else {
                            Text("⌘")
                                .font(.system(size: 16, weight: .semibold, design: .rounded))
                                .foregroundStyle(isPressed ? .white : primaryLabelColor)
                            Spacer(minLength: 4)
                            Text(sideBadge)
                                .font(.system(size: 10, weight: .semibold))
                                .foregroundStyle(isPressed ? Color.white.opacity(0.88) : secondaryLabelColor)
                        }
                    }

                    Text("command")
                        .font(.system(size: 10.5, weight: .medium, design: .rounded))
                        .foregroundStyle(isPressed ? Color.white.opacity(0.95) : secondaryLabelColor)
                        .frame(maxWidth: .infinity, alignment: .center)
                }
                .padding(.horizontal, 11)
                .padding(.vertical, 6)
            }
            .offset(y: pressDepth)
            .shadow(
                color: isPressed
                    ? (isCompleted ? Color.green.opacity(0.42) : Color(red: 0.0, green: 0.52, blue: 1.0).opacity(0.45))
                    : Color.black.opacity(isDarkSurface ? 0.25 : 0.06),
                radius: isPressed ? 9 : 2,
                x: 0,
                y: isPressed ? 1 : 2
            )
        }
        .frame(width: 118, height: 48)
        .scaleEffect(isPressed ? 0.97 : 1.0)
        .animation(.spring(response: 0.14, dampingFraction: 0.72), value: isPressed)
        .animation(.easeInOut(duration: 0.18), value: isCompleted)
    }

    private var primaryLabelColor: Color {
        isDarkSurface ? .white : .primary
    }

    private var secondaryLabelColor: Color {
        isDarkSurface ? Color.white.opacity(0.68) : .secondary
    }
}

/// 左右 Command 键帽之间的「+」连接徽章，明确表达“同时按住左右两颗 Command 键”
struct CommandPlusConnectorView: View {
    let isBothHeld: Bool
    let isCompleted: Bool
    let isDarkSurface: Bool

    var body: some View {
        ZStack {
            Circle()
                .fill(
                    isBothHeld
                        ? (isCompleted ? Color(red: 0.14, green: 0.76, blue: 0.52) : Color(red: 0.04, green: 0.54, blue: 1.0))
                        : (isDarkSurface ? Color.white.opacity(0.10) : Color.primary.opacity(0.06))
                )
                .frame(width: 28, height: 28)

            Image(systemName: "plus")
                .font(.system(size: 12, weight: .bold))
                .foregroundStyle(
                    isBothHeld
                        ? .white
                        : (isDarkSurface ? Color.white.opacity(0.65) : .secondary)
                )
        }
        .scaleEffect(isBothHeld ? 1.08 : 1.0)
        .animation(.spring(response: 0.18, dampingFraction: 0.7), value: isBothHeld)
    }
}

/// 主界面中的交互式「左右 Command 键 3 秒解锁」可视化卡片
struct UnlockGestureGuideCard: View {
    @ObservedObject var coordinator: CleanupCoordinator

    private var leftPressed: Bool { coordinator.isLeftCommandPressed }
    private var rightPressed: Bool { coordinator.isRightCommandPressed }
    private var activeProgress: Double {
        coordinator.isCleaning ? coordinator.unlockProgress : coordinator.practiceProgress
    }
    private var isHoldingBoth: Bool {
        coordinator.isCleaning ? coordinator.isHoldingUnlockGesture : coordinator.isPracticeHolding
    }
    private var remainingSeconds: Double {
        coordinator.isCleaning ? coordinator.unlockRemainingSeconds : coordinator.practiceRemainingSeconds
    }
    private var isDonePractice: Bool {
        !coordinator.isCleaning && coordinator.hasCompletedPractice && !isHoldingBoth && !leftPressed && !rightPressed
    }

    var body: some View {
        let l10n = coordinator.l10n

        VStack(spacing: 12) {
            // 顶部状态引导行
            HStack(spacing: 7) {
                Image(systemName: statusSymbol)
                    .font(.system(size: 12.5, weight: .semibold))
                    .foregroundStyle(statusColor)

                Text(statusMessage(l10n: l10n))
                    .font(.system(size: 12.5, weight: .semibold))
                    .foregroundStyle(statusTextColor)
                    .lineLimit(1)
                    .minimumScaleFactor(0.9)

                Spacer(minLength: 4)

                badgePill(l10n: l10n)
            }

            // 清晰直观的双 Command 键帽组合：[ 左 ⌘ command ] + [ ⌘ 右 command ]
            HStack(spacing: 16) {
                MacCommandKeycapView(
                    side: .left,
                    isPressed: leftPressed,
                    isCompleted: activeProgress >= 0.99,
                    isDarkSurface: false,
                    sideBadge: l10n.leftCommandLabel
                )

                CommandPlusConnectorView(
                    isBothHeld: isHoldingBoth,
                    isCompleted: activeProgress >= 0.99,
                    isDarkSurface: false
                )

                MacCommandKeycapView(
                    side: .right,
                    isPressed: rightPressed,
                    isCompleted: activeProgress >= 0.99,
                    isDarkSurface: false,
                    sideBadge: l10n.rightCommandLabel
                )
            }
            .frame(maxWidth: .infinity)
            .padding(.bottom, 2)

            // 实时 3 秒按住进度条
            GeometryReader { geo in
                ZStack(alignment: .leading) {
                    Capsule()
                        .fill(Color.primary.opacity(0.08))

                    Capsule()
                        .fill(
                            LinearGradient(
                                colors: activeProgress >= 0.99
                                    ? [Color(red: 0.16, green: 0.80, blue: 0.56), Color(red: 0.12, green: 0.72, blue: 0.48)]
                                    : [Color(red: 0.05, green: 0.54, blue: 1.0), Color(red: 0.16, green: 0.82, blue: 0.96)],
                                startPoint: .leading,
                                endPoint: .trailing
                            )
                        )
                        .frame(width: max(0, geo.size.width * activeProgress))
                        .animation(.linear(duration: 0.05), value: activeProgress)
                }
            }
            .frame(height: 5)
        }
        .padding(.horizontal, 14)
        .padding(.vertical, 12)
        .background(
            RoundedRectangle(cornerRadius: 12, style: .continuous)
                .fill(cardBackgroundColor)
                .overlay(
                    RoundedRectangle(cornerRadius: 12, style: .continuous)
                        .stroke(cardBorderColor, lineWidth: isHoldingBoth ? 1.4 : 1)
                )
        )
        .animation(.easeInOut(duration: 0.16), value: leftPressed)
        .animation(.easeInOut(duration: 0.16), value: rightPressed)
        .animation(.easeInOut(duration: 0.16), value: isHoldingBoth)
    }

    private var statusSymbol: String {
        if isHoldingBoth {
            return activeProgress >= 0.99 ? "checkmark.circle.fill" : "timer"
        }
        if leftPressed || rightPressed {
            return "hand.tap.fill"
        }
        if isDonePractice {
            return "checkmark.seal.fill"
        }
        return "command"
    }

    private var statusColor: Color {
        if activeProgress >= 0.99 || isDonePractice {
            return Color(red: 0.12, green: 0.72, blue: 0.48)
        }
        if isHoldingBoth || leftPressed || rightPressed {
            return Color(red: 0.0, green: 0.50, blue: 1.0)
        }
        return .secondary
    }

    private var statusTextColor: Color {
        if activeProgress >= 0.99 || isDonePractice {
            return Color(red: 0.10, green: 0.62, blue: 0.40)
        }
        if isHoldingBoth || leftPressed || rightPressed {
            return Color(red: 0.0, green: 0.46, blue: 0.96)
        }
        return .primary
    }

    private var cardBackgroundColor: Color {
        if isHoldingBoth {
            return Color(red: 0.0, green: 0.52, blue: 1.0).opacity(0.07)
        }
        if isDonePractice {
            return Color.green.opacity(0.06)
        }
        return Color(nsColor: .controlBackgroundColor)
    }

    private var cardBorderColor: Color {
        if isHoldingBoth {
            return Color(red: 0.0, green: 0.52, blue: 1.0).opacity(0.45)
        }
        if leftPressed || rightPressed {
            return Color(red: 0.0, green: 0.52, blue: 1.0).opacity(0.28)
        }
        if isDonePractice {
            return Color.green.opacity(0.32)
        }
        return Color.primary.opacity(0.07)
    }

    private func statusMessage(l10n: L10n) -> String {
        if isHoldingBoth {
            if !coordinator.isCleaning && activeProgress >= 0.99 {
                return l10n.practiceCompletedTitle
            }
            return coordinator.isCleaning ? l10n.holdingUnlockProgressTitle : l10n.practiceHoldingTitle
        }
        if leftPressed && !rightPressed {
            return l10n.holdRightCommandNext
        }
        if rightPressed && !leftPressed {
            return l10n.holdLeftCommandNext
        }
        if isDonePractice {
            return l10n.practiceCompletedTitle
        }
        return l10n.unlockInstruction
    }

    @ViewBuilder
    private func badgePill(l10n: L10n) -> some View {
        if isHoldingBoth {
            Text(l10n.remainingSecondsText(remainingSeconds))
                .font(.system(size: 11, weight: .semibold).monospacedDigit())
                .foregroundStyle(.white)
                .padding(.horizontal, 8)
                .padding(.vertical, 3)
                .background(
                    Capsule().fill(
                        activeProgress >= 0.99
                            ? Color(red: 0.14, green: 0.74, blue: 0.50)
                            : Color(red: 0.0, green: 0.52, blue: 1.0)
                    )
                )
        } else {
            Text(l10n.hold3sBadge)
                .font(.system(size: 10.5, weight: .semibold))
                .foregroundStyle(.secondary)
                .padding(.horizontal, 8)
                .padding(.vertical, 3)
                .background(Color.primary.opacity(0.06), in: Capsule())
        }
    }
}
