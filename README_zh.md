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
- **调暗屏幕**会用黑色遮罩覆盖所有显示器，并在支持的 Mac 上临时调低内置屏幕背光。
- **可靠的 3 秒双 Command 解锁**：同时按住 **左 + 右 Command（`⌘`）键 3 秒**即可解锁，屏幕底部会实时显示柔和的环形倒计时进度条。
- **中英双语支持**：自动跟随 macOS 系统语言，并支持在界面右上角或菜单栏一键切换（自动 / 简体中文 / English）。
- **原生轻量**：基于 Swift + SwiftUI 原生开发（支持 macOS 13+），常驻菜单栏图标，体积小、零 Electron 内存开销。

## 稳定性与六重防锁死设计（绝不逼迫强制关机）

不少同类清理工具在开启「调暗屏幕」后，若结束清理但未完全退出应用，当 Mac 息屏或休眠唤醒时，容易导致全部键鼠被永久锁死、按任何键都无效，最终只能长按电源键强制关机。

CleanLock 从底层设计了**六重独立防锁死保险丝**，彻底杜绝“只能强制关机”的极端场景：

1. **退出时恢复画面**。清理结束时移除遮罩并恢复已保存的内置屏幕亮度。
2. **清理期间暂停自动屏保和息屏**。CleanLock 只在清理期间请求保持显示器唤醒，退出即释放，不改系统设置。手动锁屏、合盖休眠、系统切换用户或屏保实际启动时，仍会立即结束清理。唤醒后需手动重新开始。
3. **双通道左右 `⌘` 键检测**：同时融合 `CGEventTap` 设备级左右 Command 掩码（`0x08` / `0x10`）、键码兜底与底层 `.hidSystemState` / `.combinedSessionState` 实时轮询，确保长按左右 `⌘` 3 秒稳定解锁。
4. **应急逃生快捷键（连按 5 次 `Esc`）**：2.5 秒内快速连按 5 次 `Esc` 立即解锁（中间按下任意其他键自动清零，擦拭键盘绝不会误触），即便外接键盘缺少右 `⌘` 键或按键故障也能随时脱困。
5. **可配置安全自动解锁倒计时（Dead-Man's Switch）**：默认 10 分钟（支持 3 / 5 / 10 / 15 / 30 分钟或关闭），到达时限自动解除所有键鼠与屏幕锁定，极端情况下也有时间兜底。
6. **独立后台看门狗 + Tap 超时熔断（Fail-Open）**：独立后台队列每秒检测主线程心跳，若主线程卡死超过 3.5 秒或事件拦截器频繁超时异常，看门狗直接从后台线程销毁 `CGEventTap` 自动放行输入；清理中关闭主窗口也会立即解锁。

## 环境要求

- macOS 13.0 (Ventura) 及以上版本
- Swift 5.9+ / Xcode 15+（源码编译）
- 启用「锁定键盘」或「锁定鼠标」时，需要在 **系统设置 → 隐私与安全** 中授予 CleanLock 权限。macOS 27.3 及以上使用「系统与App保护覆盖」，旧版 macOS 使用「辅助功能」。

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
