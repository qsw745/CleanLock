import Foundation
import ApplicationServices
import AppKit
import CoreGraphics

/// 检查锁定全局键鼠所需的系统权限。
public enum AccessibilityChecker {
    /// 检查当前应用是否已获得输入控制权限。
    /// - Parameter prompt: 是否触发系统原生授权提示弹窗
    public static func isTrusted(prompt: Bool = false) -> Bool {
        if #available(macOS 27.3, *) {
            // 可拦截输入的 CGEventTap 使用 PostEvent，授权位于「系统与App保护覆盖」。
            return prompt ? CGRequestPostEventAccess() : CGPreflightPostEventAccess()
        }

        if prompt {
            let options = [kAXTrustedCheckOptionPrompt.takeUnretainedValue() as String: true] as CFDictionary
            return AXIsProcessTrustedWithOptions(options)
        }
        return AXIsProcessTrusted()
    }

    /// 打开输入控制权限页面。macOS 27.3 起，旧入口指向「系统与App保护覆盖」。
    public static func openAccessibilitySettings() {
        guard let url = URL(string: "x-apple.systempreferences:com.apple.preference.security?Privacy_Accessibility") else {
            return
        }
        NSWorkspace.shared.open(url)
    }
}
