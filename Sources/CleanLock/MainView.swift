import SwiftUI
import CleanLockCore

/// CleanLock 主界面
struct MainView: View {
    @ObservedObject var coordinator: CleanupCoordinator
    @State private var isHoveringStartButton = false

    var body: some View {
        let l10n = coordinator.l10n

        VStack(spacing: 0) {
            MascotHeroBanner(coordinator: coordinator)

            Divider()

            VStack(alignment: .leading, spacing: 13) {
                if coordinator.options.requiresAccessibilityPermission && !coordinator.isAccessibilityTrusted {
                    permissionBanner(l10n: l10n)
                }

                if let notice = coordinator.statusNotice {
                    statusNoticeBanner(text: notice)
                }

                Text(l10n.settingsSectionTitle)
                    .font(.system(size: 13.5, weight: .semibold))
                    .foregroundStyle(.primary)
                    .padding(.leading, 4)

                settingsCard(l10n: l10n)

                // 直观交互式左右 Command 键帽演示与实时按下反馈卡片
                UnlockGestureGuideCard(coordinator: coordinator)

                if !coordinator.options.hasAnyOptionEnabled {
                    Text(l10n.noOptionSelectedHint)
                        .font(.system(size: 12))
                        .foregroundStyle(.orange)
                        .frame(maxWidth: .infinity, alignment: .center)
                }

                actionButton(l10n: l10n)
                    .frame(maxWidth: .infinity, alignment: .center)
                    .padding(.top, 2)

                Text(l10n.emergencyEscapeHint)
                    .font(.system(size: 11))
                    .foregroundStyle(.tertiary)
                    .frame(maxWidth: .infinity, alignment: .center)
            }
            .padding(.horizontal, 22)
            .padding(.top, 16)
            .padding(.bottom, 18)
            .frame(maxWidth: .infinity, maxHeight: .infinity, alignment: .top)
            .background(Color(nsColor: .windowBackgroundColor))
        }
        .frame(width: 446)
        .fixedSize(horizontal: true, vertical: true)
        .alert(l10n.permissionDeniedAlertTitle, isPresented: $coordinator.showPermissionAlert) {
            Button(l10n.openSettingsButton) {
                coordinator.requestAccessibilityPermission()
            }
            Button(coordinator.resolvedLanguage == .simplifiedChinese ? "取消" : "Cancel", role: .cancel) {}
        } message: {
            Text(l10n.permissionDeniedAlertMessage)
        }
    }

    private func settingsCard(l10n: L10n) -> some View {
        VStack(spacing: 0) {
            settingRow(
                icon: "keyboard.fill",
                iconColor: Color(red: 0.0, green: 0.50, blue: 1.0),
                title: l10n.lockKeyboardTitle,
                isOn: $coordinator.options.lockKeyboard
            )
            Divider()
                .padding(.leading, 48)
                .padding(.trailing, 14)

            settingRow(
                icon: "cursorarrow.click.2",
                iconColor: Color(red: 0.44, green: 0.36, blue: 0.96),
                title: l10n.lockMouseTitle,
                isOn: $coordinator.options.lockMouse
            )
            Divider()
                .padding(.leading, 48)
                .padding(.trailing, 14)

            settingRow(
                icon: "moon.fill",
                iconColor: Color(red: 0.24, green: 0.30, blue: 0.56),
                title: l10n.dimDisplaysTitle,
                isOn: $coordinator.options.dimDisplays
            )
            Divider()
                .padding(.leading, 48)
                .padding(.trailing, 14)

            autoUnlockRow(l10n: l10n)
        }
        .background(
            RoundedRectangle(cornerRadius: 12, style: .continuous)
                .fill(Color(nsColor: .controlBackgroundColor))
                .overlay(
                    RoundedRectangle(cornerRadius: 12, style: .continuous)
                        .stroke(Color.primary.opacity(0.07), lineWidth: 1)
                )
        )
        .disabled(coordinator.isCleaning)
        .opacity(coordinator.isCleaning ? 0.6 : 1.0)
    }

    private func settingRow(icon: String, iconColor: Color, title: String, isOn: Binding<Bool>) -> some View {
        HStack(spacing: 11) {
            iconBadge(symbol: icon, color: iconColor)
            Text(title)
                .font(.system(size: 13.5, weight: .medium))
                .foregroundStyle(.primary)
            Spacer()
            Toggle("", isOn: isOn)
                .labelsHidden()
                .toggleStyle(.switch)
                .controlSize(.regular)
        }
        .padding(.horizontal, 13)
        .padding(.vertical, 9.5)
    }

    private func autoUnlockRow(l10n: L10n) -> some View {
        HStack(spacing: 11) {
            iconBadge(symbol: "timer", color: Color(red: 0.08, green: 0.68, blue: 0.60))
            Text(l10n.autoUnlockTitle)
                .font(.system(size: 13.5, weight: .medium))
                .foregroundStyle(.primary)
            Spacer()
            Picker("", selection: $coordinator.options.autoUnlockMinutes) {
                ForEach(CleanupOptions.supportedAutoUnlockMinutes, id: \.self) { minutes in
                    Text(l10n.autoUnlockOptionLabel(minutes)).tag(minutes)
                }
            }
            .labelsHidden()
            .pickerStyle(.menu)
            .fixedSize()
        }
        .padding(.horizontal, 13)
        .padding(.vertical, 8.5)
    }

    private func iconBadge(symbol: String, color: Color) -> some View {
        ZStack {
            RoundedRectangle(cornerRadius: 7, style: .continuous)
                .fill(color.gradient)
                .frame(width: 24, height: 24)
            Image(systemName: symbol)
                .font(.system(size: 12, weight: .semibold))
                .foregroundStyle(.white)
        }
    }

    private func actionButton(l10n: L10n) -> some View {
        let enabled = coordinator.isCleaning || coordinator.options.hasAnyOptionEnabled

        return Button {
            if coordinator.isCleaning {
                coordinator.stopCleanup(reason: .manualButton)
            } else {
                coordinator.startCleanup()
            }
        } label: {
            HStack(spacing: 8) {
                Image(systemName: coordinator.isCleaning ? "lock.open.fill" : "sparkles")
                    .font(.system(size: 13.5, weight: .semibold))
                Text(coordinator.isCleaning ? l10n.stopCleanupButton : l10n.startCleanupButton)
                    .font(.system(size: 14.5, weight: .semibold))
            }
            .foregroundStyle(.white)
            .frame(minWidth: 172)
            .padding(.horizontal, 26)
            .padding(.vertical, 11)
            .background(
                RoundedRectangle(cornerRadius: 12, style: .continuous)
                    .fill(
                        coordinator.isCleaning
                            ? AnyShapeStyle(Color.orange.gradient)
                            : (enabled
                                ? AnyShapeStyle(
                                    LinearGradient(
                                        colors: [
                                            Color(red: 0.04, green: 0.56, blue: 1.0),
                                            Color(red: 0.0, green: 0.45, blue: 0.96)
                                        ],
                                        startPoint: .top,
                                        endPoint: .bottom
                                    )
                                )
                                : AnyShapeStyle(Color.gray.opacity(0.45)))
                    )
                    .shadow(
                        color: enabled
                            ? (coordinator.isCleaning
                                ? Color.orange.opacity(0.32)
                                : Color(red: 0.0, green: 0.50, blue: 1.0).opacity(isHoveringStartButton ? 0.42 : 0.28))
                            : .clear,
                        radius: isHoveringStartButton ? 11 : 8,
                        x: 0,
                        y: 3
                    )
            )
            .scaleEffect(isHoveringStartButton && enabled ? 1.02 : 1.0)
            .animation(.easeOut(duration: 0.14), value: isHoveringStartButton)
        }
        .buttonStyle(.plain)
        .onHover { hovering in
            isHoveringStartButton = hovering
        }
        .disabled(!enabled)
    }

    private func permissionBanner(l10n: L10n) -> some View {
        HStack(spacing: 10) {
            ZStack {
                RoundedRectangle(cornerRadius: 8, style: .continuous)
                    .fill(Color.orange.opacity(0.16))
                    .frame(width: 30, height: 30)
                Image(systemName: "hand.raised.fill")
                    .font(.system(size: 14, weight: .semibold))
                    .foregroundStyle(.orange)
            }

            VStack(alignment: .leading, spacing: 2) {
                Text(l10n.permissionBannerTitle)
                    .font(.system(size: 12.5, weight: .semibold))
                Text(l10n.permissionBannerBody)
                    .font(.system(size: 11.5))
                    .foregroundStyle(.secondary)
                    .fixedSize(horizontal: false, vertical: true)
            }

            Spacer(minLength: 6)

            Button(l10n.openSettingsButton) {
                coordinator.requestAccessibilityPermission()
            }
            .buttonStyle(.borderedProminent)
            .controlSize(.small)
        }
        .padding(.horizontal, 12)
        .padding(.vertical, 10)
        .background(
            RoundedRectangle(cornerRadius: 11, style: .continuous)
                .fill(Color.orange.opacity(0.09))
                .overlay(
                    RoundedRectangle(cornerRadius: 11, style: .continuous)
                        .stroke(Color.orange.opacity(0.26), lineWidth: 1)
                )
        )
    }

    private func statusNoticeBanner(text: String) -> some View {
        HStack(spacing: 8) {
            Image(systemName: "checkmark.shield.fill")
                .font(.system(size: 13))
                .foregroundStyle(.green)

            Text(text)
                .font(.system(size: 11.5))
                .foregroundStyle(.secondary)
                .fixedSize(horizontal: false, vertical: true)

            Spacer(minLength: 4)

            Button {
                coordinator.statusNotice = nil
            } label: {
                Image(systemName: "xmark")
                    .font(.system(size: 10, weight: .semibold))
                    .foregroundStyle(.secondary)
            }
            .buttonStyle(.plain)
        }
        .padding(.horizontal, 12)
        .padding(.vertical, 8)
        .background(
            RoundedRectangle(cornerRadius: 9, style: .continuous)
                .fill(Color.green.opacity(0.09))
        )
    }
}
