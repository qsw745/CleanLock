import SwiftUI
import CleanLockCore

/// CleanLock 主界面
struct MainView: View {
    @ObservedObject var coordinator: CleanupCoordinator

    var body: some View {
        let l10n = coordinator.l10n

        VStack(spacing: 0) {
            MascotHeroBanner(coordinator: coordinator)

            Divider()

            VStack(alignment: .leading, spacing: 14) {
                if coordinator.options.requiresAccessibilityPermission && !coordinator.isAccessibilityTrusted {
                    permissionBanner(l10n: l10n)
                }

                if let notice = coordinator.statusNotice {
                    statusNoticeBanner(text: notice)
                }

                Text(l10n.settingsSectionTitle)
                    .font(.system(size: 14, weight: .semibold))
                    .foregroundStyle(.primary)
                    .padding(.leading, 4)
                    .padding(.top, 2)

                settingsCard(l10n: l10n)

                VStack(spacing: 4) {
                    if !coordinator.options.hasAnyOptionEnabled {
                        Text(l10n.noOptionSelectedHint)
                            .foregroundStyle(.orange)
                    } else if coordinator.isCleaning {
                        Text(l10n.cleaningActiveSubtitle)
                            .foregroundStyle(Color.accentColor)
                    } else {
                        Text(l10n.unlockInstruction)
                            .foregroundStyle(.secondary)
                    }

                    Text(l10n.emergencyEscapeHint)
                        .font(.system(size: 11))
                        .foregroundStyle(.tertiary)
                }
                .font(.system(size: 12))
                .frame(maxWidth: .infinity, alignment: .center)
                .multilineTextAlignment(.center)
                .padding(.top, 2)

                actionButton(l10n: l10n)
                    .frame(maxWidth: .infinity, alignment: .center)
                    .padding(.top, 4)
            }
            .padding(.horizontal, 22)
            .padding(.vertical, 20)
            .frame(maxWidth: .infinity, maxHeight: .infinity, alignment: .top)
            .background(Color(nsColor: .windowBackgroundColor))
        }
        .frame(width: 440)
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
                title: l10n.lockKeyboardTitle,
                isOn: $coordinator.options.lockKeyboard
            )
            Divider()
                .padding(.horizontal, 14)

            settingRow(
                title: l10n.lockMouseTitle,
                isOn: $coordinator.options.lockMouse
            )
            Divider()
                .padding(.horizontal, 14)

            settingRow(
                title: l10n.dimDisplaysTitle,
                isOn: $coordinator.options.dimDisplays
            )
            Divider()
                .padding(.horizontal, 14)

            autoUnlockRow(l10n: l10n)
        }
        .background(
            RoundedRectangle(cornerRadius: 12, style: .continuous)
                .fill(Color(nsColor: .controlBackgroundColor))
                .overlay(
                    RoundedRectangle(cornerRadius: 12, style: .continuous)
                        .stroke(Color.primary.opacity(0.06), lineWidth: 1)
                )
        )
        .disabled(coordinator.isCleaning)
        .opacity(coordinator.isCleaning ? 0.6 : 1.0)
    }

    private func settingRow(title: String, isOn: Binding<Bool>) -> some View {
        HStack {
            Text(title)
                .font(.system(size: 14))
                .foregroundStyle(.primary)
            Spacer()
            Toggle("", isOn: isOn)
                .labelsHidden()
                .toggleStyle(.switch)
                .controlSize(.regular)
        }
        .padding(.horizontal, 14)
        .padding(.vertical, 11)
    }

    private func autoUnlockRow(l10n: L10n) -> some View {
        HStack {
            HStack(spacing: 6) {
                Text(l10n.autoUnlockTitle)
                    .font(.system(size: 14))
                    .foregroundStyle(.primary)
                Image(systemName: "shield.lefthalf.filled")
                    .font(.system(size: 12))
                    .foregroundStyle(.secondary)
            }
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
        .padding(.horizontal, 14)
        .padding(.vertical, 9)
    }

    private func actionButton(l10n: L10n) -> some View {
        Button {
            if coordinator.isCleaning {
                coordinator.stopCleanup(reason: .manualButton)
            } else {
                coordinator.startCleanup()
            }
        } label: {
            HStack(spacing: 8) {
                if coordinator.isCleaning {
                    Image(systemName: "lock.open.fill")
                        .font(.system(size: 13, weight: .semibold))
                }
                Text(coordinator.isCleaning ? l10n.stopCleanupButton : l10n.startCleanupButton)
                    .font(.system(size: 14.5, weight: .semibold))
            }
            .foregroundStyle(.white)
            .padding(.horizontal, 26)
            .padding(.vertical, 11)
            .background(
                RoundedRectangle(cornerRadius: 12, style: .continuous)
                    .fill(
                        coordinator.isCleaning
                            ? Color.orange
                            : (coordinator.options.hasAnyOptionEnabled
                                ? Color(red: 0.0, green: 0.52, blue: 1.0)
                                : Color.gray.opacity(0.45))
                    )
                    .shadow(
                        color: coordinator.options.hasAnyOptionEnabled
                            ? (coordinator.isCleaning ? Color.orange.opacity(0.28) : Color(red: 0.0, green: 0.52, blue: 1.0).opacity(0.30))
                            : .clear,
                        radius: 8,
                        x: 0,
                        y: 3
                    )
            )
        }
        .buttonStyle(.plain)
        .disabled(!coordinator.isCleaning && !coordinator.options.hasAnyOptionEnabled)
    }

    private func permissionBanner(l10n: L10n) -> some View {
        HStack(spacing: 10) {
            Image(systemName: "hand.raised.fill")
                .font(.system(size: 15))
                .foregroundStyle(.orange)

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
        .padding(12)
        .background(
            RoundedRectangle(cornerRadius: 10, style: .continuous)
                .fill(Color.orange.opacity(0.10))
                .overlay(
                    RoundedRectangle(cornerRadius: 10, style: .continuous)
                        .stroke(Color.orange.opacity(0.28), lineWidth: 1)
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
