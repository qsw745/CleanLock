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

## Why CleanLock? (Zero-Lockout Safety Design)

Many macOS cleaning utilities suffer from a dangerous bug when **Dim Displays** is enabled: after stopping cleanup (without quitting the app) and letting the Mac sleep or turn off its screen, waking up can leave the entire keyboard & mouse permanently locked—forcing a hard shutdown.

CleanLock is engineered with **6 independent anti-lockout fail-safes** so you will **never** be forced to reboot your Mac:

1. **Pure Window-Based Dimming**: Never touches private brightness or hardware Gamma LUT APIs. When cleanup ends or the app exits, every dim overlay window is immediately destroyed.
2. **Strict Sleep / Lock / Screensaver Abort**: Subscribes to `willSleep`, `screensDidSleep`, `sessionDidResignActive`, `willPowerOff`, `com.apple.screenIsLocked`, and `com.apple.screensaver.didstart`. Tapping Touch ID / Lock Screen or closing the lid immediately releases all locks—and waking up never auto-starts cleanup.
3. **Dual-Source `⌘ + ⌘` Detection**: Combines device-dependent `CGEventTap` modifier masks (`0x08` / `0x10`), physical keycode fallback, and direct `.hidSystemState` / `.combinedSessionState` polling so holding Left + Right Command for 3s unlocks reliably.
4. **Backup Emergency Escape (`5× Esc`)**: Rapidly tapping `Esc` 5 times within 2.5s immediately unlocks (any other key in between resets the counter so wiping cloth cannot trigger it). Lifesaver on compact/external keyboards without a Right Command key!
5. **Configurable Safety Auto-Unlock Timer (Dead-Man's Switch)**: Defaults to 10 minutes (`3 / 5 / 10 / 15 / 30 min` or `Off`). Even if every key stopped working, CleanLock automatically unlocks when the timer expires.
6. **Independent Background Watchdog & Tap-Timeout Fail-Open**: A dedicated background queue checks main-thread heartbeats every second—if the UI thread ever stalls for >3.5s, or if `CGEventTap` hits repeated system timeouts, CleanLock automatically **fails open** and destroys the event tap immediately. Closing the main window during cleanup also unlocks immediately.

## Requirements

- macOS 13.0 (Ventura) or later
- Swift 5.9+ / Xcode 15+ (to build from source)
- **Input control permission** in System Settings → Privacy & Security when locking keyboard or mouse input. Use System & App Protection Override on macOS 27.3 or later, or Accessibility on earlier versions.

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
