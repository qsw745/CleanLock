# CleanLock（净锁）

<p align="center">
  <img src="Resources/AppIcon.png" alt="CleanLock Icon" width="128" height="128" />
</p>

<p align="center">
  <strong>一款轻量、原生的 macOS 屏幕与键鼠清理防护工具，擦拭 Mac 时一键锁定键盘、鼠标并调暗屏幕。</strong>
</p>

<p align="center">
  <a href="README.md">English</a> · <a href="#核心功能">核心功能</a> · <a href="#编译与运行">编译与运行</a> · <a href="#稳定性与防卡死设计">稳定性设计</a>
</p>

---

## 核心功能

- **锁定键盘（Lock Keyboard）**：擦拭键盘时拦截普通按键、修饰键以及音量/亮度/播放等媒体功能键，避免误触。
- **锁定鼠标（Lock Mouse）**：拦截鼠标点击、光标移动、滚轮以及触控板多指手势。
- **调暗屏幕（Dim Displays）**：为内置屏幕及所有外接显示器覆盖纯 AppKit 黑色半透明遮罩，轻松看清指纹与灰尘，且绝不改动底层硬件亮度或 Gamma 表。
- **可靠的 3 秒双 Command 解锁**：同时按住 **左 + 右 Command（`⌘`）键 3 秒**即可解锁，屏幕底部会实时显示柔和的环形倒计时进度条。
- **中英双语支持**：自动跟随 macOS 系统语言，并支持在界面右上角或菜单栏一键切换（自动 / 简体中文 / English）。
- **原生轻量**：基于 Swift + SwiftUI 原生开发（支持 macOS 13+），常驻菜单栏图标，体积小、零 Electron 内存开销。

## 稳定性与防卡死设计

不少同类清理工具在开启「调暗屏幕」后，若结束清理但未完全退出应用，当 Mac 息屏或休眠唤醒时，容易出现屏幕莫名再次变暗/进入清理状态，甚至按住两个 `⌘` 键也无法解锁的问题。

CleanLock 从底层架构上彻底杜绝了这类问题：

1. **纯窗口遮罩调暗**：不调用任何私有亮度接口或底层 Gamma LUT，退出清理或应用关闭时立即销毁所有遮罩窗口，绝不会导致唤醒后黑屏残留。
2. **严格的生命周期与息屏守卫**：监听系统休眠（`willSleep`）、息屏（`screensDidSleep`）、切换会话及锁屏（`com.apple.screenIsLocked`）通知；一旦触发即立刻安全退出清理模式并彻底销毁 `CGEventTap` 与遮罩窗口，唤醒后绝不自动启动清理。
3. **双通道左右 `⌘` 键检测**：同时读取 `CGEventTap` 设备级左右 Command 修饰掩码（`0x08` / `0x10`）与底层 `.hidSystemState` 物理按键状态，确保双 Command 长按 3 秒解锁稳定灵敏。

## 环境要求

- macOS 13.0 (Ventura) 及以上版本
- Swift 5.9+ / Xcode 15+（源码编译）
- 启用「锁定键盘」或「锁定鼠标」时，需要在 **系统设置 → 隐私与安全性 → 辅助功能** 中授予 CleanLock 权限

## 编译与运行

```bash
# 克隆仓库
git clone https://github.com/qsw745/CleanLock.git
cd CleanLock

# 运行单元测试
swift test

# 打包发布版 CleanLock.app
chmod +x scripts/build_app.sh
./scripts/build_app.sh

# 启动应用
open dist/CleanLock.app
```

> **提示**：将生成的 `dist/CleanLock.app` 拖入 `/Applications`（应用程序）目录即可像普通 Mac 软件一样长期使用。

## 开源协议

本项目基于 [MIT License](LICENSE) 开源。
