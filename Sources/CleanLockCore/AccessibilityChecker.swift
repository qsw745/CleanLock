import Foundation
import ApplicationServices
import AppKit

/// macOS 辅助功能（Accessibility）权限检查与引导工具
public enum AccessibilityChecker {
    /// 检查当前应用是否已获得辅助功能权限
    /// - Parameter prompt: 是否触发系统原生授权提示弹窗
    public static func isTrusted(prompt: Bool = false) -> Bool {
        if prompt {
            let options = [kAXTrustedCheckOptionPrompt.takeUnretainedValue() as String: true] as CFDictionary
            return AXIsProcessTrustedWithOptions(options)
        }
        return AXIsProcessTrusted()
    }

    /// 打开「系统设置 → 隐私与安全性 → 辅助功能」页面
    public static func openAccessibilitySettings() {
        guard let url = URL(string: "x-apple.systempreferences:com.apple.preference.security?Privacy_Accessibility") else {
            return
        }
        NSWorkspace.shared.open(url)
    }
}
