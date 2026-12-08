import XCTest
@testable import CleanLockCore

final class LocalizationTests: XCTestCase {
    func testLanguageResolutionFollowsSystemPreferredLanguages() {
        XCTAssertEqual(AppLanguage.system.resolved(preferredLanguages: ["zh-Hans-CN", "en-US"]), .simplifiedChinese)
        XCTAssertEqual(AppLanguage.system.resolved(preferredLanguages: ["zh-Hant-TW"]), .simplifiedChinese)
        XCTAssertEqual(AppLanguage.system.resolved(preferredLanguages: ["en-US"]), .english)
        XCTAssertEqual(AppLanguage.english.resolved(preferredLanguages: ["zh-Hans-CN"]), .english)
        XCTAssertEqual(AppLanguage.simplifiedChinese.resolved(preferredLanguages: ["en-US"]), .simplifiedChinese)
    }

    func testBilingualCopyIsCompleteAndDistinct() {
        let en = L10n(language: .english)
        let zh = L10n(language: .simplifiedChinese)

        XCTAssertEqual(en.settingsSectionTitle, "Cleanup Settings")
        XCTAssertEqual(zh.settingsSectionTitle, "清理设置")
        XCTAssertEqual(en.lockKeyboardTitle, "Lock Keyboard")
        XCTAssertEqual(zh.lockKeyboardTitle, "锁定键盘")
        XCTAssertEqual(en.lockMouseTitle, "Lock Mouse")
        XCTAssertEqual(zh.lockMouseTitle, "锁定鼠标")
        XCTAssertEqual(en.dimDisplaysTitle, "Dim Displays")
        XCTAssertEqual(zh.dimDisplaysTitle, "调暗屏幕")
        XCTAssertEqual(en.startCleanupButton, "Start Cleanup")
        XCTAssertEqual(zh.startCleanupButton, "开始清理")
        XCTAssertFalse(en.mascotTips.isEmpty)
        XCTAssertEqual(en.mascotTips.count, zh.mascotTips.count)
    }

    func testInputControlPermissionInstructionsMatchSystemSettings() {
        let en = L10n(language: .english)
        let zh = L10n(language: .simplifiedChinese)

        if #available(macOS 27.3, *) {
            XCTAssertTrue(en.permissionBannerBody.contains("System & App Protection Override"))
            XCTAssertTrue(zh.permissionBannerBody.contains("系统与App保护覆盖"))
            XCTAssertTrue(zh.permissionDeniedAlertMessage.contains("控制整台Mac和所有App"))
        } else {
            XCTAssertTrue(en.permissionBannerBody.contains("Accessibility"))
            XCTAssertTrue(zh.permissionBannerBody.contains("辅助功能"))
        }
    }
}
