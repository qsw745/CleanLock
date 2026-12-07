# CleanLock

<p align="center">
  <img src="Resources/AppIcon.png" alt="CleanLock Icon" width="128" height="128" />
</p>

<p align="center">
  <strong>A lightweight, native macOS utility to safely lock your keyboard, mouse, and dim your displays while cleaning your Mac.</strong>
</p>

<p align="center">
  <a href="README_zh.md">简体中文</a> · <a href="#features">Features</a> · <a href="#build--run">Build & Run</a> · <a href="#why-cleanlock">Why CleanLock?</a>
</p>

---

## Features

- **Lock Keyboard**: Blocks regular keys, modifiers, and media/system keys (volume, brightness, playback) while you wipe down your keyboard.
- **Lock Mouse & Trackpad**: Blocks clicks, pointer movement, scrolling, and trackpad gestures.
- **Dim Displays**: Smoothly darkens all connected displays (built-in and external) with pure AppKit overlay windows so dust and smudges stand out clearly—without mutating hardware brightness or gamma tables.
- **Bulletproof 3-Second Unlock**: Hold down **Left + Right Command (`⌘`)** keys for 3 seconds to unlock, complete with a subtle live progress ring HUD.
- **Bilingual (English & 简体中文)**: Follows macOS system language automatically, with instant in-app switching (`Auto / English / 简体中文`).
- **Native & Lightweight**: Built with pure Swift & SwiftUI for macOS 13+, with a convenient Menu Bar icon and zero Electron overhead.

## Why CleanLock?

Many macOS cleaning utilities suffer from a frustrating bug when **Dim Displays** is enabled: after stopping cleanup (without quitting the app) and letting the Mac sleep or turn off its screen, waking up can leave the screen stuck dim or input locked—and holding both `⌘` keys fails to unlock.

CleanLock is architected from the ground up to prevent this:

1. **Pure Window-Based Dimming**: Never touches private brightness or hardware Gamma LUT APIs. When cleanup ends or the app exits, every dim overlay window is immediately destroyed.
2. **Strict Lifecycle & Sleep Guard**: Subscribes to `willSleep`, `screensDidSleep`, `sessionDidResignActive`, and `com.apple.screenIsLocked`. If your Mac sleeps or locks during cleanup, CleanLock immediately aborts cleanup and releases all event taps and overlays—and never auto-starts on wake.
3. **Dual-Source `⌘ + ⌘` Detection**: Combines device-dependent `CGEventTap` modifier masks (`NX_DEVICELCMDKEYMASK` / `NX_DEVICERCMDKEYMASK`) with direct `.hidSystemState` hardware polling so holding Left + Right Command always unlocks reliably.

## Requirements

- macOS 13.0 (Ventura) or later
- Swift 5.9+ / Xcode 15+ (to build from source)
- **Accessibility Permission** (`System Settings → Privacy & Security → Accessibility`) when locking keyboard or mouse input

## Build & Run

```bash
# Clone the repository
git clone https://github.com/qsw745/CleanLock.git
cd CleanLock

# Run unit tests
swift test

# Build release CleanLock.app bundle
chmod +x scripts/build_app.sh
./scripts/build_app.sh

# Launch the built app
open dist/CleanLock.app
```

> **Tip:** To install permanently, drag `dist/CleanLock.app` into your `/Applications` folder and grant Accessibility permission once.

## License

MIT License — see [LICENSE](LICENSE) for details.
