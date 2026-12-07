import SwiftUI
import AppKit
import CleanLockCore

/// 应用入口与菜单栏状态图标管理
@main
struct CleanLockApp: App {
    @NSApplicationDelegateAdaptor(AppDelegate.self) private var appDelegate
    @StateObject private var coordinator = CleanupCoordinator()

    var body: some Scene {
        Window("CleanLock", id: "main") {
            MainWindowHostView(coordinator: coordinator, appDelegate: appDelegate)
        }
        .windowStyle(.hiddenTitleBar)
        .windowResizability(.contentSize)
        .commands {
            CommandGroup(replacing: .newItem) {}
        }

        MenuBarExtra {
            MenuBarContentView(coordinator: coordinator)
        } label: {
            Image(systemName: coordinator.isCleaning ? "lock.shield.fill" : "sparkles")
        }
    }
}

/// 挂载主视图并绑定安全窗口代理（关闭窗口时若正在清理则立刻解锁）
private struct MainWindowHostView: View {
    @ObservedObject var coordinator: CleanupCoordinator
    let appDelegate: AppDelegate
    @Environment(\.openWindow) private var openWindow

    var body: some View {
        MainView(coordinator: coordinator)
            .onAppear {
                appDelegate.coordinator = coordinator
                appDelegate.reopenMainWindow = {
                    openWindow(id: "main")
                }
                configureMainWindow()
            }
    }

    private func configureMainWindow() {
        DispatchQueue.main.async {
            if let window = NSApp.windows.first(where: { $0.identifier?.rawValue.contains("main") == true || $0.title == "CleanLock" }) {
                window.titlebarAppearsTransparent = true
                window.isMovableByWindowBackground = true
                window.standardWindowButton(.zoomButton)?.isEnabled = false
                window.delegate = appDelegate
                window.center()
            }
        }
    }
}

private struct MenuBarContentView: View {
    @ObservedObject var coordinator: CleanupCoordinator
    @Environment(\.openWindow) private var openWindow

    var body: some View {
        let l10n = coordinator.l10n

        Button(l10n.menuOpenWindow) {
            openWindow(id: "main")
            NSApp.activate(ignoringOtherApps: true)
        }

        Divider()

        if coordinator.isCleaning {
            Button(l10n.menuStopCleanup) {
                coordinator.stopCleanup(reason: .manualButton)
            }
        } else {
            Button(l10n.menuStartCleanup) {
                coordinator.startCleanup()
            }
            .disabled(!coordinator.options.hasAnyOptionEnabled)
        }

        Divider()

        Menu(l10n.menuLanguage) {
            ForEach(AppLanguage.allCases) { lang in
                Button {
                    coordinator.languagePreference = lang
                } label: {
                    if coordinator.languagePreference == lang {
                        Label(lang.pickerTitle, systemImage: "checkmark")
                    } else {
                        Text(lang.pickerTitle)
                    }
                }
            }
        }

        Divider()

        Button(l10n.menuQuit) {
            coordinator.stopCleanup(reason: .appWillTerminate)
            NSApp.terminate(nil)
        }
        .keyboardShortcut("q")
    }
}

@MainActor
final class AppDelegate: NSObject, NSApplicationDelegate, NSWindowDelegate {
    weak var coordinator: CleanupCoordinator?
    var reopenMainWindow: (() -> Void)?

    func applicationDidFinishLaunching(_ notification: Notification) {
        NSApp.setActivationPolicy(.regular)
        NSApp.activate(ignoringOtherApps: true)
    }

    func applicationShouldHandleReopen(_ sender: NSApplication, hasVisibleWindows flag: Bool) -> Bool {
        if !flag {
            // 点击 Dock 图标重新唤出主窗口，绝不自动进入清理模式
            if let reopenMainWindow {
                reopenMainWindow()
            } else {
                for window in sender.windows where window.canBecomeMain {
                    window.makeKeyAndOrderFront(nil)
                }
            }
        }
        sender.activate(ignoringOtherApps: true)
        return true
    }

    func windowWillClose(_ notification: Notification) {
        // 安全兜底：清理过程中关闭主窗口时立刻退出清理，避免隐藏的锁死状态
        if coordinator?.isCleaning == true {
            coordinator?.stopCleanup(reason: .windowClosed)
        }
    }

    func applicationWillTerminate(_ notification: Notification) {
        coordinator?.stopCleanup(reason: .appWillTerminate)
    }
}
