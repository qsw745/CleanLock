#!/usr/bin/env bash
set -euo pipefail

# 构建 CleanLock.app 发布包（无需手动配置 Xcode 工程即可直接打包运行）
ROOT_DIR="$(cd "$(dirname "$0")/.." && pwd)"
APP_NAME="CleanLock"
BUILD_DIR="$ROOT_DIR/dist"
APP_BUNDLE="$BUILD_DIR/$APP_NAME.app"

echo "==> Building $APP_NAME (release)..."
cd "$ROOT_DIR"
swift build -c release

BIN_PATH="$(swift build -c release --show-bin-path)"
EXECUTABLE="$BIN_PATH/$APP_NAME"
RESOURCE_BUNDLE="$BIN_PATH/${APP_NAME}_${APP_NAME}.bundle"

if [[ ! -f "$EXECUTABLE" ]]; then
    echo "Error: executable not found at $EXECUTABLE" >&2
    exit 1
fi

echo "==> Packaging $APP_BUNDLE..."
# 打包前先退出正在运行的旧版 CleanLock，避免 open 启动时仍复用内存中的旧进程
if pgrep -x "$APP_NAME" >/dev/null 2>&1; then
    echo "==> Stopping running $APP_NAME process..."
    pkill -x "$APP_NAME" || true
    sleep 0.4
fi

rm -rf "$APP_BUNDLE"
mkdir -p "$APP_BUNDLE/Contents/MacOS"
mkdir -p "$APP_BUNDLE/Contents/Resources"

cp "$EXECUTABLE" "$APP_BUNDLE/Contents/MacOS/$APP_NAME"
cp "$ROOT_DIR/Resources/Info.plist" "$APP_BUNDLE/Contents/Info.plist"

if [[ -f "$ROOT_DIR/Resources/AppIcon.icns" ]]; then
    cp "$ROOT_DIR/Resources/AppIcon.icns" "$APP_BUNDLE/Contents/Resources/AppIcon.icns"
fi

if [[ -d "$RESOURCE_BUNDLE" ]]; then
    cp -R "$RESOURCE_BUNDLE" "$APP_BUNDLE/Contents/Resources/"
fi

# 使用本地 ad-hoc 签名，避免 macOS 辅助功能权限每次启动失效
codesign --force --deep --sign - "$APP_BUNDLE"

echo "==> Done! App bundle created at:"
echo "    $APP_BUNDLE"
